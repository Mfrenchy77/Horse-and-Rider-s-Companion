'use strict';

const {test} = require('node:test');
const assert = require('node:assert/strict');
const {
  selectPrimaryCandidate,
  dictionaryCommunityHandler,
  moderateDictionaryCommunityHandler,
} = require('../dictionary_community');
const {
  DEFAULT_WORD_GROUPS,
  createWordGroupsLoader,
  parseWordGroupsManifest,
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

/**
 * Minimal in-memory Firestore mock supporting subcollections, `.where()`,
 * `.limit()`, and transactional `tx.get(refOrQuery)` / `set` / `create` /
 * `update` / `delete`.
 */
function createMockDb(initial = {}) {
  const store = new Map();
  let autoId = 0;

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

  function runQuery(colPath, filters, limitCount) {
    const prefix = `${colPath}/`;
    const docs = [];
    for (const [path, data] of store.entries()) {
      if (!path.startsWith(prefix)) continue;
      const rest = path.slice(prefix.length);
      if (rest.includes('/')) continue; // direct children only
      let matches = true;
      for (const [field, op, expected] of filters) {
        if (op === '==' && data[field] !== expected) {
          matches = false;
          break;
        }
      }
      if (matches) docs.push(makeSnap(path));
    }
    const sliced = limitCount != null ? docs.slice(0, limitCount) : docs;
    return {docs: sliced, empty: sliced.length === 0};
  }

  function makeQuery(colPath, filters = [], limitCount = null) {
    return {
      __type: 'query',
      where: (field, op, value) => makeQuery(colPath, [...filters, [field, op, value]], limitCount),
      limit: (n) => makeQuery(colPath, filters, n),
      get: async () => runQuery(colPath, filters, limitCount),
    };
  }

  function makeColRef(colPath) {
    return {
      doc: (id) => makeDocRef(`${colPath}/${id || `auto_${++autoId}`}`),
      where: (field, op, value) => makeQuery(colPath, [[field, op, value]]),
      limit: (n) => makeQuery(colPath, [], n),
      get: async () => runQuery(colPath, [], null),
    };
  }

  return {
    _store: store,
    collection: (name) => makeColRef(name),
    runTransaction: async (fn) => {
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
    },
  };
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

function baseDb({enabled = true, minPrimaryVotes = 5} = {}) {
  return createMockDb({
    'DictionaryConfig/community': {
      schemaVersion: 1,
      enabled,
      minPrimaryVotes,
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
  });
}

test('Scenario 12: server launch flag blocks all public member writes until enabled', async () => {
  const db = baseDb({enabled: false});
  const community = dictionaryCommunityHandler(db);
  await assert.rejects(
      () => community(memberReq('u1', 'Jane Rider', {
        action: 'create_post',
        kind: 'definition',
        targetScope: 'meaning',
        meaningId: 'half-halt',
        definition: 'A quick check-in to rebalance the horse.',
      })),
      /not enabled yet/i,
  );
  // Admin can flip the switch on.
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
    kind: 'definition',
    targetScope: 'meaning',
    meaningId: 'half-halt',
    definition: 'A quick check-in to rebalance the horse.',
  }));
  assert.ok(created.postId.startsWith('cp_'));
  const storedPost = db._store.get(`DictionaryCommunityPosts/${created.postId}`);
  assert.equal('authorUid' in storedPost, false, 'Public post must never contain authorUid');
});

test('Verified named account check rejects unverified, guest, email, and UID names', async () => {
  const db = baseDb();
  const community = dictionaryCommunityHandler(db);

  await assert.rejects(
      () => community({auth: null, data: {action: 'create_post'}}),
      /verified account/i,
  );
  await assert.rejects(
      () => community(memberReq('u1', 'Guest', {
        action: 'create_post',
        kind: 'note',
        targetScope: 'meaning',
        meaningId: 'half-halt',
        body: 'Helpful tip',
      })),
      /display name/i,
  );
  await assert.rejects(
      () => community(memberReq('u1', 'jane@example.com', {
        action: 'create_post',
        kind: 'note',
        targetScope: 'meaning',
        meaningId: 'half-halt',
        body: 'Helpful tip',
      })),
      /display name/i,
  );
  await assert.rejects(
      () => community(memberReq('u1', 'u1', {
        action: 'create_post',
        kind: 'note',
        targetScope: 'meaning',
        meaningId: 'half-halt',
        body: 'Helpful tip',
      })),
      /display name/i,
  );
});

test('Scenario 1 & 2: edit/vote revision race, sticky permanent lock after votes drop to 0, and atomic supersede', async () => {
  let clock = new Date('2026-12-14T10:00:00Z');
  const db = baseDb();
  const community = dictionaryCommunityHandler(db, {now: () => clock});

  const created = await community(memberReq('author1', 'Sam Trainer', {
    action: 'create_post',
    kind: 'definition',
    targetScope: 'meaning',
    meaningId: 'half-halt',
    definition: 'Initial wording before edit.',
  }));
  assert.equal(created.contentRevision, 1);

  // Author edits cleanly before any endorsement -> rev 2.
  const edited = await community(memberReq('author1', 'Sam Trainer', {
    action: 'edit_post',
    postId: created.postId,
    expectedContentRevision: 1,
    definition: 'Refined wording before first vote.',
  }));
  assert.equal(edited.contentRevision, 2);

  // Stale vote targeting rev 1 is rejected (Scenario 1 race protection).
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

  // Self-vote is rejected.
  await assert.rejects(
      () => community(memberReq('author1', 'Sam Trainer', {
        action: 'set_helpful',
        targetType: 'post',
        targetId: created.postId,
        helpful: true,
        expectedContentRevision: 2,
      })),
      /own contribution/i,
  );

  // First accepted vote permanently locks all definition content.
  clock = new Date('2026-12-14T10:05:00Z');
  const vote1 = await community(memberReq('voter1', 'Alex', {
    action: 'set_helpful',
    targetType: 'post',
    targetId: created.postId,
    helpful: true,
    expectedContentRevision: 2,
  }));
  assert.equal(vote1.helpfulCount, 1);
  assert.equal(vote1.contentLocked, true);

  // Voter withdraws -> helpfulCount returns to 0, lock MUST remain set! (Scenario 2)
  clock = new Date('2026-12-14T10:06:00Z');
  const unvote = await community(memberReq('voter1', 'Alex', {
    action: 'set_helpful',
    targetType: 'post',
    targetId: created.postId,
    helpful: false,
  }));
  assert.equal(unvote.helpfulCount, 0);
  assert.equal(unvote.contentLocked, true);

  // Author still cannot edit locked post even at 0 votes!
  await assert.rejects(
      () => community(memberReq('author1', 'Sam Trainer', {
        action: 'edit_post',
        postId: created.postId,
        expectedContentRevision: 2,
        definition: 'Bait and switch text!',
      })),
      /permanently locked/i,
  );

  // Author CAN still toggle creditConsent separately from locked content.
  const creditRes = await community(memberReq('author1', 'Sam Trainer', {
    action: 'update_credit_consent',
    postId: created.postId,
    creditConsent: true,
  }));
  assert.equal(creditRes.creditConsent, true);

  // Author cannot create a second parallel definition for the same meaning without superseding.
  await assert.rejects(
      () => community(memberReq('author1', 'Sam Trainer', {
        action: 'create_post',
        kind: 'definition',
        targetScope: 'meaning',
        meaningId: 'half-halt',
        definition: 'Duplicate parallel definition.',
      })),
      /already have an active/i,
  );

  // Atomic supersede withdraws old locked post and creates fresh rev at 0 votes.
  const replaced = await community(memberReq('author1', 'Sam Trainer', {
    action: 'create_post',
    kind: 'definition',
    targetScope: 'meaning',
    meaningId: 'half-halt',
    definition: 'Brand new improved definition starting at zero votes.',
    supersedesPostId: created.postId,
  }));
  assert.notEqual(replaced.postId, created.postId);
  const oldPost = db._store.get(`DictionaryCommunityPosts/${created.postId}`);
  const newPost = db._store.get(`DictionaryCommunityPosts/${replaced.postId}`);
  assert.equal(oldPost.visibility, 'removed');
  assert.equal(oldPost.definition, '');
  assert.equal(oldPost.authorDisplayName, '');
  assert.equal(newPost.helpfulCount, 0);
  assert.equal(newPost.contentLocked, false);
  assert.equal(newPost.supersedesPostId, created.postId);
});

test('Scenario 3 & 4: deterministic tie-break (earliest wins), idempotent votes, hide/restore & vote invalidation', async () => {
  let clock = new Date('2026-12-14T10:00:00Z');
  const db = baseDb({minPrimaryVotes: 5});
  const community = dictionaryCommunityHandler(db, {now: () => clock});
  const moderate = moderateDictionaryCommunityHandler(db, {now: () => clock});

  const postA = await community(memberReq('a1', 'Early Rider', {
    action: 'create_post',
    kind: 'definition',
    targetScope: 'meaning',
    meaningId: 'pace-speed',
    definition: 'Early clear definition of speed.',
  }));
  clock = new Date('2026-12-14T10:15:00Z');
  const postB = await community(memberReq('a2', 'Later Rider', {
    action: 'create_post',
    kind: 'definition',
    targetScope: 'meaning',
    meaningId: 'pace-speed',
    definition: 'Later definition of speed.',
  }));

  // Give both 5 votes; postB gets 5 first, then postA ties at 5.
  for (let i = 1; i <= 5; i++) {
    clock = new Date(`2026-12-14T10:${20 + i}:00Z`);
    await community(memberReq(`v${i}`, `Voter ${i}`, {
      action: 'set_helpful',
      targetType: 'post',
      targetId: postB.postId,
      helpful: true,
    }));
  }
  assert.equal(
      db._store.get('DictionaryCommunitySummary/pace-speed').activePrimaryPostId,
      postB.postId,
  );

  // Repeated set_helpful(true) from same voter is idempotent (no double-count).
  const dup = await community(memberReq('v1', 'Voter 1', {
    action: 'set_helpful',
    targetType: 'post',
    targetId: postB.postId,
    helpful: true,
  }));
  assert.equal(dup.idempotentReplay, true);
  assert.equal(dup.helpfulCount, 5);

  // Now postA gets 5 votes -> TIE at 5 -> earlier submission (postA) takes #1!
  for (let i = 1; i <= 5; i++) {
    clock = new Date(`2026-12-14T11:${10 + i}:00Z`);
    await community(memberReq(`u${i}`, `Voter U${i}`, {
      action: 'set_helpful',
      targetType: 'post',
      targetId: postA.postId,
      helpful: true,
    }));
  }
  assert.equal(
      db._store.get('DictionaryCommunitySummary/pace-speed').activePrimaryPostId,
      postA.postId,
  );
  // pace-gait remains untouched (meanings are strictly independent).
  assert.equal(db._store.get('DictionaryCommunitySummary/pace-gait'), undefined);

  // Moderator hides postA -> immediate fallback to next qualifying candidate (postB).
  await moderate(memberReq('mod1', 'Mod', {
    action: 'hide_post',
    postId: postA.postId,
    reason: 'Off-topic',
  }, {moderator: true}));
  assert.equal(
      db._store.get('DictionaryCommunitySummary/pace-speed').activePrimaryPostId,
      postB.postId,
  );

  // Moderator restores postA -> postA re-enters ranking and reclaims #1 on tie.
  await moderate(memberReq('mod1', 'Mod', {
    action: 'restore_post',
    postId: postA.postId,
    reason: 'Reviewed ok',
  }, {moderator: true}));
  assert.equal(
      db._store.get('DictionaryCommunitySummary/pace-speed').activePrimaryPostId,
      postA.postId,
  );

  // Moderator invalidates u1's vote -> postA drops to 4 -> postB (5) takes #1, postA stays contentLocked.
  const inv = await moderate(memberReq('mod1', 'Mod', {
    action: 'invalidate_contributor_votes',
    uid: 'u1',
    reason: 'Coordinated sockpuppet account',
  }, {moderator: true}));
  assert.equal(inv.invalidatedCount, 1);
  assert.equal(
      db._store.get('DictionaryCommunitySummary/pace-speed').activePrimaryPostId,
      postB.postId,
  );
  assert.equal(db._store.get(`DictionaryCommunityPosts/${postA.postId}`).contentLocked, true);
  // Invalidated voter cannot re-vote on that post.
  await assert.rejects(
      () => community(memberReq('u1', 'Voter U1', {
        action: 'set_helpful',
        targetType: 'post',
        targetId: postA.postId,
        helpful: true,
      })),
      /invalidated by moderation/i,
  );
});

test('Scenario 5 & 7: admin Safety Pin, pinned post withdrawal falls back to baseline, not_adopted does not disqualify', async () => {
  const db = baseDb({minPrimaryVotes: 5});
  const community = dictionaryCommunityHandler(db);
  const moderate = moderateDictionaryCommunityHandler(db);

  const post = await community(memberReq('a1', 'Rider One', {
    action: 'create_post',
    kind: 'definition',
    targetScope: 'meaning',
    meaningId: 'half-halt',
    definition: 'A rebalancing ask through seat and hand.',
  }));

  // Admin pins post even with 0 votes (explicit HRC intervention).
  const pinRes = await moderate(memberReq('admin1', 'Matt', {
    action: 'set_primary_override',
    meaningId: 'half-halt',
    mode: 'pin_post',
    postId: post.postId,
    expectedContentRevision: 1,
    publicReason: 'Featured clear explanation.',
  }, {admin: true}));
  assert.equal(pinRes.activePrimaryPostId, post.postId);

  // Editorial review marks post not_adopted for baseline -> stays visible & ranked!
  await moderate(memberReq('admin1', 'Matt', {
    action: 'set_post_outcome',
    postId: post.postId,
    reviewStatus: 'not_adopted',
    resolutionNote: 'Keeping baseline phrasing concise; community wording stays open.',
  }, {admin: true}));
  assert.equal(
      db._store.get(`DictionaryCommunityPosts/${post.postId}`).reviewStatus,
      'not_adopted',
  );
  assert.equal(
      db._store.get('DictionaryCommunitySummary/half-halt').activePrimaryPostId,
      post.postId,
  );

  // Author withdraws pinned post -> falls back to baseline (null), never resurrects!
  await community(memberReq('a1', 'Rider One', {
    action: 'withdraw_post',
    postId: post.postId,
  }));
  const summary = db._store.get('DictionaryCommunitySummary/half-halt');
  assert.equal(summary.activePrimaryPostId, null);
  assert.equal(summary.primaryOverride.mode, 'auto');
});

test('Scenario 11: suspended member blocked from posting/voting, still allowed to withdraw and report; moderator cannot admin', async () => {
  const db = baseDb();
  const community = dictionaryCommunityHandler(db);
  const moderate = moderateDictionaryCommunityHandler(db);

  const p1 = await community(memberReq('u1', 'User One', {
    action: 'create_post',
    kind: 'note',
    targetScope: 'meaning',
    meaningId: 'half-halt',
    body: 'My barn note.',
  }));
  const p2 = await community(memberReq('u2', 'User Two', {
    action: 'create_post',
    kind: 'note',
    targetScope: 'meaning',
    meaningId: 'half-halt',
    body: 'Another note.',
  }));

  // Moderator suspends u1.
  await moderate(memberReq('mod1', 'Mod', {
    action: 'suspend_contributor',
    uid: 'u1',
    reason: 'Repeated spam',
  }, {moderator: true}));

  // u1 cannot create new posts or vote.
  await assert.rejects(
      () => community(memberReq('u1', 'User One', {
        action: 'create_post',
        kind: 'note',
        targetScope: 'meaning',
        meaningId: 'half-halt',
        body: 'More spam',
      })),
      /suspended/i,
  );
  await assert.rejects(
      () => community(memberReq('u1', 'User One', {
        action: 'set_helpful',
        targetType: 'post',
        targetId: p2.postId,
        helpful: true,
      })),
      /suspended/i,
  );

  // u1 CAN still withdraw own post and submit a deduplicated safety report!
  const withdrawRes = await community(memberReq('u1', 'User One', {
    action: 'withdraw_post',
    postId: p1.postId,
  }));
  assert.equal(withdrawRes.visibility, 'removed');

  const rep1 = await community(memberReq('u1', 'User One', {
    action: 'report_content',
    targetType: 'post',
    targetId: p2.postId,
    reason: 'unsafe_advice',
    details: 'Safety concern',
  }));
  assert.equal(rep1.idempotentReplay, false);
  const rep2 = await community(memberReq('u1', 'User One', {
    action: 'report_content',
    targetType: 'post',
    targetId: p2.postId,
    reason: 'unsafe_advice',
    details: 'Duplicate click',
  }));
  assert.equal(rep2.idempotentReplay, true);
  // Report never auto-hides p2.
  assert.equal(db._store.get(`DictionaryCommunityPosts/${p2.postId}`).visibility, 'visible');

  // Moderator cannot publish groups or set pins or set editorial outcomes.
  await assert.rejects(
      () => moderate(memberReq('mod1', 'Mod', {
        action: 'publish_groups',
        expectedManifestVersion: 0,
        groups: [],
      }, {moderator: true})),
      /verified administrator/i,
  );
  await assert.rejects(
      () => moderate(memberReq('mod1', 'Mod', {
        action: 'set_primary_override',
        meaningId: 'half-halt',
        mode: 'pin_baseline',
        publicReason: 'Test',
      }, {moderator: true})),
      /verified administrator/i,
  );
});

test('Scenario 8, 9, 10 (G2): publish_groups validation, idempotency, rollback, empty manifest, and sharePreview integration', async () => {
  const db = baseDb();
  const moderate = moderateDictionaryCommunityHandler(db);

  // Rejects unpublished sense entryId.
  await assert.rejects(
      () => moderate(memberReq('admin1', 'Matt', {
        action: 'publish_groups',
        expectedManifestVersion: 0,
        groups: [{
          groupId: 'grp_test',
          slug: 'test-word',
          headword: 'Test Word',
          lookupKeys: ['test word'],
          senses: [
            {entryId: 'pace-speed', label: 'A', order: 1},
            {entryId: 'unpublished-entry', label: 'B', order: 2},
          ],
        }],
      }, {admin: true})),
      /must be a published/i,
  );

  // Rejects group slug colliding with an unrelated published meaning slug.
  await assert.rejects(
      () => moderate(memberReq('admin1', 'Matt', {
        action: 'publish_groups',
        expectedManifestVersion: 0,
        groups: [{
          groupId: 'grp_pace',
          slug: 'half-halt',
          headword: 'Pace',
          lookupKeys: ['pace'],
          senses: [
            {entryId: 'pace-speed', label: 'Speed', order: 1},
            {entryId: 'pace-gait', label: 'Gait', order: 2},
          ],
        }],
      }, {admin: true})),
      /collides with an existing published meaning/i,
  );

  // Valid publish with route alias + idempotent operationId replay.
  const pub1 = await moderate(memberReq('admin1', 'Matt', {
    action: 'publish_groups',
    expectedManifestVersion: 0,
    operationId: 'op_publish_v1',
    groups: [{
      groupId: 'grp_pace',
      slug: 'pace',
      headword: 'Pace',
      lookupKeys: ['pace', 'pacing'],
      routeAliases: ['pace-overview'],
      senses: [
        {entryId: 'pace-speed', label: 'Speed', order: 1},
        {entryId: 'pace-gait', label: 'Gait', order: 2},
      ],
    }],
  }, {admin: true}));
  assert.equal(pub1.manifestVersion, 1);
  assert.equal(pub1.idempotentReplay, false);
  assert.equal(db._store.get('DictionaryPublic/catalogue').groupsVersion, 1);

  const replay = await moderate(memberReq('admin1', 'Matt', {
    action: 'publish_groups',
    expectedManifestVersion: 0,
    operationId: 'op_publish_v1',
    groups: [],
  }, {admin: true}));
  assert.equal(replay.idempotentReplay, true);
  assert.equal(replay.manifestVersion, 1);

  // sharePreview resolves the newly published route alias & composes baseline descriptions!
  const handler = sharePreviewHandler(db, {
    fetchFn: async () => ({ok: false}),
    groupsCacheTtlMs: 0,
  });
  let sentHtml = '';
  const mockRes = {
    set: () => {},
    status: () => ({send: (html) => { sentHtml = html; }}),
  };
  await handler({
    headers: {host: 'horseandriderscompanion.com'},
    path: '/Dictionary/pace-overview',
  }, mockRes);
  assert.match(sentHtml, /Pace — Equestrian Dictionary/);
  assert.match(sentHtml, /1\. The rate of ground covered/);
  assert.match(sentHtml, /2\. A two-beat lateral gait/);
  assert.match(sentHtml, /\/Dictionary\/pace"/);

  // Explicitly publishing empty groups: [] is honored (does NOT resurrect bundled defaults).
  const emptyPub = await moderate(memberReq('admin1', 'Matt', {
    action: 'publish_groups',
    expectedManifestVersion: 1,
    groups: [],
    note: 'Temporarily ungroup all',
  }, {admin: true}));
  assert.equal(emptyPub.manifestVersion, 2);
  assert.equal(emptyPub.groupCount, 0);

  const loader = createWordGroupsLoader({cacheTtlMs: 0});
  const loadedEmpty = await loader(db);
  assert.equal(loadedEmpty.manifestVersion, 2);
  assert.deepEqual(loadedEmpty.groups, []);

  // Malformed/unsupported schema falls back cleanly to bundled defaults (or last-known-good).
  assert.equal(parseWordGroupsManifest({schemaVersion: 99, manifestVersion: 5, groups: []}), null);
  assert.ok(validateWordGroupsList(DEFAULT_WORD_GROUPS).length === 4);
  assert.equal(selectPrimaryCandidate({meaningId: 'pace-speed', candidates: []}).winner, null);
});
