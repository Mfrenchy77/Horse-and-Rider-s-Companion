'use strict';

const {test} = require('node:test');
const assert = require('node:assert/strict');
const {
  REPORT_RETENTION_POLICY,
  selectPrimaryCandidate,
  dictionaryCommunityHandler,
  moderateDictionaryCommunityHandler,
} = require('../dictionary_community');
const {
  DEFAULT_WORD_GROUPS,
  createWordGroupsLoader,
  parseWordGroupsManifest,
  resolveWordGroupBySlug,
  validateWordGroupsList,
} = require('../dictionary_groups');
const {sharePreviewHandler} = require('../share_preview');

function clone(value) {
  if (value instanceof Date) return new Date(value.getTime());
  if (Array.isArray(value)) return value.map(clone);
  if (value && typeof value === 'object') {
    const out = {};
    for (const [k, v] of Object.entries(value)) out[k] = clone(v);
    return out;
  }
  return value;
}

function createMockDb(initial = {}, {failFirstTxCount = 0} = {}) {
  const store = new Map();
  let autoId = 0;
  let txRetryBudget = failFirstTxCount;

  for (const [path, data] of Object.entries(initial)) {
    store.set(path, clone(data));
  }

  function makeSnap(path) {
    const exists = store.has(path);
    const segments = path.split('/');
    return {
      id: segments[segments.length - 1],
      ref: makeDocRef(path),
      exists,
      data: () => (exists ? clone(store.get(path)) : undefined),
    };
  }

  function makeDocRef(path) {
    return {
      __type: 'doc',
      path,
      id: path.split('/').pop(),
      collection: (sub) => makeColRef(`${path}/${sub}`),
      get: async () => makeSnap(path),
      set: async (data, opts) => {
        if (opts?.merge && store.has(path)) {
          store.set(path, {...store.get(path), ...clone(data)});
        } else {
          store.set(path, clone(data));
        }
      },
      update: async (data) => {
        if (!store.has(path)) throw new Error(`Not found: ${path}`);
        store.set(path, {...store.get(path), ...clone(data)});
      },
      delete: async () => {
        store.delete(path);
      },
    };
  }

  function compareOrderValues(aVal, bVal) {
    if (aVal instanceof Date && bVal instanceof Date) {
      return aVal.getTime() - bVal.getTime();
    }
    if (typeof aVal === 'number' && typeof bVal === 'number') {
      return aVal - bVal;
    }
    return String(aVal ?? '').localeCompare(String(bVal ?? ''));
  }

  function runQuery(colPath, filters, orderBys, limitCount) {
    const prefix = `${colPath}/`;
    const docs = [];
    for (const [path, data] of store.entries()) {
      if (!path.startsWith(prefix)) continue;
      const rest = path.slice(prefix.length);
      if (rest.includes('/')) continue;
      let matches = true;
      for (const [field, op, expected] of filters) {
        if (op === '==' && data[field] !== expected) {
          matches = false;
          break;
        }
      }
      if (matches) docs.push(makeSnap(path));
    }
    if (orderBys && orderBys.length > 0) {
      docs.sort((snapA, snapB) => {
        const a = snapA.data() || {};
        const b = snapB.data() || {};
        for (const [field, dir] of orderBys) {
          const cmp = compareOrderValues(a[field], b[field]);
          if (cmp !== 0) return dir === 'desc' ? -cmp : cmp;
        }
        return snapA.id.localeCompare(snapB.id);
      });
    }
    const sliced = limitCount != null ? docs.slice(0, limitCount) : docs;
    return {docs: sliced, empty: sliced.length === 0};
  }

  function makeQuery(colPath, filters = [], orderBys = [], limitCount = null) {
    return {
      __type: 'query',
      where: (field, op, value) =>
        makeQuery(colPath, [...filters, [field, op, value]], orderBys, limitCount),
      orderBy: (field, dir = 'asc') =>
        makeQuery(colPath, filters, [...orderBys, [field, String(dir).toLowerCase()]], limitCount),
      limit: (n) => makeQuery(colPath, filters, orderBys, n),
      get: async () => runQuery(colPath, filters, orderBys, limitCount),
    };
  }

  function makeColRef(colPath) {
    return {
      doc: (id) => makeDocRef(`${colPath}/${id || `auto_${++autoId}`}`),
      where: (field, op, value) => makeQuery(colPath, [[field, op, value]]),
      orderBy: (field, dir = 'asc') =>
        makeQuery(colPath, [], [[field, String(dir).toLowerCase()]], null),
      limit: (n) => makeQuery(colPath, [], [], n),
      get: async () => runQuery(colPath, [], [], null),
    };
  }

  return {
    _store: store,
    collection: (name) => makeColRef(name),
    runTransaction: async (fn) => {
      // Optionally simulate Firestore automatic transaction retries before committing.
      while (true) {
        const staged = [];
        const tx = {
          get: async (target) => {
            if (target.__type === 'query') return target.get();
            return makeSnap(target.path);
          },
          set: (ref, data, opts) => staged.push({op: 'set', ref, data: clone(data), opts}),
          create: (ref, data) => staged.push({op: 'create', ref, data: clone(data)}),
          update: (ref, data) => staged.push({op: 'update', ref, data: clone(data)}),
          delete: (ref) => staged.push({op: 'delete', ref}),
        };
        const result = await fn(tx);
        if (txRetryBudget > 0) {
          txRetryBudget -= 1;
          continue;
        }
        for (const item of staged) {
          if (item.op === 'create' && store.has(item.ref.path)) {
            throw new Error(`Already exists: ${item.ref.path}`);
          }
          if (item.op === 'set') {
            if (item.opts?.merge && store.has(item.ref.path)) {
              store.set(item.ref.path, {...store.get(item.ref.path), ...item.data});
            } else {
              store.set(item.ref.path, item.data);
            }
          } else if (item.op === 'create') {
            store.set(item.ref.path, item.data);
          } else if (item.op === 'update') {
            if (!store.has(item.ref.path)) throw new Error(`Missing for update: ${item.ref.path}`);
            store.set(item.ref.path, {...store.get(item.ref.path), ...item.data});
          } else if (item.op === 'delete') {
            store.delete(item.ref.path);
          }
        }
        return result;
      }
    },
  };
}

let opSeq = 0;
function nextOp(prefix = 'op_req') {
  return `${prefix}_${++opSeq}_test`;
}

function memberReq(uid, name, data, extraToken = {}) {
  return {
    auth: {
      uid,
      token: {
        email: `${uid}@example.com`,
        email_verified: true,
        name,
        ...extraToken,
      },
    },
    data,
  };
}

function baseDb({enabled = true, minPrimaryVotes = 5, failFirstTxCount = 0} = {}) {
  return createMockDb({
    'DictionaryConfig/community': {
      schemaVersion: 1,
      enabled,
      minPrimaryVotes,
      rankingConfigVersion: 1,
    },
    'DictionaryPublic/catalogue': {
      initialized: true,
      version: 12,
    },
    'DictionaryEntries/pace-speed': {
      id: 'pace-speed',
      slug: 'pace-speed',
      term: 'Pace (Speed)',
      definition: 'The rate of ground covered in a given time.',
      status: 'published',
      revision: 3,
      publishedAt: new Date('2026-12-01T00:00:00Z'),
    },
    'DictionaryEntries/pace-gait': {
      id: 'pace-gait',
      slug: 'pace-gait',
      term: 'Pace (Gait)',
      definition: 'A two-beat lateral gait where legs on the same side move together.',
      status: 'published',
      revision: 2,
      publishedAt: new Date('2026-12-01T00:00:00Z'),
    },
    'DictionaryEntries/half-halt': {
      id: 'half-halt',
      slug: 'half-halt',
      term: 'Half-Halt',
      definition: 'A brief rebalancing cue before a change of gait or direction.',
      status: 'published',
      revision: 4,
      publishedAt: new Date('2026-12-01T00:00:00Z'),
    },
  }, {failFirstTxCount});
}

test('Scenario 12: server launch flag blocks public writes until admin enables', async () => {
  const db = baseDb({enabled: false});
  const community = dictionaryCommunityHandler(db);
  await assert.rejects(
      () => community(memberReq('u1', 'Jane Rider', {
        action: 'create_post',
        operationId: nextOp(),
        kind: 'definition',
        targetScope: 'meaning',
        meaningId: 'half-halt',
        definition: 'A quick check-in to rebalance the horse.',
      })),
      /not enabled yet/i,
  );
  const moderate = moderateDictionaryCommunityHandler(db);
  await assert.rejects(
      () => moderate(memberReq('mod1', 'Mod', {
        action: 'set_community_config',
        enabled: true,
      }, {moderator: true})),
      /verified administrator/i,
  );
  const res = await moderate(memberReq('admin1', 'Matt', {
    action: 'set_community_config',
    enabled: true,
    minPrimaryVotes: 5,
  }, {admin: true}));
  assert.equal(res.enabled, true);

  const created = await community(memberReq('u1', 'Jane Rider', {
    action: 'create_post',
    operationId: nextOp(),
    kind: 'definition',
    targetScope: 'meaning',
    meaningId: 'half-halt',
    definition: 'A quick check-in to rebalance the horse.',
  }));
  assert.ok(created.postId.startsWith('cp_'));
  const storedPost = db._store.get(`DictionaryCommunityPosts/${created.postId}`);
  assert.equal('authorUid' in storedPost, false, 'Public post must never contain authorUid');
});

test('F1: every public text field (including proposedTerm) rejects emails and caller identifiers; private reports allow them', async () => {
  const db = baseDb();
  const community = dictionaryCommunityHandler(db);

  // Reject email in missing-term title (proposedTerm).
  await assert.rejects(
      () => community(memberReq('author1234', 'Jane Rider', {
        action: 'create_post',
        operationId: nextOp(),
        kind: 'new_term',
        targetScope: 'new_term',
        proposedTerm: 'private.person@example.com',
        definition: 'A missing equestrian term.',
      })),
      /email/i,
  );

  // Reject caller account UID embedded in public text.
  await assert.rejects(
      () => community(memberReq('author_uid_999', 'Jane Rider', {
        action: 'create_post',
        operationId: nextOp(),
        kind: 'note',
        targetScope: 'meaning',
        meaningId: 'half-halt',
        body: 'Contact me via author_uid_999 for details.',
      })),
      /account identifiers/i,
  );

  // Valid note created cleanly, then private report MAY include an email to report exposed PII.
  const note = await community(memberReq('author1234', 'Jane Rider', {
    action: 'create_post',
    operationId: nextOp(),
    kind: 'note',
    targetScope: 'meaning',
    meaningId: 'half-halt',
    body: 'Ask gently with your seat before the corner.',
  }));
  const rep = await community(memberReq('reporter1', 'Sam', {
    action: 'report_content',
    targetType: 'post',
    targetId: note.postId,
    reason: 'other',
    details: 'User shared private info matching victim@example.com',
  }));
  assert.equal(rep.status, 'open');
});

test('F2: required operationId + payload fingerprint, separate atomic quotas, withdrawal & reports survive posting quota', async () => {
  const db = baseDb();
  const community = dictionaryCommunityHandler(db, {
    rateLimits: {posts: 2, replies: 2, votes: 2, reports: 2},
  });

  // Missing operationId on create_post / create_reply is rejected.
  await assert.rejects(
      () => community(memberReq('u1', 'Rider', {
        action: 'create_post',
        kind: 'note',
        targetScope: 'meaning',
        meaningId: 'half-halt',
        body: 'No operation id',
      })),
      /Invalid operationId/i,
  );

  // Same operationId + identical payload replays idempotently without consuming quota twice.
  const op1 = nextOp('same_post');
  const p1 = await community(memberReq('u1', 'Rider', {
    action: 'create_post',
    operationId: op1,
    kind: 'note',
    targetScope: 'meaning',
    meaningId: 'half-halt',
    body: 'First tip.',
  }));
  const replay = await community(memberReq('u1', 'Rider', {
    action: 'create_post',
    operationId: op1,
    kind: 'note',
    targetScope: 'meaning',
    meaningId: 'half-halt',
    body: 'First tip.',
  }));
  assert.equal(replay.idempotentReplay, true);
  assert.equal(replay.postId, p1.postId);

  // Reusing same operationId for different payload MUST reject.
  await assert.rejects(
      () => community(memberReq('u1', 'Rider', {
        action: 'create_post',
        operationId: op1,
        kind: 'note',
        targetScope: 'meaning',
        meaningId: 'half-halt',
        body: 'Different payload reusing op1!',
      })),
      /already used for a different request/i,
  );

  // Second logical post succeeds (count = 2/2); third hits daily post quota!
  const p2 = await community(memberReq('u1', 'Rider', {
    action: 'create_post',
    operationId: nextOp(),
    kind: 'note',
    targetScope: 'meaning',
    meaningId: 'half-halt',
    body: 'Second tip.',
  }));
  await assert.rejects(
      () => community(memberReq('u1', 'Rider', {
        action: 'create_post',
        operationId: nextOp(),
        kind: 'note',
        targetScope: 'meaning',
        meaningId: 'half-halt',
        body: 'Third tip over limit.',
      })),
      /Daily posts limit reached/i,
  );

  // Over posting quota: withdrawal AND safety reports still work!
  const other = await community(memberReq('u2', 'Other', {
    action: 'create_post',
    operationId: nextOp(),
    kind: 'note',
    targetScope: 'meaning',
    meaningId: 'half-halt',
    body: 'Other post.',
  }));
  const rep = await community(memberReq('u1', 'Rider', {
    action: 'report_content',
    targetType: 'post',
    targetId: other.postId,
    reason: 'unsafe_advice',
  }));
  assert.equal(rep.status, 'open');
  const w = await community(memberReq('u1', 'Rider', {
    action: 'withdraw_post',
    postId: p2.postId,
  }));
  assert.equal(w.visibility, 'removed');

  // Replies and votes enforce their own independent quotas & retries don't double-count.
  const rOp = nextOp('reply_op');
  const r1 = await community(memberReq('u1', 'Rider', {
    action: 'create_reply',
    operationId: rOp,
    postId: other.postId,
    body: 'Reply one',
  }));
  const rReplay = await community(memberReq('u1', 'Rider', {
    action: 'create_reply',
    operationId: rOp,
    postId: other.postId,
    body: 'Reply one',
  }));
  assert.equal(rReplay.idempotentReplay, true);
  assert.equal(rReplay.replyId, r1.replyId);
  await community(memberReq('u1', 'Rider', {
    action: 'create_reply',
    operationId: nextOp(),
    postId: other.postId,
    body: 'Reply two',
  }));
  await assert.rejects(
      () => community(memberReq('u1', 'Rider', {
        action: 'create_reply',
        operationId: nextOp(),
        postId: other.postId,
        body: 'Reply three over limit',
      })),
      /Daily replies limit reached/i,
  );

  // Vote retries don't double-consume quota; 3rd logical state transition hits limit=2.
  await community(memberReq('u1', 'Rider', {
    action: 'set_helpful',
    targetType: 'post',
    targetId: other.postId,
    helpful: true,
    expectedContentRevision: 1,
  }));
  const voteReplay = await community(memberReq('u1', 'Rider', {
    action: 'set_helpful',
    targetType: 'post',
    targetId: other.postId,
    helpful: true,
    expectedContentRevision: 1,
  }));
  assert.equal(voteReplay.idempotentReplay, true);
  await community(memberReq('u1', 'Rider', {
    action: 'set_helpful',
    targetType: 'post',
    targetId: other.postId,
    helpful: false,
  }));
  await assert.rejects(
      () => community(memberReq('u1', 'Rider', {
        action: 'set_helpful',
        targetType: 'post',
        targetId: other.postId,
        helpful: true,
        expectedContentRevision: 1,
      })),
      /Daily votes limit reached/i,
  );
});

test('F3 & Scenario 1 & 2: positive vote requires expectedContentRevision, reply voting deferred, sticky lock at 0, supersede', async () => {
  let clock = new Date('2026-12-14T10:00:00Z');
  const db = baseDb();
  const community = dictionaryCommunityHandler(db, {now: () => clock});

  const created = await community(memberReq('author1', 'Sam Trainer', {
    action: 'create_post',
    operationId: nextOp(),
    kind: 'definition',
    targetScope: 'meaning',
    meaningId: 'half-halt',
    definition: 'Initial wording before edit.',
  }));

  await community(memberReq('author1', 'Sam Trainer', {
    action: 'edit_post',
    postId: created.postId,
    expectedContentRevision: 1,
    definition: 'Refined wording before first vote.',
  }));

  // Missing expectedContentRevision on positive post endorsement MUST reject (F3).
  await assert.rejects(
      () => community(memberReq('voter1', 'Alex', {
        action: 'set_helpful',
        targetType: 'post',
        targetId: created.postId,
        helpful: true,
      })),
      /expectedContentRevision is required/i,
  );

  // Stale expectedContentRevision 1 rejects.
  await assert.rejects(
      () => community(memberReq('voter1', 'Alex', {
        action: 'set_helpful',
        targetType: 'post',
        targetId: created.postId,
        helpful: true,
        expectedContentRevision: 1,
      })),
      /edited before your vote/i,
  );

  // Reply voting is deferred and rejected in V1.
  await assert.rejects(
      () => community(memberReq('voter1', 'Alex', {
        action: 'set_helpful',
        targetType: 'reply',
        postId: created.postId,
        targetId: 'cr_fake',
        helpful: true,
      })),
      /not enabled in V1/i,
  );

  // Matching expectedContentRevision 2 succeeds and permanently locks.
  clock = new Date('2026-12-14T10:05:00Z');
  const v1 = await community(memberReq('voter1', 'Alex', {
    action: 'set_helpful',
    targetType: 'post',
    targetId: created.postId,
    helpful: true,
    expectedContentRevision: 2,
  }));
  assert.equal(v1.contentLocked, true);

  // Unvote works WITHOUT expectedContentRevision; lock stays permanently set at 0 votes.
  const unvote = await community(memberReq('voter1', 'Alex', {
    action: 'set_helpful',
    targetType: 'post',
    targetId: created.postId,
    helpful: false,
  }));
  assert.equal(unvote.helpfulCount, 0);
  assert.equal(unvote.contentLocked, true);

  await assert.rejects(
      () => community(memberReq('author1', 'Sam Trainer', {
        action: 'edit_post',
        postId: created.postId,
        expectedContentRevision: 2,
        definition: 'Bait and switch!',
      })),
      /permanently locked/i,
  );

  // Supersede atomically withdraws locked post and starts fresh at 0 votes.
  const replaced = await community(memberReq('author1', 'Sam Trainer', {
    action: 'create_post',
    operationId: nextOp(),
    kind: 'definition',
    targetScope: 'meaning',
    meaningId: 'half-halt',
    definition: 'Brand new replacement wording.',
    supersedesPostId: created.postId,
  }));
  assert.equal(db._store.get(`DictionaryCommunityPosts/${created.postId}`).visibility, 'removed');
  assert.equal(db._store.get(`DictionaryCommunityPosts/${replaced.postId}`).helpfulCount, 0);
  assert.equal(db._store.get(`DictionaryCommunityPosts/${replaced.postId}`).contentLocked, false);
});

test('F5: reports preserve private content snapshot, revision, retention, and separate history after edit/withdraw/re-report', async () => {
  let clock = new Date('2026-12-14T10:00:00Z');
  const db = baseDb();
  const community = dictionaryCommunityHandler(db, {now: () => clock});
  const moderate = moderateDictionaryCommunityHandler(db, {now: () => clock});

  const post = await community(memberReq('author1', 'Author', {
    action: 'create_post',
    operationId: nextOp(),
    kind: 'note',
    targetScope: 'meaning',
    meaningId: 'half-halt',
    body: 'Original reportable barn advice',
  }));
  const rep1 = await community(memberReq('rep1', 'Reporter', {
    action: 'report_content',
    targetType: 'post',
    targetId: post.postId,
    reason: 'unsafe_advice',
    details: 'Dangerous tying method.',
  }));

  // Author edits, then withdraws -> report snapshot MUST still preserve exact reported content & revision!
  clock = new Date('2026-12-14T10:05:00Z');
  await community(memberReq('author1', 'Author', {
    action: 'edit_post',
    postId: post.postId,
    expectedContentRevision: 1,
    body: 'Innocent looking rewrite',
  }));
  await community(memberReq('author1', 'Author', {
    action: 'withdraw_post',
    postId: post.postId,
  }));

  const storedRep1 = db._store.get(`DictionaryReports/${rep1.reportId}`);
  assert.equal(storedRep1.reportedContentRevision, 1);
  assert.equal(storedRep1.contentSnapshot.body, 'Original reportable barn advice');
  assert.equal(storedRep1.retentionPolicy, REPORT_RETENTION_POLICY);
  const origCreatedAt = storedRep1.createdAt.getTime();

  // Moderator resolves rep1 -> retainUntil set, createdAt untouched, History preserved.
  clock = new Date('2026-12-14T11:00:00Z');
  const resolved = await moderate(memberReq('mod1', 'Mod', {
    action: 'resolve_report',
    reportId: rep1.reportId,
    resolution: 'action_taken',
    note: 'Author withdrew post; logged.',
  }, {moderator: true}));
  assert.ok(resolved.retainUntil);
  assert.equal(db._store.get(`DictionaryReports/${rep1.reportId}`).createdAt.getTime(), origCreatedAt);

  // Subsequent new report by same user on a post creates a new report record without overwriting rep1!
  const post2 = await community(memberReq('author2', 'Author 2', {
    action: 'create_post',
    operationId: nextOp(),
    kind: 'note',
    targetScope: 'meaning',
    meaningId: 'half-halt',
    body: 'Second note',
  }));
  const rA = await community(memberReq('rep1', 'Reporter', {
    action: 'report_content',
    targetType: 'post',
    targetId: post2.postId,
    reason: 'spam',
  }));
  await moderate(memberReq('mod1', 'Mod', {
    action: 'resolve_report',
    reportId: rA.reportId,
    resolution: 'dismissed',
    note: 'Looks fine.',
  }, {moderator: true}));
  clock = new Date('2026-12-14T12:00:00Z');
  const rB = await community(memberReq('rep1', 'Reporter', {
    action: 'report_content',
    targetType: 'post',
    targetId: post2.postId,
    reason: 'spam',
  }));
  assert.notEqual(rB.reportId, rA.reportId);
  assert.equal(db._store.get(`DictionaryReports/${rA.reportId}`).status, 'dismissed');
  assert.equal(db._store.get(`DictionaryReports/${rB.reportId}`).status, 'open');
});

test('F6 & Small pin contract: incorporated deferred to Slice 3, duplicate supports duplicateOfPostId, invalidated pin retains baseline safety fallback', async () => {
  const db = baseDb({minPrimaryVotes: 5});
  const community = dictionaryCommunityHandler(db);
  const moderate = moderateDictionaryCommunityHandler(db);

  const p1 = await community(memberReq('a1', 'Rider One', {
    action: 'create_post',
    operationId: nextOp(),
    kind: 'definition',
    targetScope: 'meaning',
    meaningId: 'half-halt',
    definition: 'First definition proposal.',
  }));
  const p2 = await community(memberReq('a2', 'Rider Two', {
    action: 'create_post',
    operationId: nextOp(),
    kind: 'definition',
    targetScope: 'meaning',
    meaningId: 'half-halt',
    definition: 'Second definition proposal.',
  }));
  const prop1 = await community(memberReq('a3', 'Rider Three', {
    action: 'create_post',
    operationId: nextOp(),
    kind: 'new_term',
    targetScope: 'new_term',
    proposedTerm: 'Quarter Sheet',
    definition: 'An exercise rug worn over the hindquarters.',
  }));
  const prop2 = await community(memberReq('a4', 'Rider Four', {
    action: 'create_post',
    operationId: nextOp(),
    kind: 'new_term',
    targetScope: 'new_term',
    proposedTerm: 'Quarter Rug',
    definition: 'Another term for quarter sheet.',
  }));

  // F6: Manual incorporated outcome MUST be rejected until Slice 3 atomic publish exists.
  await assert.rejects(
      () => moderate(memberReq('admin1', 'Matt', {
        action: 'set_post_outcome',
        postId: p1.postId,
        reviewStatus: 'incorporated',
        linkedEntryId: 'half-halt',
        incorporatedRevision: 9999,
        expectedContentRevision: 1,
        resolutionNote: 'Should fail',
      }, {admin: true})),
      /editorial publication/i,
  );

  // C5: Manual added_to_draft is also reserved for real draft saves; under_review works.
  await assert.rejects(
      () => moderate(memberReq('admin1', 'Matt', {
        action: 'set_post_outcome',
        postId: prop1.postId,
        reviewStatus: 'added_to_draft',
        resolutionNote: 'Should use editDictionary save.',
      }, {admin: true})),
      /editorial publication/i,
  );
  const draftOut = await moderate(memberReq('admin1', 'Matt', {
    action: 'set_post_outcome',
    postId: prop1.postId,
    reviewStatus: 'under_review',
    resolutionNote: 'Under review for next batch.',
  }, {admin: true}));
  assert.equal(draftOut.reviewStatus, 'under_review');

  const dupOut = await moderate(memberReq('admin1', 'Matt', {
    action: 'set_post_outcome',
    postId: prop2.postId,
    reviewStatus: 'duplicate',
    duplicateOfPostId: prop1.postId,
    resolutionNote: 'Merged discussion with Quarter Sheet proposal.',
  }, {admin: true}));
  assert.equal(dupOut.duplicateOfPostId, prop1.postId);

  // Give p2 5 votes so it would qualify in auto mode, then pin p1.
  for (let i = 1; i <= 5; i++) {
    await community(memberReq(`v${i}`, `Voter ${i}`, {
      action: 'set_helpful',
      targetType: 'post',
      targetId: p2.postId,
      helpful: true,
      expectedContentRevision: 1,
    }));
  }
  await moderate(memberReq('admin1', 'Matt', {
    action: 'set_primary_override',
    meaningId: 'half-halt',
    mode: 'pin_post',
    postId: p1.postId,
    expectedContentRevision: 1,
    publicReason: 'Clear baseline companion.',
  }, {admin: true}));
  assert.equal(db._store.get('DictionaryCommunitySummary/half-halt').activePrimaryPostId, p1.postId);

  // When pinned p1 is withdrawn, summary retains baseline safety fallback (pin_baseline),
  // rather than silently promoting p2 without admin review!
  await community(memberReq('a1', 'Rider One', {
    action: 'withdraw_post',
    postId: p1.postId,
  }));
  const summary = db._store.get('DictionaryCommunitySummary/half-halt');
  assert.equal(summary.activePrimaryPostId, null);
  assert.equal(summary.primaryOverride.mode, 'pin_baseline');
});

test('F7 & Staff author bridge: 5-vote floor, threshold change immediately recomputes summaries, retry-safe vote invalidation', async () => {
  let clock = new Date('2026-12-14T10:00:00Z');
  // Simulate 2 transaction retries before commit to verify retry-safe accounting!
  const db = baseDb({minPrimaryVotes: 5, failFirstTxCount: 2});
  const community = dictionaryCommunityHandler(db, {now: () => clock});
  const moderate = moderateDictionaryCommunityHandler(db, {now: () => clock});

  // Lowering minPrimaryVotes below 5 MUST be rejected.
  await assert.rejects(
      () => moderate(memberReq('admin1', 'Matt', {
        action: 'set_community_config',
        enabled: true,
        minPrimaryVotes: 1,
      }, {admin: true})),
      /between 5 and 50/i,
  );

  const p1 = await community(memberReq('a1', 'Early Rider', {
    action: 'create_post',
    operationId: nextOp(),
    kind: 'definition',
    targetScope: 'meaning',
    meaningId: 'pace-speed',
    definition: 'Early clear definition of speed.',
  }));
  for (let i = 1; i <= 5; i++) {
    clock = new Date(`2026-12-14T10:${10 + i}:00Z`);
    await community(memberReq(`v${i}`, `Voter ${i}`, {
      action: 'set_helpful',
      targetType: 'post',
      targetId: p1.postId,
      helpful: true,
      expectedContentRevision: 1,
    }));
  }
  assert.equal(db._store.get('DictionaryCommunitySummary/pace-speed').activePrimaryPostId, p1.postId);

  // Raising threshold from 5 to 6 immediately recomputes summary -> activePrimaryPostId becomes null!
  const raised = await moderate(memberReq('admin1', 'Matt', {
    action: 'set_community_config',
    enabled: true,
    minPrimaryVotes: 6,
  }, {admin: true}));
  assert.equal(raised.rankingConfigVersion, 2);
  assert.equal(raised.recomputedCount, 1);
  assert.equal(db._store.get('DictionaryCommunitySummary/pace-speed').activePrimaryPostId, null);
  assert.equal(db._store.get('DictionaryCommunitySummary/pace-speed').minPrimaryVotes, 6);

  // Lowering back to 5 immediately re-promotes p1!
  await moderate(memberReq('admin1', 'Matt', {
    action: 'set_community_config',
    enabled: true,
    minPrimaryVotes: 5,
  }, {admin: true}));
  assert.equal(db._store.get('DictionaryCommunitySummary/pace-speed').activePrimaryPostId, p1.postId);

  // Moderator narrow author bridge: inspect & suspend author from postId without direct Meta reads.
  const ref = await moderate(memberReq('mod1', 'Mod', {
    action: 'get_post_author_ref',
    targetType: 'post',
    targetId: p1.postId,
  }, {moderator: true}));
  assert.equal(ref.authorUid, 'a1');
  assert.equal(ref.suspended, false);

  const susp = await moderate(memberReq('mod1', 'Mod', {
    action: 'suspend_contributor',
    targetType: 'post',
    targetId: p1.postId,
    reason: 'Abuse',
  }, {moderator: true}));
  assert.equal(susp.uid, 'a1');
  assert.equal(susp.suspended, true);

  // Invalidate v1's vote under simulated tx retries: counter must be EXACTLY 1 (never overcounted!).
  const retryDb = baseDb({minPrimaryVotes: 5, failFirstTxCount: 3});
  const retryComm = dictionaryCommunityHandler(retryDb);
  const retryMod = moderateDictionaryCommunityHandler(retryDb);
  const rp = await retryComm(memberReq('ra', 'Author', {
    action: 'create_post',
    operationId: nextOp(),
    kind: 'definition',
    targetScope: 'meaning',
    meaningId: 'half-halt',
    definition: 'Test retry accounting.',
  }));
  await retryComm(memberReq('rv1', 'Voter 1', {
    action: 'set_helpful',
    targetType: 'post',
    targetId: rp.postId,
    helpful: true,
    expectedContentRevision: 1,
  }));
  const invRes = await retryMod(memberReq('mod1', 'Mod', {
    action: 'invalidate_contributor_votes',
    uid: 'rv1',
    reason: 'Retry test',
  }, {moderator: true}));
  assert.equal(invRes.invalidatedCount, 1);
});

test('F8 (G2): rename preserves historical group routes in manifest + sharePreview, protects groupId & explicit retirement', async () => {
  const db = baseDb();
  const moderate = moderateDictionaryCommunityHandler(db);

  const original = {
    groupId: 'grp_pace',
    slug: 'pace',
    headword: 'Pace',
    lookupKeys: ['pace'],
    routeAliases: [],
    senses: [
      {entryId: 'pace-speed', label: 'Speed', order: 1},
      {entryId: 'pace-gait', label: 'Gait', order: 2},
    ],
  };

  await moderate(memberReq('admin1', 'Matt', {
    action: 'publish_groups',
    expectedManifestVersion: 0,
    operationId: nextOp('pub_grp'),
    groups: [original],
  }, {admin: true}));

  // Rename grp_pace to pace-overview WITHOUT manually repeating 'pace' in routeAliases ->
  // server automatically preserves 'pace' as a historical routeAlias!
  await moderate(memberReq('admin1', 'Matt', {
    action: 'publish_groups',
    expectedManifestVersion: 1,
    operationId: nextOp('pub_grp'),
    groups: [{
      ...original,
      slug: 'pace-overview',
      headword: 'Pace Overview',
      lookupKeys: ['pace overview'],
    }],
  }, {admin: true}));

  const manifest = db._store.get('DictionaryPublic/groups');
  assert.ok(resolveWordGroupBySlug(manifest, 'pace'));
  assert.ok(resolveWordGroupBySlug(manifest, 'pace-overview'));
  assert.equal(resolveWordGroupBySlug(manifest, 'pace').groupId, 'grp_pace');

  // sharePreview resolves BOTH historical /Dictionary/pace and renamed /Dictionary/pace-overview!
  const preview = sharePreviewHandler(db, {
    fetchFn: async () => ({ok: false}),
    groupsCacheTtlMs: 0,
  });
  let htmlOld = '';
  await preview({
    headers: {host: 'horseandriderscompanion.com'},
    path: '/Dictionary/pace',
  }, {set: () => {}, status: () => ({send: (h) => { htmlOld = h; }})});
  assert.match(htmlOld, /Pace Overview — Equestrian Dictionary/);
  assert.match(htmlOld, /\/Dictionary\/pace-overview"/);

  // Accidental omission of an active group without retiredGroupIds / allowEmptyManifest MUST reject!
  await assert.rejects(
      () => moderate(memberReq('admin1', 'Matt', {
        action: 'publish_groups',
        expectedManifestVersion: 2,
        groups: [],
      }, {admin: true})),
      /retiredGroupIds|allowEmptyManifest/i,
  );

  // Explicit intentional empty manifest succeeds cleanly.
  const emptyRes = await moderate(memberReq('admin1', 'Matt', {
    action: 'publish_groups',
    expectedManifestVersion: 2,
    groups: [],
    allowEmptyManifest: true,
    note: 'Intentional ungrouping',
  }, {admin: true}));
  assert.equal(emptyRes.manifestVersion, 3);
  assert.equal(emptyRes.groupCount, 0);

  // Retired groupId grp_pace cannot be silently reused, nor can a new groupId hijack historical slug 'pace'.
  await assert.rejects(
      () => moderate(memberReq('admin1', 'Matt', {
        action: 'publish_groups',
        expectedManifestVersion: 3,
        groups: [original],
      }, {admin: true})),
      /retired and cannot be reused/i,
  );
  await assert.rejects(
      () => moderate(memberReq('admin1', 'Matt', {
        action: 'publish_groups',
        expectedManifestVersion: 3,
        groups: [{...original, groupId: 'grp_pace_new'}],
      }, {admin: true})),
      /historically reserved by group "grp_pace"/i,
  );

  const loader = createWordGroupsLoader({cacheTtlMs: 0});
  const loadedEmpty = await loader(db);
  assert.deepEqual(loadedEmpty.groups, []);
  assert.equal(parseWordGroupsManifest({schemaVersion: 99, manifestVersion: 5, groups: []}), null);
  assert.ok(validateWordGroupsList(DEFAULT_WORD_GROUPS).length === 4);
  assert.equal(selectPrimaryCandidate({meaningId: 'pace-speed', candidates: []}).winner, null);
});

test('R1: >200 visible definitions keep true highest winner, select runner-up on hide/loss, and support pin outside cutoff', async () => {
  const db = baseDb({minPrimaryVotes: 5});
  const community = dictionaryCommunityHandler(db);
  const moderate = moderateDictionaryCommunityHandler(db);

  for (let i = 0; i < 205; i++) {
    const id = 'cp_' + String(i).padStart(4, '0');
    const helpfulCount = i === 204 ? 6 : (i === 203 ? 5 : 0);
    db._store.set(`DictionaryCommunityPosts/${id}`, {
      postId: id,
      schemaVersion: 1,
      targetScope: 'meaning',
      meaningId: 'half-halt',
      kind: 'definition',
      visibility: 'visible',
      contentRevision: 1,
      helpfulCount,
      contentLocked: helpfulCount > 0,
      createdAt: new Date(`2026-12-14T00:${String(i % 60).padStart(2, '0')}:00Z`),
      definition: `Definition ${i}`,
    });
    db._store.set(`DictionaryCommunityMeta/post_${id}`, {
      type: 'post',
      postId: id,
      authorUid: `author_${i}`,
      meaningId: 'half-halt',
      kind: 'definition',
    });
  }
  db._store.set('DictionaryCommunitySummary/half-halt', {
    schemaVersion: 1,
    meaningId: 'half-halt',
    summaryRevision: 1,
    rankingConfigVersion: 1,
    minPrimaryVotes: 5,
    primaryOverride: {mode: 'auto', postId: null, postContentRevision: null, publicReason: null},
    activePrimaryPostId: 'cp_0204',
    activePrimaryPostRevision: 1,
    activePrimaryHelpfulCount: 6,
  });

  // Vote on cp_0000 (0 -> 1) MUST leave cp_0204 (6 votes) intact as #1!
  await community(memberReq('r1_v1', 'Voter One', {
    action: 'set_helpful',
    targetType: 'post',
    targetId: 'cp_0000',
    helpful: true,
    expectedContentRevision: 1,
  }));
  assert.equal(db._store.get('DictionaryCommunitySummary/half-halt').activePrimaryPostId, 'cp_0204');

  // Hide cp_0204 -> runner-up cp_0203 (5 votes, outside doc-ID-first 200) immediately becomes #1!
  await moderate(memberReq('mod1', 'Mod', {
    action: 'hide_post',
    postId: 'cp_0204',
    reason: 'Cleanup',
  }, {moderator: true}));
  assert.equal(db._store.get('DictionaryCommunitySummary/half-halt').activePrimaryPostId, 'cp_0203');

  // Pin cp_0150 (0 votes, outside top-5 query cutoff!) -> succeeds and stays pinned across other votes!
  await moderate(memberReq('admin1', 'Matt', {
    action: 'set_primary_override',
    meaningId: 'half-halt',
    mode: 'pin_post',
    postId: 'cp_0150',
    expectedContentRevision: 1,
    publicReason: 'Pinned clear definition.',
  }, {admin: true}));
  assert.equal(db._store.get('DictionaryCommunitySummary/half-halt').activePrimaryPostId, 'cp_0150');

  await community(memberReq('r1_v2', 'Voter Two', {
    action: 'set_helpful',
    targetType: 'post',
    targetId: 'cp_0001',
    helpful: true,
    expectedContentRevision: 1,
  }));
  assert.equal(db._store.get('DictionaryCommunitySummary/half-halt').activePrimaryPostId, 'cp_0150');

  // Hide pinned cp_0150 -> retains baseline safety fallback (pin_baseline).
  await moderate(memberReq('mod1', 'Mod', {
    action: 'hide_post',
    postId: 'cp_0150',
    reason: 'Issue with pinned post',
  }, {moderator: true}));
  const sumAfter = db._store.get('DictionaryCommunitySummary/half-halt');
  assert.equal(sumAfter.activePrimaryPostId, null);
  assert.equal(sumAfter.primaryOverride.mode, 'pin_baseline');
});
