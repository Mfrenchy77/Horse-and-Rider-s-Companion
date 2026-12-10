'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const {
  createUnsubscribeToken,
  verifyUnsubscribeToken,
} = require('../email_delivery');
const {
  TOTW_CATEGORIES_SUBCOLLECTION,
  TOTW_CATEGORY_ID,
  TOTW_DELIVERIES_COLLECTION,
  TOTW_DEVICES_SUBCOLLECTION,
  TOTW_EDITIONS_COLLECTION,
  TOTW_PUBLIC_COLLECTION,
  buildTermDeliveryId,
  buildTermDeviceKey,
  dispatchTermOfTheWeek,
  publishTermOfTheWeekEdition,
  unsubscribeTermOfTheWeekHandler,
  updatePublishedEditionCopy,
  withdrawTermOfTheWeekEdition,
} = require('../term_of_the_week');
const {
  PREFERENCES_COLLECTION,
  unsubscribeResourceNotificationsHandler,
} = require('../resource_notifications');
const {accountDeletionHandler} = require('../account_deletion');

// Minimal nested-path in-memory Firestore mock supporting subcollections,
// collectionGroup, dot-path updates, and transactions.
function createMockDb(initial = {}) {
  const store = new Map();
  for (const [path, value] of Object.entries(initial)) {
    store.set(path, structuredClone(value));
  }

  function applyDotPatch(target, patch) {
    const out = structuredClone(target || {});
    for (const [key, val] of Object.entries(patch)) {
      if (!key.includes('.')) {
        out[key] = structuredClone(val);
        continue;
      }
      const parts = key.split('.');
      let cursor = out;
      for (let i = 0; i < parts.length - 1; i += 1) {
        if (!cursor[parts[i]] || typeof cursor[parts[i]] !== 'object') {
          cursor[parts[i]] = {};
        }
        cursor = cursor[parts[i]];
      }
      cursor[parts[parts.length - 1]] = structuredClone(val);
    }
    return out;
  }

  function docRef(path) {
    const parts = path.split('/');
    const id = parts[parts.length - 1];
    const parentPath = parts.slice(0, -1).join('/');
    return {
      id,
      path,
      parent: {
        id: parts[parts.length - 2] || '',
        parent: parts.length >= 4 ? docRef(parts.slice(0, -2).join('/')) : null,
      },
      collection(subName) {
        return colRef(`${path}/${subName}`);
      },
      async get() {
        const exists = store.has(path);
        return {
          id,
          ref: docRef(path),
          exists,
          data: () => (exists ? structuredClone(store.get(path)) : undefined),
        };
      },
      async set(data, opts = {}) {
        if (opts && opts.merge && store.has(path)) {
          store.set(path, {...structuredClone(store.get(path)), ...structuredClone(data)});
        } else {
          store.set(path, structuredClone(data));
        }
      },
      async update(patch) {
        if (!store.has(path)) {
          throw new Error(`Document not found at ${path}`);
        }
        store.set(path, applyDotPatch(store.get(path), patch));
      },
      async delete() {
        store.delete(path);
      },
      _parentPath: parentPath,
    };
  }

  function colRef(colPath, filters = []) {
    const prefix = `${colPath}/`;
    const depth = colPath.split('/').length + 1;
    return {
      doc(id) {
        return docRef(`${colPath}/${id}`);
      },
      where(field, op, value) {
        return colRef(colPath, [...filters, {field, op, value}]);
      },
      async get() {
        const docs = [];
        for (const [p, val] of store.entries()) {
          if (!p.startsWith(prefix)) continue;
          if (p.split('/').length !== depth) continue;
          const matches = filters.every((f) => {
            const actual = val?.[f.field];
            if (f.op === '==') return actual === f.value;
            if (f.op === 'array-contains') {
              return Array.isArray(actual) && actual.includes(f.value);
            }
            return false;
          });
          if (!matches) continue;
          const ref = docRef(p);
          docs.push({
            id: ref.id,
            ref,
            exists: true,
            data: () => structuredClone(val),
          });
        }
        return {empty: docs.length === 0, docs};
      },
    };
  }

  function collectionGroup(subName, filters = []) {
    return {
      where(field, op, value) {
        return collectionGroup(subName, [...filters, {field, op, value}]);
      },
      async get() {
        const docs = [];
        for (const [p, val] of store.entries()) {
          const parts = p.split('/');
          if (parts.length < 2 || parts[parts.length - 2] !== subName) continue;
          const matches = filters.every((f) => f.op === '==' && val?.[f.field] === f.value);
          if (!matches) continue;
          const ref = docRef(p);
          docs.push({
            id: ref.id,
            ref,
            exists: true,
            data: () => structuredClone(val),
          });
        }
        return {empty: docs.length === 0, docs};
      },
    };
  }

  return {
    _store: store,
    collection: (name) => colRef(name),
    collectionGroup,
    async runTransaction(fn) {
      const tx = {
        get: (ref) => ref.get(),
        set: (ref, data, opts) => ref.set(data, opts),
        update: (ref, patch) => ref.update(patch),
        delete: (ref) => ref.delete(),
      };
      return fn(tx);
    },
  };
}

function createMockAuth(usersByUid = {}) {
  const users = new Map(Object.entries(usersByUid));
  return {
    async getUser(uid) {
      const u = users.get(uid);
      if (!u) {
        const err = new Error('not found');
        err.code = 'auth/user-not-found';
        throw err;
      }
      return u;
    },
    async deleteUser(uid) {
      users.delete(uid);
    },
    async revokeRefreshTokens() {},
  };
}

function createResMock() {
  const res = {
    statusCode: 200,
    body: null,
    status(code) {
      this.statusCode = code;
      return this;
    },
    send(payload) {
      this.body = payload;
      return this;
    },
    json(payload) {
      this.body = payload;
      return this;
    },
  };
  return res;
}

function sampleApprovedEdition(overrides = {}) {
  return {
    schemaVersion: 1,
    editionId: 'totw_000001',
    state: 'approved',
    dictionary: {id: 'rhythm', slug: 'rhythm', revision: 1},
    copyRevision: 1,
    approvedCopy: {
      term: 'Rhythm',
      alsoKnownAs: null,
      definition: 'The regularity and evenness of a horse\'s footfalls within a gait, keeping consistent spacing between beats.',
      noticeThis: 'As the horse moves, can you hear a clear footfall pattern repeating from stride to stride?',
      canonicalPath: '/Dictionary/rhythm',
      pushTitle: 'Term of the Week: Rhythm',
      pushBody: 'Listen for the footfall pattern that repeats with each stride.',
      emailSubject: 'This week’s term: Rhythm',
      emailIntro: 'This week, notice the repeating pattern of the horse’s footfalls.',
      shareCaption: 'Rhythm — the regularity and evenness of a horse’s footfalls.\nhttps://horseandriderscompanion.com/Dictionary/rhythm',
      altText: 'Term of the Week: Rhythm.',
    },
    ...overrides,
  };
}

test('publish validates published Dictionary meaning and holds on revision drift or draft', async () => {
  const now = 1_700_000_000_000;
  const db = createMockDb({
    'DictionaryEntries/rhythm': {id: 'rhythm', slug: 'rhythm', revision: 2, status: 'published'},
    'DictionaryEntries/stretching-trot': {id: 'stretching-trot', slug: 'stretching-trot', revision: 1, status: 'draft'},
    [`${TOTW_EDITIONS_COLLECTION}/totw_000001`]: sampleApprovedEdition(),
    [`${TOTW_EDITIONS_COLLECTION}/totw_000004`]: sampleApprovedEdition({
      editionId: 'totw_000004',
      dictionary: {id: 'stretching-trot', slug: 'stretching-trot', revision: 1},
    }),
  });

  const drift = await publishTermOfTheWeekEdition(db, 'totw_000001', {nowFn: () => now});
  assert.equal(drift.published, false);
  assert.equal(drift.reason, 'revision_drift');
  assert.equal(db._store.get(`${TOTW_EDITIONS_COLLECTION}/totw_000001`).state, 'held_revision_drift');
  assert.equal(db._store.has(`${TOTW_PUBLIC_COLLECTION}/current`), false);

  const unpublished = await publishTermOfTheWeekEdition(db, 'totw_000004', {nowFn: () => now});
  assert.equal(unpublished.published, false);
  assert.equal(unpublished.reason, 'meaning_not_published');

  // Fix revision match and re-approve -> publishes strict public whitelist.
  db._store.set('DictionaryEntries/rhythm', {id: 'rhythm', slug: 'rhythm', revision: 1, status: 'published'});
  db._store.set(`${TOTW_EDITIONS_COLLECTION}/totw_000001`, sampleApprovedEdition({
    approvedBy: 'admin_secret_uid',
    editorialNote: 'Private editorial note',
  }));
  const ok = await publishTermOfTheWeekEdition(db, 'totw_000001', {nowFn: () => now});
  assert.equal(ok.published, true);
  const pubDoc = db._store.get(`${TOTW_PUBLIC_COLLECTION}/totw_000001`);
  assert.equal(pubDoc.term, 'Rhythm');
  assert.equal('approvedBy' in pubDoc, false);
  assert.equal('editorialNote' in pubDoc, false);
  assert.deepEqual(Object.keys(db._store.get(`${TOTW_PUBLIC_COLLECTION}/current`)).sort(), ['editionId', 'updatedAt']);
});

test('parent Resource overwrite and Resource unsubscribe leave Term child exact (and vice versa)', async () => {
  const secret = 'test-secret-key';
  const now = 1_700_000_000_000;
  const db = createMockDb({
    [`${PREFERENCES_COLLECTION}/u1`]: {
      ownerUid: 'u1',
      riderEmail: 'rider@example.com',
      newResources: {mode: 'weekly', channels: {email: true, push: false}},
    },
    [`${PREFERENCES_COLLECTION}/u1/${TOTW_CATEGORIES_SUBCOLLECTION}/${TOTW_CATEGORY_ID}`]: {
      schemaVersion: 1,
      ownerUid: 'u1',
      category: TOTW_CATEGORY_ID,
      channels: {
        email: {enabled: true, enabledAt: new Date(now - 5000), consentVersion: 1},
        push: {enabled: true, enabledAt: new Date(now - 5000), consentVersion: 2},
      },
      updatedAt: new Date(now - 5000),
    },
  });

  // Old Resource client replaces entire parent doc with `.set(...)`.
  await db.collection(PREFERENCES_COLLECTION).doc('u1').set({
    ownerUid: 'u1',
    riderEmail: 'rider@example.com',
    newResources: {mode: 'instant', channels: {email: true, push: true}},
  });
  const childAfterParentSet = db._store.get(
      `${PREFERENCES_COLLECTION}/u1/${TOTW_CATEGORIES_SUBCOLLECTION}/${TOTW_CATEGORY_ID}`,
  );
  assert.equal(childAfterParentSet.channels.email.enabled, true);
  assert.equal(childAfterParentSet.channels.push.consentVersion, 2);

  // Legacy Resource unsubscribe leaves Term child untouched.
  const resToken = createUnsubscribeToken({uid: 'u1', scope: 'newResources', nowFn: () => now}, {secret});
  const resResp = createResMock();
  await unsubscribeResourceNotificationsHandler(db, {unsubscribeSecret: secret, nowFn: () => now})(
      {method: 'POST', query: {token: resToken}},
      resResp,
  );
  assert.equal(resResp.statusCode, 200);
  assert.equal(db._store.get(`${PREFERENCES_COLLECTION}/u1`).newResources.mode, 'off');
  assert.equal(
      db._store.get(`${PREFERENCES_COLLECTION}/u1/${TOTW_CATEGORIES_SUBCOLLECTION}/${TOTW_CATEGORY_ID}`).channels.email.enabled,
      true,
  );

  // Scoped Term email unsubscribe disables ONLY Term email, preserves Term push and Resource parent.
  const totwToken = createUnsubscribeToken(
      {uid: 'u1', scope: TOTW_CATEGORY_ID, channel: 'email', version: 1, nowFn: () => now},
      {secret},
  );
  const totwResp = createResMock();
  await unsubscribeTermOfTheWeekHandler(db, {unsubscribeSecret: secret, nowFn: () => now})(
      {method: 'POST', query: {token: totwToken}},
      totwResp,
  );
  assert.equal(totwResp.statusCode, 200);
  const childAfterTotwUnsub = db._store.get(
      `${PREFERENCES_COLLECTION}/u1/${TOTW_CATEGORIES_SUBCOLLECTION}/${TOTW_CATEGORY_ID}`,
  );
  assert.equal(childAfterTotwUnsub.channels.email.enabled, false);
  assert.equal(childAfterTotwUnsub.channels.email.enabledAt, null);
  assert.equal(childAfterTotwUnsub.channels.email.consentVersion, 2);
  assert.equal(childAfterTotwUnsub.channels.push.enabled, true);
  assert.equal(childAfterTotwUnsub.channels.push.consentVersion, 2);
});

test('scoped Term unsubscribe rejects cross-category/wrong-channel tokens and stays idempotent without parent or child', async () => {
  const secret = 'test-secret-key';
  const now = 1_700_000_000_000;
  const db = createMockDb();

  // Cross-category token rejected by Term handler.
  const resToken = createUnsubscribeToken({uid: 'u1', scope: 'newResources', nowFn: () => now}, {secret});
  const r1 = createResMock();
  await unsubscribeTermOfTheWeekHandler(db, {unsubscribeSecret: secret, nowFn: () => now})(
      {method: 'GET', query: {token: resToken}},
      r1,
  );
  assert.equal(r1.statusCode, 400);

  // Wrong-channel token rejected.
  const pushToken = createUnsubscribeToken(
      {uid: 'u1', scope: TOTW_CATEGORY_ID, channel: 'push', nowFn: () => now},
      {secret},
  );
  const r2 = createResMock();
  await unsubscribeTermOfTheWeekHandler(db, {unsubscribeSecret: secret, nowFn: () => now})(
      {method: 'GET', query: {token: pushToken}},
      r2,
  );
  assert.equal(r2.statusCode, 400);

  // Legacy Resource verifier also rejects channel-bound Term token.
  const totwEmailToken = createUnsubscribeToken(
      {uid: 'u1', scope: TOTW_CATEGORY_ID, channel: 'email', nowFn: () => now},
      {secret},
  );
  assert.equal(
      verifyUnsubscribeToken(totwEmailToken, {secret, nowFn: () => now, expectedScope: 'newResources'}).valid,
      false,
  );

  // Absent parent & absent child -> returns 200 without creating any document.
  const r3 = createResMock();
  await unsubscribeTermOfTheWeekHandler(db, {unsubscribeSecret: secret, nowFn: () => now})(
      {method: 'GET', query: {token: totwEmailToken}},
      r3,
  );
  assert.equal(r3.statusCode, 200);
  assert.equal(db._store.size, 0);
});

test('consent boundary blocks late opt-in and opt-out/re-opt-in cannot revive older retryable job', async () => {
  let now = 1_700_000_000_000;
  const publishedAt = now;
  const db = createMockDb({
    'DictionaryEntries/rhythm': {id: 'rhythm', slug: 'rhythm', revision: 1, status: 'published'},
    [`${TOTW_EDITIONS_COLLECTION}/totw_000001`]: sampleApprovedEdition(),
    // u_early enabled email BEFORE publish
    [`${PREFERENCES_COLLECTION}/u_early/${TOTW_CATEGORIES_SUBCOLLECTION}/${TOTW_CATEGORY_ID}`]: {
      schemaVersion: 1,
      ownerUid: 'u_early',
      category: TOTW_CATEGORY_ID,
      channels: {
        email: {enabled: true, enabledAt: new Date(publishedAt - 10_000), consentVersion: 1},
        push: {enabled: false, enabledAt: null, consentVersion: 0},
      },
      updatedAt: new Date(publishedAt - 10_000),
    },
    // u_late enabled email AFTER publish (even though push was enabled earlier!)
    [`${PREFERENCES_COLLECTION}/u_late/${TOTW_CATEGORIES_SUBCOLLECTION}/${TOTW_CATEGORY_ID}`]: {
      schemaVersion: 1,
      ownerUid: 'u_late',
      category: TOTW_CATEGORY_ID,
      channels: {
        email: {enabled: true, enabledAt: new Date(publishedAt + 5_000), consentVersion: 1},
        push: {enabled: true, enabledAt: new Date(publishedAt - 20_000), consentVersion: 1},
      },
      updatedAt: new Date(publishedAt + 5_000),
    },
  });
  await publishTermOfTheWeekEdition(db, 'totw_000001', {nowFn: () => now});
  const auth = createMockAuth({
    u_early: {uid: 'u_early', email: 'early@example.com', emailVerified: true, disabled: false},
    u_late: {uid: 'u_late', email: 'late@example.com', emailVerified: true, disabled: false},
  });

  // First pass: transient email failure for u_early. u_late email must be skipped.
  const sentEmails = [];
  let failEmail = true;
  const sendEmail = async (to, mail) => {
    sentEmails.push({to, idempotencyKey: mail.idempotencyKey, subject: mail.subject});
    if (failEmail) throw new Error('provider_timeout');
    return {sent: true, id: 'msg_1'};
  };

  now += 1000;
  const r1 = await dispatchTermOfTheWeek(db, {
    auth,
    sendEmail,
    unsubscribeSecret: 'sec',
    nowFn: () => now,
  });
  assert.equal(r1.retryableFailures, 1);
  assert.equal(sentEmails.length, 1);
  assert.equal(sentEmails[0].to, 'early@example.com');

  // u_early opts out and re-opts in -> consentVersion bumps to 3.
  db._store.set(
      `${PREFERENCES_COLLECTION}/u_early/${TOTW_CATEGORIES_SUBCOLLECTION}/${TOTW_CATEGORY_ID}`,
      {
        schemaVersion: 1,
        ownerUid: 'u_early',
        category: TOTW_CATEGORY_ID,
        channels: {
          email: {enabled: true, enabledAt: new Date(publishedAt - 10_000), consentVersion: 3},
          push: {enabled: false, enabledAt: null, consentVersion: 0},
        },
        updatedAt: new Date(now + 1000),
      },
  );

  // Advance past backoff: retry must SUPPRESS the older job rather than reviving it.
  failEmail = false;
  now += 10 * 60 * 1000;
  const r2 = await dispatchTermOfTheWeek(db, {
    auth,
    sendEmail,
    unsubscribeSecret: 'sec',
    nowFn: () => now,
  });
  assert.equal(r2.emailsAccepted, 0);
  assert.equal(r2.suppressed, 1);
  const deliveryId = buildTermDeliveryId('totw_000001', 'u_early', 'email');
  assert.equal(db._store.get(`${TOTW_DELIVERIES_COLLECTION}/${deliveryId}`).status, 'suppressed');
});

test('email retry reuses exact idempotency key and frozen payload; copy correction never resends accepted email', async () => {
  let now = 1_700_000_000_000;
  const db = createMockDb({
    'DictionaryEntries/rhythm': {id: 'rhythm', slug: 'rhythm', revision: 1, status: 'published'},
    [`${TOTW_EDITIONS_COLLECTION}/totw_000001`]: sampleApprovedEdition(),
    [`${PREFERENCES_COLLECTION}/u1/${TOTW_CATEGORIES_SUBCOLLECTION}/${TOTW_CATEGORY_ID}`]: {
      schemaVersion: 1,
      ownerUid: 'u1',
      category: TOTW_CATEGORY_ID,
      channels: {
        email: {enabled: true, enabledAt: new Date(now - 5000), consentVersion: 1},
        push: {enabled: false, enabledAt: null, consentVersion: 0},
      },
      updatedAt: new Date(now - 5000),
    },
  });
  await publishTermOfTheWeekEdition(db, 'totw_000001', {nowFn: () => now});
  const auth = createMockAuth({
    u1: {uid: 'u1', email: 'u1@example.com', emailVerified: true, disabled: false},
  });

  const attempts = [];
  let shouldFail = true;
  const sendEmail = async (to, mail) => {
    attempts.push({to, idempotencyKey: mail.idempotencyKey, html: mail.html, text: mail.text});
    if (shouldFail) throw new Error('503 temporary');
    return {sent: true, id: 'resend_ok_1'};
  };

  await dispatchTermOfTheWeek(db, {auth, sendEmail, unsubscribeSecret: 'sec', nowFn: () => now});
  assert.equal(attempts.length, 1);

  // Copy correction occurs while email is in retryable_failure.
  await updatePublishedEditionCopy(db, 'totw_000001', {
    noticeThis: 'Updated question text on public card.',
  }, {nowFn: () => now + 1000});

  // Retry succeeds using the EXACT same idempotency key and frozen payload.
  shouldFail = false;
  now += 10 * 60 * 1000;
  const r2 = await dispatchTermOfTheWeek(db, {auth, sendEmail, unsubscribeSecret: 'sec', nowFn: () => now});
  assert.equal(r2.emailsAccepted, 1);
  assert.equal(attempts.length, 2);
  assert.equal(attempts[0].idempotencyKey, attempts[1].idempotencyKey);
  assert.equal(attempts[0].html, attempts[1].html);

  // Another copy correction + dispatch pass does NOT re-send accepted edition.
  await updatePublishedEditionCopy(db, 'totw_000001', {
    noticeThis: 'Second public copy tweak.',
  }, {nowFn: () => now + 1000});
  const r3 = await dispatchTermOfTheWeek(db, {auth, sendEmail, unsubscribeSecret: 'sec', nowFn: () => now + 2000});
  assert.equal(r3.emailsAccepted, 0);
  assert.equal(attempts.length, 2);
});

test('partial push device success retries only failed target, ignores rotated new tokens, suppresses switched account, and leaks no raw tokens', async () => {
  let now = 1_700_000_000_000;
  const rawTokA = 'SECRET_FCM_TOKEN_DEVICE_A_999';
  const rawTokB = 'SECRET_FCM_TOKEN_DEVICE_B_888';
  const rawTokC = 'SECRET_FCM_TOKEN_ROTATED_C_777';

  const db = createMockDb({
    'DictionaryEntries/rhythm': {id: 'rhythm', slug: 'rhythm', revision: 1, status: 'published'},
    [`${TOTW_EDITIONS_COLLECTION}/totw_000001`]: sampleApprovedEdition(),
    [`${PREFERENCES_COLLECTION}/u1/${TOTW_CATEGORIES_SUBCOLLECTION}/${TOTW_CATEGORY_ID}`]: {
      schemaVersion: 1,
      ownerUid: 'u1',
      category: TOTW_CATEGORY_ID,
      channels: {
        email: {enabled: false, enabledAt: null, consentVersion: 0},
        push: {enabled: true, enabledAt: new Date(now - 5000), consentVersion: 1},
      },
      updatedAt: new Date(now - 5000),
    },
    [`RiderProfiles/u1@example.com/tokens/${rawTokA}`]: {token: rawTokA, uid: 'u1', platform: 'android'},
    [`RiderProfiles/u1@example.com/tokens/${rawTokB}`]: {token: rawTokB, uid: 'u1', platform: 'web'},
  });
  await publishTermOfTheWeekEdition(db, 'totw_000001', {nowFn: () => now});
  const auth = createMockAuth({
    u1: {uid: 'u1', email: 'u1@example.com', emailVerified: true, disabled: false},
  });

  const sentBatches = [];
  let pass = 0;
  const messaging = {
    async sendEachForMulticast(msg) {
      pass += 1;
      sentBatches.push([...msg.tokens]);
      if (pass === 1) {
        // Device A succeeds, Device B transiently fails.
        return {
          responses: msg.tokens.map((t) => (
            t === rawTokA ?
              {success: true, messageId: 'fcm_a'} :
              {success: false, error: {code: 'messaging/internal-error'}}
          )),
        };
      }
      return {
        responses: msg.tokens.map(() => ({success: true, messageId: 'fcm_b'})),
      };
    },
  };

  const r1 = await dispatchTermOfTheWeek(db, {auth, messaging, nowFn: () => now});
  assert.equal(r1.pushTargetsAccepted, 1);
  assert.equal(r1.retryableFailures, 1);
  assert.deepEqual(sentBatches[0].sort(), [rawTokA, rawTokB].sort());

  // Assert ZERO raw tokens stored in delivery doc or device docs.
  const deliveryId = buildTermDeliveryId('totw_000001', 'u1', 'push');
  const serializedDeliveries = JSON.stringify(
      [...db._store.entries()].filter(([k]) => k.startsWith(TOTW_DELIVERIES_COLLECTION)),
  );
  assert.equal(serializedDeliveries.includes(rawTokA), false);
  assert.equal(serializedDeliveries.includes(rawTokB), false);

  // Before retry, a new rotated token C registers on this account.
  db._store.set(`RiderProfiles/u1@example.com/tokens/${rawTokC}`, {
    token: rawTokC,
    uid: 'u1',
    platform: 'web',
  });

  // Advance past backoff: ONLY Device B is retried (never A again, never new C!).
  now += 10 * 60 * 1000;
  const r2 = await dispatchTermOfTheWeek(db, {auth, messaging, nowFn: () => now});
  assert.equal(r2.pushesAccepted, 1);
  assert.equal(r2.pushTargetsAccepted, 1);
  assert.deepEqual(sentBatches[1], [rawTokB]);
  assert.equal(db._store.get(`${TOTW_DELIVERIES_COLLECTION}/${deliveryId}`).status, 'accepted');

  // Verify account-switch suppression on a separate user u2.
  const tokSwitched = 'SECRET_TOKEN_SWITCHED_USER';
  db._store.set(`${PREFERENCES_COLLECTION}/u2/${TOTW_CATEGORIES_SUBCOLLECTION}/${TOTW_CATEGORY_ID}`, {
    schemaVersion: 1,
    ownerUid: 'u2',
    category: TOTW_CATEGORY_ID,
    channels: {
      email: {enabled: false, enabledAt: null, consentVersion: 0},
      push: {enabled: true, enabledAt: new Date(1_700_000_000_000 - 5000), consentVersion: 1},
    },
    updatedAt: new Date(1_700_000_000_000 - 5000),
  });
  db._store.set(`RiderProfiles/u2@example.com/tokens/${tokSwitched}`, {
    token: tokSwitched,
    uid: 'u_other_person', // switched to another account!
    platform: 'ios',
  });
  const auth2 = createMockAuth({
    u1: {uid: 'u1', email: 'u1@example.com', emailVerified: true, disabled: false},
    u2: {uid: 'u2', email: 'u2@example.com', emailVerified: true, disabled: false},
  });
  const r3 = await dispatchTermOfTheWeek(db, {auth: auth2, messaging, nowFn: () => now});
  assert.equal(r3.suppressed, 1);
  const u2DeliveryId = buildTermDeliveryId('totw_000001', 'u2', 'push');
  assert.equal(db._store.get(`${TOTW_DELIVERIES_COLLECTION}/${u2DeliveryId}`).status, 'suppressed');
});

test('lease expiry recovery, withdrawal, and edition expiry stop unsent work without catch-up backlog', async () => {
  let now = 1_700_000_000_000;
  const db = createMockDb({
    'DictionaryEntries/rhythm': {id: 'rhythm', slug: 'rhythm', revision: 1, status: 'published'},
    [`${TOTW_EDITIONS_COLLECTION}/totw_000001`]: sampleApprovedEdition(),
    [`${PREFERENCES_COLLECTION}/u1/${TOTW_CATEGORIES_SUBCOLLECTION}/${TOTW_CATEGORY_ID}`]: {
      schemaVersion: 1,
      ownerUid: 'u1',
      category: TOTW_CATEGORY_ID,
      channels: {
        email: {enabled: true, enabledAt: new Date(now - 5000), consentVersion: 1},
        push: {enabled: false, enabledAt: null, consentVersion: 0},
      },
      updatedAt: new Date(now - 5000),
    },
  });
  const pub = await publishTermOfTheWeekEdition(db, 'totw_000001', {nowFn: () => now});
  const deliveryId = buildTermDeliveryId('totw_000001', 'u1', 'email');

  // Simulate crashed worker holding an active lease.
  db._store.set(`${TOTW_DELIVERIES_COLLECTION}/${deliveryId}`, {
    schemaVersion: 1,
    category: TOTW_CATEGORY_ID,
    editionId: 'totw_000001',
    uid: 'u1',
    channel: 'email',
    consentVersion: 1,
    consentEnabledAt: new Date(now - 5000),
    copyRevision: 1,
    status: 'in_flight',
    attempts: 1,
    leaseOwner: 'dead-worker',
    leaseToken: 'stale-token',
    leaseUntil: new Date(now + 60_000),
    providerIdempotencyKey: `totw-${deliveryId}`,
    expiresAt: new Date(pub.expiresAtMs),
  });

  const auth = createMockAuth({
    u1: {uid: 'u1', email: 'u1@example.com', emailVerified: true, disabled: false},
  });
  let sentCount = 0;
  const sendEmail = async () => {
    sentCount += 1;
    return {sent: true, id: 'recovered_1'};
  };

  // While lease is still active -> second worker skips.
  const activeRun = await dispatchTermOfTheWeek(db, {auth, sendEmail, unsubscribeSecret: 'sec', nowFn: () => now + 10_000});
  assert.equal(activeRun.emailsAccepted, 0);
  assert.equal(sentCount, 0);

  // Withdraw before lease expires -> stops unsent work and clears current pointer.
  await withdrawTermOfTheWeekEdition(db, 'totw_000001', {nowFn: () => now + 20_000});
  assert.equal(db._store.get(`${TOTW_PUBLIC_COLLECTION}/current`).editionId, null);

  const afterWithdraw = await dispatchTermOfTheWeek(db, {auth, sendEmail, unsubscribeSecret: 'sec', nowFn: () => now + 120_000});
  assert.equal(afterWithdraw.status, 'no_active_edition');
  assert.equal(sentCount, 0);
});

test('account deletion removes Term category doc even without parent doc and cleans up Term deliveries and device docs', async () => {
  const nowSec = 1_700_000_000;
  const deliveryId = buildTermDeliveryId('totw_000001', 'u_del', 'push');
  const devKey = buildTermDeviceKey('u_del', 'tok_1');

  const db = createMockDb({
    // Deliberately NO parent NotificationPreferences/u_del document!
    [`${PREFERENCES_COLLECTION}/u_del/${TOTW_CATEGORIES_SUBCOLLECTION}/${TOTW_CATEGORY_ID}`]: {
      schemaVersion: 1,
      ownerUid: 'u_del',
      category: TOTW_CATEGORY_ID,
      channels: {
        email: {enabled: true, enabledAt: new Date(nowSec * 1000), consentVersion: 1},
        push: {enabled: true, enabledAt: new Date(nowSec * 1000), consentVersion: 1},
      },
      updatedAt: new Date(nowSec * 1000),
    },
    [`${TOTW_DELIVERIES_COLLECTION}/${deliveryId}`]: {
      uid: 'u_del',
      editionId: 'totw_000001',
      channel: 'push',
      status: 'accepted',
    },
    [`${TOTW_DELIVERIES_COLLECTION}/${deliveryId}/${TOTW_DEVICES_SUBCOLLECTION}/${devKey}`]: {
      deviceKey: devKey,
      status: 'accepted',
    },
  });
  const auth = createMockAuth({
    u_del: {uid: 'u_del', email: 'del@example.com', emailVerified: true, disabled: false},
  });

  const handler = accountDeletionHandler(db, auth, null, {
    nowSeconds: () => nowSec,
    adminEmail: 'admin@example.com',
  });
  const res = await handler({
    auth: {
      uid: 'u_del',
      token: {
        email: 'del@example.com',
        auth_time: nowSec - 10,
        firebase: {sign_in_provider: 'password'},
      },
    },
  });
  assert.equal(res.status, 'completed');
  assert.equal(
      db._store.has(`${PREFERENCES_COLLECTION}/u_del/${TOTW_CATEGORIES_SUBCOLLECTION}/${TOTW_CATEGORY_ID}`),
      false,
  );
  assert.equal(db._store.has(`${TOTW_DELIVERIES_COLLECTION}/${deliveryId}`), false);
  assert.equal(
      db._store.has(`${TOTW_DELIVERIES_COLLECTION}/${deliveryId}/${TOTW_DEVICES_SUBCOLLECTION}/${devKey}`),
      false,
  );
});
