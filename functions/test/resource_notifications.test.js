/* eslint-disable require-jsdoc */
/* eslint max-len: ["error", { "code": 120, "ignoreUrls": true, "ignoreStrings": true, "ignoreTemplateLiterals": true, "ignoreComments": true }] */

'use strict';

const assert = require('node:assert/strict');
const {test} = require('node:test');
const {FieldValue} = require('firebase-admin/firestore');

const {
  createEmailSender,
  createUnsubscribeToken,
  verifyUnsubscribeToken,
} = require('../email_delivery');
const {
  DELIVERIES_COLLECTION,
  PREFERENCES_COLLECTION,
  RESOURCE_STATE_COLLECTION,
  WEEKLY_QUEUE_COLLECTION,
  formatInstantEmail,
  formatWeeklyRoundupEmail,
  onResourceWrittenHandler,
  profileIdForEmail,
  runWeeklyResourceRoundup,
  seedResourceNotificationBaseline,
  unsubscribeResourceNotificationsHandler,
} = require('../resource_notifications');

function createMockDb(seed = {}) {
  const store = new Map();
  for (const [k, v] of Object.entries(seed)) {
    store.set(k, structuredClone(v));
  }

  function makeSnap(docPath, data) {
    return {
      id: docPath.split('/').pop(),
      ref: makeRef(docPath),
      exists: data !== undefined,
      data: () => (data === undefined ? undefined : structuredClone(data)),
    };
  }

  function makeRef(docPath) {
    return {
      id: docPath.split('/').pop(),
      path: docPath,
      async get() {
        return makeSnap(docPath, store.get(docPath));
      },
      async set(data, opts = {}) {
        if (opts && opts.merge) {
          const prev = store.get(docPath) || {};
          store.set(docPath, {...prev, ...structuredClone(data)});
        } else {
          store.set(docPath, structuredClone(data));
        }
      },
      async update(patch) {
        const prev = store.get(docPath) || {};
        store.set(docPath, {...prev, ...structuredClone(patch)});
      },
      async delete() {
        store.delete(docPath);
      },
      collection(sub) {
        return makeCol(`${docPath}/${sub}`);
      },
    };
  }

  function getNested(obj, dottedField) {
    return String(dottedField)
        .split('.')
        .reduce((acc, part) => (acc && typeof acc === 'object' ? acc[part] : undefined), obj);
  }

  function makeQuery(colPath, filters = [], maxDocs = Infinity) {
    return {
      where(field, op, value) {
        return makeQuery(colPath, [...filters, {field, op, value}], maxDocs);
      },
      limit(count) {
        return makeQuery(colPath, filters, count);
      },
      select() {
        return this;
      },
      async get() {
        const prefix = `${colPath}/`;
        const docs = [];
        for (const [path, data] of store.entries()) {
          if (!path.startsWith(prefix)) continue;
          const rest = path.slice(prefix.length);
          if (rest.includes('/')) continue;
          const matches = filters.every(({field, op, value}) => {
            const actual = getNested(data, field);
            if (op === '==') return actual === value;
            if (op === 'in') return Array.isArray(value) && value.includes(actual);
            if (op === 'array-contains') return Array.isArray(actual) && actual.includes(value);
            return false;
          });
          if (matches) {
            docs.push(makeSnap(path, data));
            if (docs.length >= maxDocs) break;
          }
        }
        return {empty: docs.length === 0, docs};
      },
    };
  }

  function makeCol(colPath) {
    return {
      doc(id) {
        return makeRef(`${colPath}/${id}`);
      },
      where(field, op, value) {
        return makeQuery(colPath, [{field, op, value}]);
      },
      async get() {
        return makeQuery(colPath).get();
      },
    };
  }

  let txChain = Promise.resolve();
  return {
    store,
    collection(name) {
      return makeCol(name);
    },
    runTransaction(fn) {
      const tx = {
        async get(ref) {
          return ref.get();
        },
        set(ref, data, opts) {
          return ref.set(data, opts);
        },
        update(ref, patch) {
          // The delete trigger uses only an atomic bookmark removal.
          assert.deepEqual(Object.keys(patch), ['savedResourcesList']);
          const prev = store.get(ref.path).savedResourcesList;
          const savedResourcesList = prev.filter((id) => !patch.savedResourcesList.isEqual(FieldValue.arrayRemove(id)));
          return ref.update({savedResourcesList});
        },
      };
      const run = txChain.then(() => fn(tx));
      txChain = run.catch(() => {});
      return run;
    },
  };
}

function seedCoreSkills(db) {
  db.store.set('SkillsV2/rider.mounted.shoulder_in', {
    id: 'rider.mounted.shoulder_in',
    status: 'active',
    subject: 'rider',
    name: 'Shoulder-In',
    availableLevels: ['intermediate', 'advanced'],
    legacyIds: [],
  });
  db.store.set('SkillsV2/rider.mounted.half_pass', {
    id: 'rider.mounted.half_pass',
    status: 'active',
    subject: 'rider',
    name: 'Half-Pass',
    availableLevels: ['advanced'],
    legacyIds: [],
  });
  db.store.set('SkillsV2/rider.in_hand.turn_on_forehand', {
    id: 'rider.in_hand.turn_on_forehand',
    status: 'active',
    subject: 'rider',
    name: 'Turn on the Forehand',
    availableLevels: ['introductory', 'intermediate'],
    legacyIds: ['rider.in_hand.yield_hindquarters'],
  });
  db.store.set('SkillsV2/horse.mounted.shoulder_in', {
    id: 'horse.mounted.shoulder_in',
    status: 'active',
    subject: 'horse',
    name: 'Shoulder-In',
    availableLevels: ['intermediate', 'advanced'],
    legacyIds: ['horse.mounted.shoulder_in_horse'],
  });
}

function createFakeAuth(usersByUid) {
  return {
    async getUser(uid) {
      const user = usersByUid[uid];
      if (!user) {
        const err = new Error('User not found');
        err.code = 'auth/user-not-found';
        throw err;
      }
      return user;
    },
  };
}

function makeResourceEvent(resourceId, afterData, {beforeData = undefined, updateTimeMs} = {}) {
  return {
    params: {resourceId},
    data: {
      ...(beforeData !== undefined ? {
        before: beforeData === null ?
          {exists: false} :
          {
            exists: true,
            data: () => structuredClone(beforeData),
          },
      } : {}),
      after: afterData === null ?
        {exists: false} :
        {
          exists: true,
          updateTime: updateTimeMs ?? Date.UTC(2026, 11, 8, 12, 0, 0),
          data: () => structuredClone(afterData),
        },
    },
  };
}

test('confirmed deletion trims only the matching saved ID across pages, without sending or queuing alerts', async () => {
  const db = createMockDb({
    'Rider_Profile/other': {savedResourcesList: ['guide-2']},
    'Rider_Profile/empty': {name: 'No saves'},
    'Rider_Profile/member0/SkillProgress/walk': {state: 'learning'},
    'Public_Rider_Profile/member0': {name: 'Member'},
    'ResourceNotificationState/guide': {knownSkillIds: ['walk']},
    'NewResourceWeeklyQueue/previous': {resourceId: 'guide'},
    'Resources/guide-2': {skillTreeIds: ['walk']},
  });
  const expected = new Map(db.store);
  for (let i = 0; i < 103; i++) {
    const rider = {ownerUid: `user-${i}`, notes: ['Keep'], profileExtra: {order: i}};
    const path = `Rider_Profile/member${i}`;
    db.store.set(path, {...rider, savedResourcesList: ['other', 'guide', 'guide-2', 'guide']});
    expected.set(path, {...rider, savedResourcesList: ['other', 'guide-2']});
  }
  let pages = 0;
  const run = db.runTransaction;
  db.runTransaction = (fn) => {
    pages++;
    return run(fn);
  };
  const handler = onResourceWrittenHandler(db, {
    sendEmail: () => assert.fail('unexpected email'),
    messaging: {sendEachForMulticast: () => assert.fail('unexpected push')},
  });
  const event = makeResourceEvent('guide', null, {beforeData: {skillTreeIds: ['walk']}});
  assert.deepEqual(await handler(event), {status: 'ignored', reason: 'deleted'});
  assert.equal(pages, 2);
  assert.deepEqual(db.store, expected);
  await handler(event);
  assert.deepEqual(db.store, expected);
});

test('missing snapshots and a replay after recreation leave Saved intact', async () => {
  const db = createMockDb({'Rider_Profile/member': {savedResourcesList: ['guide']}});
  const handler = onResourceWrittenHandler(db);
  const event = makeResourceEvent('guide', null, {beforeData: {name: 'Old'}});
  await handler(makeResourceEvent('guide', null));
  await handler({params: event.params, data: {before: event.data.before}});
  db.store.set('Resources/guide', {name: 'Replacement'});
  await handler(event);
  assert.deepEqual(db.store.get('Rider_Profile/member').savedResourcesList, ['guide']);
});

test('each page rechecks that the Resource is still absent, even on retries', async () => {
  const db = createMockDb();
  for (let i = 0; i < 101; i++) {
    db.store.set(`Rider_Profile/member${i}`, {savedResourcesList: ['guide']});
  }
  const run = db.runTransaction;
  let attempts = 0;
  db.runTransaction = async (fn) => {
    if (++attempts === 2) throw new Error('temporary write failure');
    return run(fn);
  };
  const handler = onResourceWrittenHandler(db);
  const event = makeResourceEvent('guide', null, {beforeData: {}});
  await assert.rejects(handler(event), /temporary write failure/);
  assert.deepEqual(db.store.get('Rider_Profile/member0').savedResourcesList, []);
  assert.deepEqual(db.store.get('Rider_Profile/member100').savedResourcesList, ['guide']);
  db.store.set('Resources/guide', {name: 'Replacement'});
  await handler(event);
  assert.deepEqual(db.store.get('Rider_Profile/member100').savedResourcesList, ['guide']);
});

test('two-account complete scenario: recipient gets one exact push/email, sender gets none, deep link targets Resource', async () => {
  const db = createMockDb();
  seedCoreSkills(db);

  const recipientUid = 'uid-recipient';
  const recipientEmail = 'recipient@example.com';
  const recipientProfileId = profileIdForEmail(recipientEmail);
  const sharerUid = 'uid-sharer';
  const sharerEmail = 'sharer@example.com';
  const sharerProfileId = profileIdForEmail(sharerEmail);

  const enabledAtMs = Date.UTC(2026, 11, 8, 10, 0, 0);
  const shareTimeMs = Date.UTC(2026, 11, 8, 11, 0, 0);

  // Recipient learns Rider Shoulder-In and opts in to instant push + email.
  db.store.set(`Rider_Profile/${recipientProfileId}`, {
    id: recipientProfileId,
    ownerUid: recipientUid,
    email: recipientEmail,
  });
  db.store.set(`${PREFERENCES_COLLECTION}/${recipientUid}`, {
    ownerUid: recipientUid,
    riderEmail: recipientEmail,
    riderProfileId: recipientProfileId,
    newResources: {
      mode: 'instant',
      channels: {email: true, push: true},
      includeMyLearningSkills: true,
      selectedHorseIds: [],
      enabledAt: new Date(enabledAtMs),
    },
  });
  db.store.set(`Rider_Profile/${recipientProfileId}/SkillProgress/rider.mounted.shoulder_in`, {
    skillId: 'rider.mounted.shoulder_in',
    subject: 'rider',
    levels: {
      intermediate: {state: 'LEARNING'},
    },
  });
  db.store.set(`RiderProfiles/${recipientEmail}/tokens/tok-recipient-web`, {
    token: 'tok-recipient-web',
    platform: 'web',
  });

  // Sharer is ALSO subscribed and learning Shoulder-In, so author skip is proven.
  db.store.set(`Rider_Profile/${sharerProfileId}`, {
    id: sharerProfileId,
    ownerUid: sharerUid,
    email: sharerEmail,
  });
  db.store.set(`${PREFERENCES_COLLECTION}/${sharerUid}`, {
    ownerUid: sharerUid,
    riderEmail: sharerEmail,
    riderProfileId: sharerProfileId,
    newResources: {
      mode: 'instant',
      channels: {email: true, push: true},
      includeMyLearningSkills: true,
      selectedHorseIds: [],
      enabledAt: new Date(enabledAtMs),
    },
  });
  db.store.set(`Rider_Profile/${sharerProfileId}/SkillProgress/rider.mounted.shoulder_in`, {
    skillId: 'rider.mounted.shoulder_in',
    subject: 'rider',
    levels: {
      intermediate: {state: 'LEARNING'},
    },
  });
  db.store.set(`RiderProfiles/${sharerEmail}/tokens/tok-sharer-web`, {
    token: 'tok-sharer-web',
    platform: 'web',
  });

  const sentPushes = [];
  const sentEmails = [];
  const handler = onResourceWrittenHandler(db, {
    auth: createFakeAuth({
      [recipientUid]: {uid: recipientUid, email: recipientEmail, emailVerified: true},
      [sharerUid]: {uid: sharerUid, email: sharerEmail, emailVerified: true},
    }),
    messaging: {
      async sendEachForMulticast(msg) {
        sentPushes.push(msg);
        return {responses: msg.tokens.map(() => ({success: true}))};
      },
    },
    sendEmail: async (to, mail) => {
      sentEmails.push({to, mail});
      return {sent: true, provider: 'test'};
    },
    unsubscribeSecret: 'test-unsub-secret',
    nowFn: () => shareTimeMs,
  });

  const elizaResource = {
    id: 'res-eliza-shoulder-in',
    name: 'Shoulder-In Course',
    sourceName: 'Eliza Sydnor Dressage',
    url: 'https://elizasydnordressage.com/project/shoulder-in-course/',
    status: 'published',
    authorUid: sharerUid,
    authorName: 'Sharer',
    skillTreeIds: ['rider.mounted.shoulder_in'],
  };
  db.store.set('Resources/res-eliza-shoulder-in', elizaResource);

  const result = await handler(
      makeResourceEvent('res-eliza-shoulder-in', elizaResource, {updateTimeMs: shareTimeMs}),
  );

  assert.equal(result.instantDeliveries, 1);
  assert.equal(sentPushes.length, 1);
  assert.deepEqual(sentPushes[0].tokens, ['tok-recipient-web']);
  assert.equal(sentPushes[0].notification.title, 'New Resource for Shoulder-In');
  assert.equal(sentPushes[0].notification.body, 'Shoulder-In Course · Eliza Sydnor Dressage');
  assert.equal(sentPushes[0].data.resourceId, 'res-eliza-shoulder-in');
  assert.equal(sentPushes[0].data.route, '/Resources/Comments/res-eliza-shoulder-in');
  assert.equal(
      sentPushes[0].webpush.fcmOptions.link,
      'https://horseandriderscompanion.com/Resources/Comments/res-eliza-shoulder-in',
  );

  assert.equal(sentEmails.length, 1);
  assert.equal(sentEmails[0].to, recipientEmail);
  assert.equal(sentEmails[0].mail.subject, 'New Resource for Shoulder-In');
  assert.match(sentEmails[0].mail.text, /\/Resources\/Comments\/res-eliza-shoulder-in/);
  assert.ok(sentEmails[0].mail.unsubscribeUrl.includes('/notifications/unsubscribe?token='));
});

test('enforces unconfirmed tag exclusion, AKA/legacy canonical name, difficulty Learning rules, overlap dedup, and no repeat alerts', async () => {
  const db = createMockDb();
  seedCoreSkills(db);

  const uid = 'uid-rider-1';
  const email = 'rider1@example.com';
  const riderProfileId = profileIdForEmail(email);
  const enabledAtMs = Date.UTC(2026, 11, 8, 9, 0, 0);

  db.store.set(`Rider_Profile/${riderProfileId}`, {
    id: riderProfileId,
    ownerUid: uid,
    email,
  });
  db.store.set(`${PREFERENCES_COLLECTION}/${uid}`, {
    ownerUid: uid,
    riderEmail: email,
    riderProfileId,
    newResources: {
      mode: 'instant',
      channels: {email: false, push: true},
      includeMyLearningSkills: true,
      selectedHorseIds: ['horse-a'],
      enabledAt: new Date(enabledAtMs),
    },
  });
  // Proficient at Intermediate, Learning at Advanced -> still Learning!
  db.store.set(`Rider_Profile/${riderProfileId}/SkillProgress/rider.mounted.shoulder_in`, {
    skillId: 'rider.mounted.shoulder_in',
    subject: 'rider',
    levels: {
      intermediate: {state: 'PROFICIENT'},
      advanced: {state: 'LEARNING'},
    },
  });
  // Half-Pass is LEARNING in SkillProgress, BUT Instructor-Verified -> NOT Learning anymore.
  db.store.set(`Rider_Profile/${riderProfileId}/SkillProgress/rider.mounted.half_pass`, {
    skillId: 'rider.mounted.half_pass',
    subject: 'rider',
    levels: {
      advanced: {state: 'LEARNING'},
    },
  });
  db.store.set(`Rider_Profile/${riderProfileId}/SkillVerifications/rider.mounted.half_pass`, {
    skillId: 'rider.mounted.half_pass',
    subject: 'rider',
    levels: {
      advanced: {verifiedState: 'PROFICIENT', verifiedByName: 'Coach'},
    },
  });
  // Also learning Turn on the Forehand (legacy ID match).
  db.store.set(`Rider_Profile/${riderProfileId}/SkillProgress/rider.in_hand.turn_on_forehand`, {
    skillId: 'rider.in_hand.turn_on_forehand',
    subject: 'rider',
    levels: {introductory: {state: 'LEARNING'}},
  });
  // Selected horse-a is ALSO learning horse.mounted.shoulder_in.
  db.store.set('Horse_Profile/horse-a', {
    id: 'horse-a',
    name: 'Atlas',
    ownerUid: uid,
    currentOwnerId: email,
  });
  db.store.set('Horse_Profile/horse-a/SkillProgress/horse.mounted.shoulder_in', {
    skillId: 'horse.mounted.shoulder_in',
    subject: 'horse',
    levels: {intermediate: {state: 'LEARNING'}},
  });
  // Non-selected horse-b should NEVER trigger.
  db.store.set('Horse_Profile/horse-b', {
    id: 'horse-b',
    name: 'Blaze',
    ownerUid: uid,
    currentOwnerId: email,
  });
  db.store.set('Horse_Profile/horse-b/SkillProgress/horse.mounted.shoulder_in', {
    skillId: 'horse.mounted.shoulder_in',
    subject: 'horse',
    levels: {intermediate: {state: 'LEARNING'}},
  });
  db.store.set(`RiderProfiles/${email}/tokens/tok-1`, {token: 'tok-1', platform: 'android'});

  const sentPushes = [];
  const handler = onResourceWrittenHandler(db, {
    auth: createFakeAuth({[uid]: {uid, email, emailVerified: true}}),
    messaging: {
      async sendEachForMulticast(msg) {
        sentPushes.push(msg);
        return {responses: [{success: true}]};
      },
    },
    nowFn: () => Date.UTC(2026, 11, 8, 12, 0, 0),
  });

  // 1. Unconfirmed suggestion tag (empty skillTreeIds) -> 0 alerts
  await handler(makeResourceEvent('res-1', {
    id: 'res-1',
    name: 'Unconfirmed',
    authorUid: 'other',
    status: 'published',
    skillTreeIds: [],
  }));
  assert.equal(sentPushes.length, 0);

  // 2. Older resource shared BEFORE enabledAt -> 0 alerts
  await handler(makeResourceEvent('res-old', {
    id: 'res-old',
    name: 'Old Guide',
    authorUid: 'other',
    status: 'published',
    skillTreeIds: ['rider.mounted.shoulder_in'],
  }, {updateTimeMs: enabledAtMs - 60000}));
  assert.equal(sentPushes.length, 0);

  // 3. Confirmed save overlapping Rider Shoulder-In + Horse Shoulder-In -> ONE push
  await handler(makeResourceEvent('res-1', {
    id: 'res-1',
    name: 'Confirmed Shoulder-In',
    sourceName: 'Stable Notes',
    authorUid: 'other',
    status: 'published',
    skillTreeIds: ['rider.mounted.shoulder_in', 'horse.mounted.shoulder_in'],
  }, {updateTimeMs: enabledAtMs + 60000}));
  assert.equal(sentPushes.length, 1);

  // 4. Title edit / thumbnail refresh / retry / remove+re-add same tag -> NO repeat alert
  await handler(makeResourceEvent('res-1', {
    id: 'res-1',
    name: 'Confirmed Shoulder-In Edited Title',
    thumbnail: 'https://cdn.example/new-thumb.jpg',
    authorUid: 'other',
    status: 'published',
    skillTreeIds: ['rider.mounted.shoulder_in', 'horse.mounted.shoulder_in'],
  }));
  await handler(makeResourceEvent('res-1', {
    id: 'res-1',
    name: 'Confirmed Shoulder-In Edited Title',
    authorUid: 'other',
    status: 'published',
    skillTreeIds: ['horse.mounted.shoulder_in'],
  }));
  await handler(makeResourceEvent('res-1', {
    id: 'res-1',
    name: 'Confirmed Shoulder-In Edited Title',
    authorUid: 'other',
    status: 'published',
    skillTreeIds: ['rider.mounted.shoulder_in', 'horse.mounted.shoulder_in'],
  }));
  assert.equal(sentPushes.length, 1);

  // 5. Verified Half-Pass should NOT alert
  await handler(makeResourceEvent('res-halfpass', {
    id: 'res-halfpass',
    name: 'Half-Pass Video',
    authorUid: 'other',
    status: 'published',
    skillTreeIds: ['rider.mounted.half_pass'],
  }, {updateTimeMs: enabledAtMs + 60000}));
  assert.equal(sentPushes.length, 1);

  // 6. Legacy ID rider.in_hand.yield_hindquarters -> Canonical Turn on the Forehand
  await handler(makeResourceEvent('res-legacy-aka', {
    id: 'res-legacy-aka',
    name: 'Moving the Hips',
    sourceName: 'Ranch Clinics',
    authorUid: 'other',
    status: 'published',
    skillTreeIds: ['rider.in_hand.yield_hindquarters'],
  }, {updateTimeMs: enabledAtMs + 60000}));
  assert.equal(sentPushes.length, 2);
  assert.equal(sentPushes[1].notification.title, 'New Resource for Turn on the Forehand');
});

test('selected horse scope enforces trainer horse isolation and access revocation before weekly roundup', async () => {
  const db = createMockDb();
  seedCoreSkills(db);

  const trainerUid = 'uid-trainer';
  const trainerEmail = 'trainer@example.com';
  const enabledAtMs = Date.UTC(2026, 11, 8, 8, 0, 0);

  db.store.set(`${PREFERENCES_COLLECTION}/${trainerUid}`, {
    ownerUid: trainerUid,
    riderEmail: trainerEmail,
    riderProfileId: profileIdForEmail(trainerEmail),
    newResources: {
      mode: 'weekly',
      channels: {email: true, push: false},
      includeMyLearningSkills: false,
      selectedHorseIds: ['horse-one'],
      enabledAt: new Date(enabledAtMs),
    },
  });
  db.store.set('Horse_Profile/horse-one', {
    id: 'horse-one',
    name: 'Copper',
    ownerUid: 'owner-uid',
    instructorUids: [trainerUid],
  });
  db.store.set('Horse_Profile/horse-one/SkillProgress/horse.mounted.shoulder_in', {
    skillId: 'horse.mounted.shoulder_in',
    subject: 'horse',
    levels: {intermediate: {state: 'LEARNING'}},
  });
  db.store.set('Horse_Profile/horse-two', {
    id: 'horse-two',
    name: 'Dakota',
    ownerUid: 'owner-uid',
    instructorUids: [trainerUid],
  });
  db.store.set('Horse_Profile/horse-two/SkillProgress/horse.mounted.shoulder_in', {
    skillId: 'horse.mounted.shoulder_in',
    subject: 'horse',
    levels: {intermediate: {state: 'LEARNING'}},
  });

  // Rider skill on same horse resource subject must NOT trigger because horse.subject === 'horse'.
  const onWrite = onResourceWrittenHandler(db, {
    auth: createFakeAuth({[trainerUid]: {uid: trainerUid, email: trainerEmail, emailVerified: true}}),
    nowFn: () => enabledAtMs + 1000,
  });

  const horseRes = {
    id: 'res-horse-shoulder',
    name: 'Suppling Shoulder-In Under Saddle',
    sourceName: 'Western & Dressage Horsemanship',
    authorUid: 'other-author',
    status: 'published',
    skillTreeIds: ['horse.mounted.shoulder_in'],
  };
  db.store.set('Resources/res-horse-shoulder', horseRes);
  const queued = await onWrite(makeResourceEvent('res-horse-shoulder', horseRes, {updateTimeMs: enabledAtMs + 1000}));
  assert.equal(queued.weeklyQueued, 1);

  // Revoke trainer access on horse-one BEFORE weekly send -> weekly email MUST be skipped!
  db.store.set('Horse_Profile/horse-one', {
    id: 'horse-one',
    name: 'Copper',
    ownerUid: 'owner-uid',
    instructorUids: [],
  });

  const sentEmails = [];
  const roundupResult = await runWeeklyResourceRoundup(db, {
    auth: createFakeAuth({[trainerUid]: {uid: trainerUid, email: trainerEmail, emailVerified: true}}),
    sendEmail: async (to, mail) => {
      sentEmails.push({to, mail});
      return {sent: true};
    },
    unsubscribeSecret: 'weekly-secret',
    nowFn: () => enabledAtMs + 7 * 24 * 3600 * 1000,
  });

  assert.equal(roundupResult.emailsSent, 0);
  assert.equal(sentEmails.length, 0);
});

test('weekly roundup groups by skill, rechecks pending/deleted resources and signed unsubscribe opt-out independently of connection tokens', async () => {
  const db = createMockDb();
  seedCoreSkills(db);

  const uid = 'uid-weekly';
  const email = 'weekly@example.com';
  const rProfileId = profileIdForEmail(email);
  const enabledAtMs = Date.UTC(2026, 11, 8, 8, 0, 0);

  db.store.set(`Rider_Profile/${rProfileId}`, {
    id: rProfileId,
    email,
  });
  db.store.set(`${PREFERENCES_COLLECTION}/${uid}`, {
    ownerUid: uid,
    riderEmail: email,
    riderProfileId: rProfileId,
    newResources: {
      mode: 'weekly',
      channels: {email: true, push: false},
      includeMyLearningSkills: true,
      selectedHorseIds: [],
      enabledAt: new Date(enabledAtMs),
    },
  });
  db.store.set(`RiderProfiles/${email}/tokens/keep-this-token`, {
    token: 'keep-this-token',
    platform: 'android',
  });
  db.store.set(`Rider_Profile/${rProfileId}/SkillProgress/rider.mounted.shoulder_in`, {
    skillId: 'rider.mounted.shoulder_in',
    subject: 'rider',
    levels: {intermediate: {state: 'LEARNING'}},
  });

  db.store.set('Resources/res-live', {
    id: 'res-live',
    name: 'Eliza Shoulder-In',
    sourceName: 'Eliza Sydnor Dressage',
    authorUid: 'sharer',
    status: 'published',
    skillTreeIds: ['rider.mounted.shoulder_in'],
  });
  db.store.set('Resources/res-pending', {
    id: 'res-pending',
    name: 'Pending Resource',
    authorUid: 'sharer',
    status: 'pending',
    skillTreeIds: ['rider.mounted.shoulder_in'],
  });
  db.store.set(`${WEEKLY_QUEUE_COLLECTION}/${uid}__res-live`, {
    uid,
    riderEmail: email,
    resourceId: 'res-live',
    triggeredAtMs: enabledAtMs + 5000,
    status: 'pending',
  });
  db.store.set(`${WEEKLY_QUEUE_COLLECTION}/${uid}__res-pending`, {
    uid,
    riderEmail: email,
    resourceId: 'res-pending',
    triggeredAtMs: enabledAtMs + 6000,
    status: 'pending',
  });

  const sentEmails = [];
  const roundup = await runWeeklyResourceRoundup(db, {
    auth: createFakeAuth({[uid]: {uid, email, emailVerified: true}}),
    sendEmail: async (to, mail) => {
      sentEmails.push({to, mail});
      return {sent: true};
    },
    unsubscribeSecret: 'secret-1',
    nowFn: () => enabledAtMs + 100000,
  });

  assert.equal(roundup.emailsSent, 1);
  assert.equal(sentEmails.length, 1);
  assert.match(sentEmails[0].mail.text, /Eliza Shoulder-In/);
  assert.doesNotMatch(sentEmails[0].mail.text, /Pending Resource/);
  assert.equal(db.store.has(`${DELIVERIES_COLLECTION}/${uid}__res-live`), true);

  // Clicking signed unsubscribe link turns off New Resource updates ONLY
  const token = createUnsubscribeToken({uid, nowFn: () => enabledAtMs + 100000}, {secret: 'secret-1'});
  assert.equal(verifyUnsubscribeToken(token, {secret: 'secret-1', nowFn: () => enabledAtMs + 100000}).valid, true);

  let statusCode = 200;
  let bodyOut = null;
  await unsubscribeResourceNotificationsHandler(db, {
    unsubscribeSecret: 'secret-1',
    nowFn: () => enabledAtMs + 120000,
  })(
      {method: 'POST', query: {token}, body: {}},
      {
        status(code) {
          statusCode = code;
          return this;
        },
        json(obj) {
          bodyOut = obj;
        },
        send(txt) {
          bodyOut = txt;
        },
      },
  );
  assert.equal(statusCode, 200);
  assert.equal(bodyOut.unsubscribed, true);
  assert.equal(db.store.get(`${PREFERENCES_COLLECTION}/${uid}`).newResources.mode, 'off');
  // Connection notification device token stays untouched!
  assert.equal(db.store.has(`RiderProfiles/${email}/tokens/keep-this-token`), true);
});

test('email delivery adapter supports Resend/SendGrid headers and gracefully skips when unconfigured', async () => {
  const unconfigured = createEmailSender({apiKey: ''});
  const skipped = await unconfigured('a@example.com', {subject: 'Hi', text: 'Test'});
  assert.equal(skipped.skipped, true);
  assert.equal(skipped.reason, 'unconfigured');

  const requests = [];
  const resendSender = createEmailSender({
    provider: 'resend',
    apiKey: 're_test_123',
    fetchFn: async (url, init) => {
      requests.push({url, init: JSON.parse(init.body)});
      return {ok: true, async json() { return {id: 'email_1'}; }};
    },
  });
  const sent = await resendSender('rider@example.com', {
    subject: 'New Resource for Shoulder-In',
    text: 'Body',
    html: '<p>Body</p>',
    unsubscribeUrl: 'https://horseandriderscompanion.com/notifications/unsubscribe?token=abc',
  });
  assert.equal(sent.sent, true);
  assert.equal(requests[0].url, 'https://api.resend.com/emails');
  assert.equal(requests[0].init.headers['List-Unsubscribe-Post'], 'List-Unsubscribe=One-Click');
});

test('prunes stale FCM tokens after unregistered push responses without skipping valid ones', async () => {
  const db = createMockDb();
  seedCoreSkills(db);
  const uid = 'uid-stale';
  const email = 'stale@example.com';
  const rProfileId = profileIdForEmail(email);
  const nowMs = Date.UTC(2026, 11, 8, 12, 0, 0);

  db.store.set(`Rider_Profile/${rProfileId}`, {
    id: rProfileId,
    ownerUid: uid,
    email,
  });
  db.store.set(`${PREFERENCES_COLLECTION}/${uid}`, {
    ownerUid: uid,
    riderEmail: email,
    riderProfileId: rProfileId,
    newResources: {
      mode: 'instant',
      channels: {email: false, push: true},
      includeMyLearningSkills: true,
      selectedHorseIds: [],
      enabledAt: new Date(nowMs - 60000),
    },
  });
  db.store.set(`Rider_Profile/${rProfileId}/SkillProgress/rider.mounted.shoulder_in`, {
    skillId: 'rider.mounted.shoulder_in',
    subject: 'rider',
    levels: {intermediate: {state: 'LEARNING'}},
  });
  db.store.set(`RiderProfiles/${email}/tokens/tok-dead`, {token: 'tok-dead', platform: 'web'});
  db.store.set(`RiderProfiles/${email}/tokens/tok-live`, {token: 'tok-live', platform: 'web'});

  const handler = onResourceWrittenHandler(db, {
    auth: createFakeAuth({[uid]: {uid, email, emailVerified: true}}),
    messaging: {
      async sendEachForMulticast(msg) {
        return {
          responses: msg.tokens.map((t) =>
            t === 'tok-dead' ?
              {success: false, error: {code: 'messaging/registration-token-not-registered'}} :
              {success: true},
          ),
        };
      },
    },
    nowFn: () => nowMs,
  });

  await handler(makeResourceEvent('res-stale-test', {
    id: 'res-stale-test',
    name: 'Shoulder-In Course',
    authorUid: 'other',
    status: 'published',
    skillTreeIds: ['rider.mounted.shoulder_in'],
  }, {updateTimeMs: nowMs}));

  assert.equal(db.store.has(`RiderProfiles/${email}/tokens/tok-dead`), false);
  assert.equal(db.store.has(`RiderProfiles/${email}/tokens/tok-live`), true);
});

test('formats App Dark instant and weekly emails with safe thumbnails and anti-autolink source labels', () => {
  const instant = formatInstantEmail({
    resourceId: 'res-shoulder-in',
    resourceData: {
      name: 'Shoulder-In Course',
      sourceName: 'elizasydnordressage.com',
      description: 'Clear aids and timing for shoulder-in.',
      thumbnail: 'https://elizasydnordressage.com/thumb.jpg',
    },
    matchedSkills: [{id: 'rider.mounted.shoulder_in', name: 'Shoulder-In'}],
    matchedHorses: [],
    unsubscribeUrl: 'https://horseandriderscompanion.com/notifications/unsubscribe?token=abc',
  });

  assert.match(instant.html, /#14272D/);
  assert.match(instant.html, /#F29A81/);
  assert.match(instant.html, /https:\/\/horseandriderscompanion\.com\/assets\/assets\/horse_logo\.png/);
  assert.match(instant.html, /https:\/\/horseandriderscompanion\.com\/assets\/assets\/horse_text\.png/);
  assert.match(instant.html, /href="https:\/\/horseandriderscompanion\.com\/"/);
  assert.match(instant.html, /https:\/\/elizasydnordressage\.com\/thumb\.jpg/);
  assert.match(instant.html, /elizasydnordressage&#8203;\.com/);
  assert.match(instant.html, /\/Profile\/Settings/);
  assert.match(instant.html, /Unsubscribe from New Resource updates/);

  const unsafeThumb = formatInstantEmail({
    resourceId: 'res-unsafe',
    resourceData: {
      name: 'Bad <img src=x>',
      url: 'https://example.com/guide',
      thumbnail: 'javascript:alert(1)',
    },
    matchedSkills: [{id: 'rider.mounted.shoulder_in', name: 'Shoulder-In'}],
    matchedHorses: [{id: 'horse-1', name: 'Atlas'}],
    unsubscribeUrl: 'https://horseandriderscompanion.com/notifications/unsubscribe?token=abc',
  });
  assert.doesNotMatch(unsafeThumb.html, /javascript:alert/);
  assert.match(unsafeThumb.html, /Bad &lt;img src=x&gt;/);
  assert.match(unsafeThumb.html, /For Atlas/);

  const weekly = formatWeeklyRoundupEmail({
    items: [
      {
        resourceId: 'res-1',
        resourceData: {
          name: 'Shoulder-In Course',
          sourceName: 'elizasydnordressage.com',
          thumbnail: 'https://elizasydnordressage.com/thumb.jpg',
        },
        matchedSkills: [{id: 'rider.mounted.shoulder_in', name: 'Shoulder-In'}],
        matchedHorses: [],
      },
      {
        resourceId: 'res-2',
        resourceData: {
          name: 'Turn on the Forehand Basics',
          url: 'https://example.com/forehand',
        },
        matchedSkills: [{id: 'rider.in_hand.turn_on_forehand', name: 'Turn on the Forehand'}],
        matchedHorses: [{id: 'horse-bella', name: 'Bella'}],
      },
    ],
    unsubscribeUrl: 'https://horseandriderscompanion.com/notifications/unsubscribe?token=abc',
  });

  assert.match(weekly.html, /WEEKLY ROUNDUP/);
  assert.match(weekly.html, /https:\/\/horseandriderscompanion\.com\/assets\/assets\/horse_logo\.png/);
  assert.match(weekly.html, /https:\/\/horseandriderscompanion\.com\/assets\/assets\/horse_text\.png/);
  assert.match(weekly.html, /href="https:\/\/horseandriderscompanion\.com\/"/);
  assert.match(weekly.html, /Shoulder-In/);
  assert.match(weekly.html, /Turn on the Forehand/);
  assert.match(weekly.html, /for Bella/);
});

test('enforces rider profile ownership before matching Learning progress (ownerUid and verified-email fallback)', async () => {
  const db = createMockDb();
  seedCoreSkills(db);

  const nowMs = Date.UTC(2026, 11, 9, 12, 0, 0);
  const attackerUid = 'uid-attacker';
  const attackerEmail = 'attacker@example.com';
  const victimUid = 'uid-victim';
  const victimEmail = 'victim@example.com';
  const victimProfileId = profileIdForEmail(victimEmail);
  const legacyUid = 'uid-legacy';
  const legacyEmail = 'legacy@example.com';
  const legacyProfileId = profileIdForEmail(legacyEmail);

  // Victim owns victimProfileId and is learning Shoulder-In.
  db.store.set(`Rider_Profile/${victimProfileId}`, {
    id: victimProfileId,
    ownerUid: victimUid,
    email: victimEmail,
  });
  db.store.set(`Rider_Profile/${victimProfileId}/SkillProgress/rider.mounted.shoulder_in`, {
    skillId: 'rider.mounted.shoulder_in',
    subject: 'rider',
    levels: {intermediate: {state: 'LEARNING'}},
  });

  // Attacker attempts to point their preferences at victim's riderProfileId.
  db.store.set(`${PREFERENCES_COLLECTION}/${attackerUid}`, {
    ownerUid: attackerUid,
    riderEmail: attackerEmail,
    riderProfileId: victimProfileId,
    newResources: {
      mode: 'instant',
      channels: {email: true, push: false},
      includeMyLearningSkills: true,
      selectedHorseIds: [],
      enabledAt: new Date(nowMs - 60000),
    },
  });

  // Legacy rider has no ownerUid on Rider_Profile and empty riderProfileId in prefs ->
  // should resolve via verified email fallback.
  db.store.set(`Rider_Profile/${legacyProfileId}`, {
    id: legacyProfileId,
    email: legacyEmail,
  });
  db.store.set(`Rider_Profile/${legacyProfileId}/SkillProgress/rider.mounted.shoulder_in`, {
    skillId: 'rider.mounted.shoulder_in',
    subject: 'rider',
    levels: {intermediate: {state: 'LEARNING'}},
  });
  db.store.set(`${PREFERENCES_COLLECTION}/${legacyUid}`, {
    ownerUid: legacyUid,
    riderEmail: legacyEmail,
    riderProfileId: '',
    newResources: {
      mode: 'instant',
      channels: {email: true, push: false},
      includeMyLearningSkills: true,
      selectedHorseIds: [],
      enabledAt: new Date(nowMs - 60000),
    },
  });

  const sentEmails = [];
  const handler = onResourceWrittenHandler(db, {
    auth: createFakeAuth({
      [attackerUid]: {uid: attackerUid, email: attackerEmail, emailVerified: true},
      [victimUid]: {uid: victimUid, email: victimEmail, emailVerified: true},
      [legacyUid]: {uid: legacyUid, email: legacyEmail, emailVerified: true},
    }),
    sendEmail: async (to, mail) => {
      sentEmails.push({to, mail});
      return {sent: true};
    },
    unsubscribeSecret: 'ownership-secret',
    nowFn: () => nowMs,
  });

  await handler(makeResourceEvent('res-ownership-check', {
    id: 'res-ownership-check',
    name: 'Shoulder-In Course',
    authorUid: 'uid-sharer',
    status: 'published',
    skillTreeIds: ['rider.mounted.shoulder_in'],
  }, {updateTimeMs: nowMs}));

  // Attacker must get ZERO emails; only legacy rider (verified-email owner) gets one.
  assert.deepEqual(sentEmails.map((e) => e.to), [legacyEmail]);
});

test('recovers from transient delivery failures without dropping later recipients or duplicating succeeded channels', async () => {
  const db = createMockDb();
  seedCoreSkills(db);

  const nowMs = Date.UTC(2026, 11, 9, 13, 0, 0);
  const uid1 = 'uid-r1';
  const email1 = 'r1@example.com';
  const prof1 = profileIdForEmail(email1);
  const uid2 = 'uid-r2';
  const email2 = 'r2@example.com';
  const prof2 = profileIdForEmail(email2);

  for (const [uid, email, prof, channels] of [
    [uid1, email1, prof1, {email: true, push: true}],
    [uid2, email2, prof2, {email: true, push: false}],
  ]) {
    db.store.set(`Rider_Profile/${prof}`, {id: prof, ownerUid: uid, email});
    db.store.set(`Rider_Profile/${prof}/SkillProgress/rider.mounted.shoulder_in`, {
      skillId: 'rider.mounted.shoulder_in',
      subject: 'rider',
      levels: {intermediate: {state: 'LEARNING'}},
    });
    db.store.set(`${PREFERENCES_COLLECTION}/${uid}`, {
      ownerUid: uid,
      riderEmail: email,
      riderProfileId: prof,
      newResources: {
        mode: 'instant',
        channels,
        includeMyLearningSkills: true,
        selectedHorseIds: [],
        enabledAt: new Date(nowMs - 60000),
      },
    });
  }
  db.store.set(`RiderProfiles/${email1}/tokens/tok-r1`, {token: 'tok-r1', platform: 'web'});

  let failR1Email = true;
  const sentPushes = [];
  const sentEmails = [];
  const handler = onResourceWrittenHandler(db, {
    auth: createFakeAuth({
      [uid1]: {uid: uid1, email: email1, emailVerified: true},
      [uid2]: {uid: uid2, email: email2, emailVerified: true},
    }),
    messaging: {
      async sendEachForMulticast(msg) {
        sentPushes.push(msg);
        return {responses: msg.tokens.map(() => ({success: true}))};
      },
    },
    sendEmail: async (to, mail) => {
      if (to === email1 && failR1Email) {
        throw new Error('temporary_resend_503');
      }
      sentEmails.push({to, mail});
      return {sent: true};
    },
    unsubscribeSecret: 'retry-secret',
    nowFn: () => nowMs,
  });

  const resourceData = {
    id: 'res-retry',
    name: 'Shoulder-In Course',
    authorUid: 'uid-sharer',
    status: 'published',
    skillTreeIds: ['rider.mounted.shoulder_in'],
  };

  // Attempt 1: R1 push succeeds, R1 email fails, R2 email MUST STILL SUCCEED!
  const first = await handler(makeResourceEvent('res-retry', resourceData, {updateTimeMs: nowMs}));
  assert.equal(first.status, 'partial_failure');
  assert.equal(first.failedDeliveries, 1);
  assert.equal(first.instantDeliveries, 1);
  assert.equal(sentPushes.length, 1);
  assert.deepEqual(sentEmails.map((e) => e.to), [email2]);

  const stateAfterFirst = db.store.get(`${RESOURCE_STATE_COLLECTION}/res-retry`);
  assert.deepEqual(stateAfterFirst.knownSkillIds, []);
  assert.deepEqual(stateAfterFirst.pendingSkillIds, ['rider.mounted.shoulder_in']);

  const r1Delivery = db.store.get(`${DELIVERIES_COLLECTION}/${uid1}__res-retry`);
  assert.equal(r1Delivery.status, 'partial_failure');
  assert.deepEqual(r1Delivery.sentChannels, ['push']);
  assert.deepEqual(r1Delivery.failedChannels, ['email']);

  // Attempt 2 (provider recovers): ONLY R1 email retries; R1 push and R2 email do NOT duplicate.
  failR1Email = false;
  const second = await handler(makeResourceEvent('res-retry', resourceData, {updateTimeMs: nowMs}));
  assert.equal(second.status, 'processed');
  assert.equal(second.failedDeliveries, 0);
  assert.equal(second.instantDeliveries, 1);
  assert.equal(sentPushes.length, 1);
  assert.deepEqual(sentEmails.map((e) => e.to), [email2, email1]);

  const r1Final = db.store.get(`${DELIVERIES_COLLECTION}/${uid1}__res-retry`);
  assert.equal(r1Final.status, 'sent');
  assert.deepEqual(r1Final.sentChannels.sort(), ['email', 'push']);
  assert.deepEqual(r1Final.failedChannels, []);

  const stateAfterSecond = db.store.get(`${RESOURCE_STATE_COLLECTION}/res-retry`);
  assert.deepEqual(stateAfterSecond.knownSkillIds, ['rider.mounted.shoulder_in']);
  assert.deepEqual(stateAfterSecond.pendingSkillIds, []);

  // Attempt 3: fully completed -> ignored with zero sends.
  const third = await handler(makeResourceEvent('res-retry', resourceData, {updateTimeMs: nowMs}));
  assert.equal(third.status, 'ignored');
  assert.equal(third.reason, 'no_new_skills');
  assert.equal(sentPushes.length, 1);
  assert.equal(sentEmails.length, 2);
});

test('prevents historical alerts on edits to unbaselined older Resources and during suppressed legacy repairs', async () => {
  const db = createMockDb();
  seedCoreSkills(db);

  const nowMs = Date.UTC(2026, 11, 9, 14, 0, 0);
  const uid = 'uid-rider';
  const email = 'rider@example.com';
  const prof = profileIdForEmail(email);

  db.store.set(`Rider_Profile/${prof}`, {id: prof, ownerUid: uid, email});
  db.store.set(`Rider_Profile/${prof}/SkillProgress/rider.mounted.shoulder_in`, {
    skillId: 'rider.mounted.shoulder_in',
    subject: 'rider',
    levels: {intermediate: {state: 'LEARNING'}},
  });
  db.store.set(`${PREFERENCES_COLLECTION}/${uid}`, {
    ownerUid: uid,
    riderEmail: email,
    riderProfileId: prof,
    newResources: {
      mode: 'instant',
      channels: {email: true, push: false},
      includeMyLearningSkills: true,
      selectedHorseIds: [],
      enabledAt: new Date(nowMs - 60000),
    },
  });

  const sentEmails = [];
  const handler = onResourceWrittenHandler(db, {
    auth: createFakeAuth({[uid]: {uid, email, emailVerified: true}}),
    sendEmail: async (to, mail) => {
      sentEmails.push({to, mail});
      return {sent: true};
    },
    unsubscribeSecret: 'repair-secret',
    nowFn: () => nowMs,
  });

  // 1. Title-only edit on an older visible Resource with NO ResourceNotificationState doc -> 0 alerts!
  const beforeOld = {
    id: 'res-legacy-visible',
    name: 'Old Title',
    authorUid: 'uid-author',
    status: 'published',
    skillTreeIds: ['rider.mounted.shoulder_in'],
  };
  const afterOldTitleEdit = {...beforeOld, name: 'Cleaned Up Title'};
  const editResult = await handler(
      makeResourceEvent('res-legacy-visible', afterOldTitleEdit, {
        beforeData: beforeOld,
        updateTimeMs: nowMs,
      }),
  );
  assert.equal(editResult.status, 'ignored');
  assert.equal(editResult.reason, 'no_new_skills');
  assert.equal(sentEmails.length, 0);
  assert.deepEqual(
      db.store.get(`${RESOURCE_STATE_COLLECTION}/res-legacy-visible`).knownSkillIds,
      ['rider.mounted.shoulder_in'],
  );

  // 2. Legacy orphan-ID backfill with baseline/suppression -> 0 alerts!
  await seedResourceNotificationBaseline(db, 'res-orphan-repair', ['rider.mounted.shoulder_in'], {
    reason: 'legacy_orphan_backfill',
    suppressDurationMs: 60000,
    nowFn: () => nowMs,
  });
  const repairResult = await handler(
      makeResourceEvent(
          'res-orphan-repair',
          {
            id: 'res-orphan-repair',
            name: 'Janet Foy: How to Ride a Shoulder-In',
            authorUid: 'uid-author',
            status: 'published',
            skillTreeIds: ['rider.mounted.shoulder_in'],
          },
          {
            beforeData: {
              id: 'res-orphan-repair',
              name: 'Janet Foy: How to Ride a Shoulder-In',
              authorUid: 'uid-author',
              status: 'published',
              skillTreeIds: ['28uayF3a10bh8rKGCRFT0NZWoFr18d'],
            },
            updateTimeMs: nowMs,
          },
      ),
  );
  assert.equal(repairResult.status, 'ignored');
  assert.equal(repairResult.reason, 'suppressed_for_repair');
  assert.equal(sentEmails.length, 0);

  // 3. Brand-new Resource still notifies normally!
  const freshResult = await handler(
      makeResourceEvent(
          'res-brand-new',
          {
            id: 'res-brand-new',
            name: 'Brand New Shoulder-In Lesson',
            authorUid: 'uid-author',
            status: 'published',
            skillTreeIds: ['rider.mounted.shoulder_in'],
          },
          {beforeData: null, updateTimeMs: nowMs},
      ),
  );
  assert.equal(freshResult.instantDeliveries, 1);
  assert.equal(sentEmails.length, 1);
});

test('weekly queue and roundup respect saved email channel preference and isolate recipient failures', async () => {
  const db = createMockDb();
  seedCoreSkills(db);

  const nowMs = Date.UTC(2026, 11, 9, 15, 0, 0);
  const uidNoEmail = 'uid-weekly-email-false';
  const emailNoEmail = 'noemail@example.com';
  const profNoEmail = profileIdForEmail(emailNoEmail);

  const uidFail = 'uid-weekly-fail';
  const emailFail = 'fail@example.com';
  const profFail = profileIdForEmail(emailFail);

  const uidOk = 'uid-weekly-ok';
  const emailOk = 'ok@example.com';
  const profOk = profileIdForEmail(emailOk);

  for (const [uid, email, prof, emailEnabled] of [
    [uidNoEmail, emailNoEmail, profNoEmail, false],
    [uidFail, emailFail, profFail, true],
    [uidOk, emailOk, profOk, true],
  ]) {
    db.store.set(`Rider_Profile/${prof}`, {id: prof, ownerUid: uid, email});
    db.store.set(`Rider_Profile/${prof}/SkillProgress/rider.mounted.shoulder_in`, {
      skillId: 'rider.mounted.shoulder_in',
      subject: 'rider',
      levels: {intermediate: {state: 'LEARNING'}},
    });
    db.store.set(`${PREFERENCES_COLLECTION}/${uid}`, {
      ownerUid: uid,
      riderEmail: email,
      riderProfileId: prof,
      newResources: {
        mode: 'weekly',
        channels: {email: emailEnabled, push: !emailEnabled},
        includeMyLearningSkills: true,
        selectedHorseIds: [],
        enabledAt: new Date(nowMs - 60000),
      },
    });
  }

  const res = {
    id: 'res-weekly-check',
    name: 'Weekly Shoulder-In Guide',
    authorUid: 'uid-other',
    status: 'published',
    skillTreeIds: ['rider.mounted.shoulder_in'],
  };
  db.store.set('Resources/res-weekly-check', res);

  // Trigger should NOT queue uidNoEmail (emailEnabled: false).
  const onWrite = onResourceWrittenHandler(db, {
    auth: createFakeAuth({
      [uidNoEmail]: {uid: uidNoEmail, email: emailNoEmail, emailVerified: true},
      [uidFail]: {uid: uidFail, email: emailFail, emailVerified: true},
      [uidOk]: {uid: uidOk, email: emailOk, emailVerified: true},
    }),
    nowFn: () => nowMs,
  });
  const writeSummary = await onWrite(makeResourceEvent('res-weekly-check', res, {updateTimeMs: nowMs}));
  assert.equal(writeSummary.weeklyQueued, 2);
  assert.equal(db.store.has(`${WEEKLY_QUEUE_COLLECTION}/${uidNoEmail}__res-weekly-check`), false);

  // Even if a pre-existing pending queue entry existed for uidNoEmail, weekly roundup MUST skip it!
  db.store.set(`${WEEKLY_QUEUE_COLLECTION}/${uidNoEmail}__res-weekly-check`, {
    uid: uidNoEmail,
    riderEmail: emailNoEmail,
    resourceId: 'res-weekly-check',
    triggeredAtMs: nowMs,
    status: 'pending',
  });

  const sentEmails = [];
  const roundup = await runWeeklyResourceRoundup(db, {
    auth: createFakeAuth({
      [uidNoEmail]: {uid: uidNoEmail, email: emailNoEmail, emailVerified: true},
      [uidFail]: {uid: uidFail, email: emailFail, emailVerified: true},
      [uidOk]: {uid: uidOk, email: emailOk, emailVerified: true},
    }),
    sendEmail: async (to, mail) => {
      if (to === emailFail) throw new Error('provider_timeout');
      sentEmails.push({to, mail});
      return {sent: true};
    },
    unsubscribeSecret: 'weekly-secret',
    nowFn: () => nowMs + 1000,
  });

  assert.equal(roundup.emailsSent, 1);
  assert.equal(roundup.failedRecipients, 1);
  assert.deepEqual(sentEmails.map((e) => e.to), [emailOk]);
  assert.equal(
      db.store.get(`${WEEKLY_QUEUE_COLLECTION}/${uidNoEmail}__res-weekly-check`).status,
      'skipped_opt_out',
  );
  // Failed recipient remains pending so next run retries cleanly.
  assert.equal(
      db.store.get(`${WEEKLY_QUEUE_COLLECTION}/${uidFail}__res-weekly-check`).status,
      'pending',
  );
});

test('retries only failed push devices on multi-device partial failure and throws for Cloud Functions retry when enabled', async () => {
  const db = createMockDb();
  seedCoreSkills(db);

  const nowMs = Date.UTC(2026, 11, 9, 16, 0, 0);
  const uid = 'uid-multidevice';
  const email = 'multi@example.com';
  const prof = profileIdForEmail(email);

  db.store.set(`Rider_Profile/${prof}`, {id: prof, ownerUid: uid, email});
  db.store.set(`Rider_Profile/${prof}/SkillProgress/rider.mounted.shoulder_in`, {
    skillId: 'rider.mounted.shoulder_in',
    subject: 'rider',
    levels: {intermediate: {state: 'LEARNING'}},
  });
  db.store.set(`${PREFERENCES_COLLECTION}/${uid}`, {
    ownerUid: uid,
    riderEmail: email,
    riderProfileId: prof,
    newResources: {
      mode: 'instant',
      channels: {email: false, push: true},
      includeMyLearningSkills: true,
      selectedHorseIds: [],
      enabledAt: new Date(nowMs - 60000),
    },
  });
  db.store.set(`RiderProfiles/${email}/tokens/tok-phone`, {token: 'tok-phone', platform: 'android'});
  db.store.set(`RiderProfiles/${email}/tokens/tok-web`, {token: 'tok-web', platform: 'web'});

  let failWebDevice = true;
  const multicastCalls = [];
  const handler = onResourceWrittenHandler(db, {
    auth: createFakeAuth({[uid]: {uid, email, emailVerified: true}}),
    messaging: {
      async sendEachForMulticast(msg) {
        multicastCalls.push(msg.tokens);
        return {
          responses: msg.tokens.map((tok) =>
            tok === 'tok-web' && failWebDevice ?
              {success: false, error: {code: 'messaging/internal-error'}} :
              {success: true},
          ),
        };
      },
    },
    throwOnRetryableFailure: true,
    nowFn: () => nowMs,
  });

  const resourceData = {
    id: 'res-multidevice',
    name: 'Shoulder-In Course',
    authorUid: 'uid-other',
    status: 'published',
    skillTreeIds: ['rider.mounted.shoulder_in'],
  };

  // Attempt 1: tok-phone succeeds, tok-web temporarily fails -> throws so Cloud Functions retry fires!
  await assert.rejects(
      () => handler(makeResourceEvent('res-multidevice', resourceData, {updateTimeMs: nowMs})),
      (err) => err.code === 'NOTIFICATION_DELIVERY_RETRYABLE',
  );
  assert.deepEqual(multicastCalls, [['tok-phone', 'tok-web']]);
  const midDelivery = db.store.get(`${DELIVERIES_COLLECTION}/${uid}__res-multidevice`);
  assert.equal(midDelivery.status, 'partial_failure');
  assert.deepEqual(midDelivery.sentPushTokens, ['tok-phone']);
  assert.deepEqual(midDelivery.failedPushTokens, ['tok-web']);

  // Attempt 2 (retry succeeds): MUST target ONLY tok-web (never re-sending to tok-phone)!
  failWebDevice = false;
  const second = await handler(makeResourceEvent('res-multidevice', resourceData, {updateTimeMs: nowMs}));
  assert.equal(second.status, 'processed');
  assert.equal(second.failedDeliveries, 0);
  assert.deepEqual(multicastCalls, [['tok-phone', 'tok-web'], ['tok-web']]);
  const finalDelivery = db.store.get(`${DELIVERIES_COLLECTION}/${uid}__res-multidevice`);
  assert.equal(finalDelivery.status, 'sent');
  assert.deepEqual(finalDelivery.sentPushTokens.sort(), ['tok-phone', 'tok-web']);
  assert.deepEqual(finalDelivery.failedPushTokens, []);

  // Verify production trigger exports `retry: true` in functions/index.js.
  const fs = require('node:fs');
  const path = require('node:path');
  const indexSource = fs.readFileSync(path.join(__dirname, '..', 'index.js'), 'utf8');
  assert.match(indexSource, /exports\.onResourceWritten\s*=\s*onDocumentWritten\([\s\S]*retry:\s*true/);
  assert.match(indexSource, /throwOnRetryableFailure:\s*true/);
});

test('weekly roundup prevents duplicate sends under concurrent runs and passes Resend Idempotency-Key', async () => {
  const db = createMockDb();
  seedCoreSkills(db);

  const nowMs = Date.UTC(2026, 11, 9, 17, 0, 0);
  const uid = 'uid-overlap';
  const email = 'overlap@example.com';
  const prof = profileIdForEmail(email);

  db.store.set(`Rider_Profile/${prof}`, {id: prof, ownerUid: uid, email});
  db.store.set(`Rider_Profile/${prof}/SkillProgress/rider.mounted.shoulder_in`, {
    skillId: 'rider.mounted.shoulder_in',
    subject: 'rider',
    levels: {intermediate: {state: 'LEARNING'}},
  });
  db.store.set(`${PREFERENCES_COLLECTION}/${uid}`, {
    ownerUid: uid,
    riderEmail: email,
    riderProfileId: prof,
    newResources: {
      mode: 'weekly',
      channels: {email: true, push: false},
      includeMyLearningSkills: true,
      selectedHorseIds: [],
      enabledAt: new Date(nowMs - 60000),
    },
  });
  db.store.set('Resources/res-overlap', {
    id: 'res-overlap',
    name: 'Shoulder-In Course',
    authorUid: 'uid-other',
    status: 'published',
    skillTreeIds: ['rider.mounted.shoulder_in'],
  });
  db.store.set(`${WEEKLY_QUEUE_COLLECTION}/${uid}__res-overlap`, {
    uid,
    riderEmail: email,
    resourceId: 'res-overlap',
    triggeredAtMs: nowMs,
    status: 'pending',
  });

  const resendRequests = [];
  const slowResendSender = createEmailSender({
    provider: 'resend',
    apiKey: 're_test_overlap',
    fetchFn: async (url, init) => {
      await new Promise((r) => setTimeout(r, 25));
      resendRequests.push({url, headers: init.headers, body: JSON.parse(init.body)});
      return {ok: true, async json() { return {id: 'email_overlap_1'}; }};
    },
  });

  const opts = {
    auth: createFakeAuth({[uid]: {uid, email, emailVerified: true}}),
    sendEmail: slowResendSender,
    unsubscribeSecret: 'overlap-secret',
    nowFn: () => nowMs + 1000,
  };

  const [r1, r2] = await Promise.all([
    runWeeklyResourceRoundup(db, opts),
    runWeeklyResourceRoundup(db, opts),
  ]);

  assert.equal(r1.emailsSent + r2.emailsSent, 1);
  assert.equal(resendRequests.length, 1);
  assert.ok(
      typeof resendRequests[0].headers['Idempotency-Key'] === 'string' &&
      resendRequests[0].headers['Idempotency-Key'].startsWith('weekly-'),
  );
});

test('article first publish records skills once; body-only updates/retries do not resend; new links retain normal handling', async () => {
  const db = createMockDb();
  seedCoreSkills(db);
  let sends = 0;
  const handler = onResourceWrittenHandler(db, {
    messaging: {async sendEachForMulticast() { sends++; throw new Error('No recipients expected'); }},
    sendEmail: async () => { sends++; throw new Error('No recipients expected'); },
  });
  const first = {type: 'article', status: 'published', authorUid: 'author', articleRevision: 1,
    name: 'Article', content: 'first', skillTreeIds: ['rider.mounted.shoulder_in']};
  const a = await handler(makeResourceEvent('article-edit', first));
  assert.equal(a.status, 'processed');
  const bodyEdit = {...first, content: 'edited', articleRevision: 2, lastPublishOperationId: 'edit-op'};
  const b = await handler(makeResourceEvent('article-edit', bodyEdit, {beforeData: first}));
  assert.equal(b.reason, 'no_new_skills');
  const retry = await handler(makeResourceEvent('article-edit', bodyEdit, {beforeData: first}));
  assert.equal(retry.reason, 'no_new_skills');
  const linked = {...bodyEdit, skillTreeIds: [...first.skillTreeIds, 'rider.in_hand.turn_on_forehand']};
  const c = await handler(makeResourceEvent('article-edit', linked, {beforeData: bodyEdit}));
  assert.equal(c.status, 'processed');
  assert.deepEqual(db.store.get(`${RESOURCE_STATE_COLLECTION}/article-edit`).knownSkillIds.sort(), linked.skillTreeIds.sort());
  assert.equal(sends, 0);
});

test('article notifications with real subscribed recipients: first publish notifies once, body edit/retry sends nothing, new skill notifies new skill subscribers without duplicating prior recipients', async () => {
  const db = createMockDb();
  seedCoreSkills(db);
  const reader1Uid = 'uid-reader-1';
  const reader1Email = 'reader1@example.com';
  const reader1ProfileId = profileIdForEmail(reader1Email);
  const reader2Uid = 'uid-reader-2';
  const reader2Email = 'reader2@example.com';
  const reader2ProfileId = profileIdForEmail(reader2Email);
  const enabledAtMs = Date.UTC(2026, 11, 8, 10, 0, 0);
  const publishTimeMs = Date.UTC(2026, 11, 8, 11, 0, 0);

  for (const [uid, email, pid, skillId, tok] of [
    [reader1Uid, reader1Email, reader1ProfileId, 'rider.mounted.shoulder_in', 'tok-reader-1'],
    [reader2Uid, reader2Email, reader2ProfileId, 'rider.in_hand.turn_on_forehand', 'tok-reader-2'],
  ]) {
    db.store.set(`Rider_Profile/${pid}`, {id: pid, ownerUid: uid, email});
    db.store.set(`${PREFERENCES_COLLECTION}/${uid}`, {
      ownerUid: uid,
      riderEmail: email,
      riderProfileId: pid,
      newResources: {
        mode: 'instant',
        channels: {email: true, push: true},
        includeMyLearningSkills: true,
        selectedHorseIds: [],
        enabledAt: new Date(enabledAtMs),
      },
    });
    db.store.set(`Rider_Profile/${pid}/SkillProgress/${skillId}`, {
      skillId,
      subject: 'rider',
      levels: {intermediate: {state: 'LEARNING'}},
    });
    db.store.set(`RiderProfiles/${email}/tokens/${tok}`, {token: tok, platform: 'web'});
  }

  const pushes = [];
  const emails = [];
  const handler = onResourceWrittenHandler(db, {
    auth: createFakeAuth({
      [reader1Uid]: {uid: reader1Uid, email: reader1Email, emailVerified: true},
      [reader2Uid]: {uid: reader2Uid, email: reader2Email, emailVerified: true},
    }),
    messaging: {
      async sendEachForMulticast(payload) {
        pushes.push(payload);
        return {
          successCount: payload.tokens.length,
          failureCount: 0,
          responses: payload.tokens.map(() => ({success: true})),
        };
      },
    },
    sendEmail: async (to, mail) => {
      emails.push({to, mail});
      return {sent: true, provider: 'test'};
    },
    unsubscribeSecret: 'test-secret',
    nowFn: () => publishTimeMs,
  });

  const first = {
    type: 'article',
    status: 'published',
    authorUid: 'uid-author',
    articleRevision: 1,
    name: 'Balanced Halt',
    content: '[{"insert":"Prepare early\\n"}]',
    skillTreeIds: ['rider.mounted.shoulder_in'],
  };
  await handler(makeResourceEvent('art-live', first, {beforeData: null, updateTimeMs: publishTimeMs}));
  assert.equal(pushes.length, 1);
  assert.equal(emails.length, 1);
  assert.equal(emails[0].to, reader1Email);

  const bodyEdit = {
    ...first,
    content: '[{"insert":"Edited body\\n"}]',
    articleRevision: 2,
    lastEditByUid: 'uid-editor',
    lastPublishOperationId: 'op-2',
  };
  const rEdit = await handler(
      makeResourceEvent('art-live', bodyEdit, {beforeData: first, updateTimeMs: publishTimeMs + 60_000}),
  );
  assert.equal(rEdit.reason, 'no_new_skills');
  assert.equal(pushes.length, 1);
  assert.equal(emails.length, 1);

  const rRetry = await handler(
      makeResourceEvent('art-live', bodyEdit, {beforeData: bodyEdit, updateTimeMs: publishTimeMs + 90_000}),
  );
  assert.equal(rRetry.reason, 'no_new_skills');
  assert.equal(pushes.length, 1);
  assert.equal(emails.length, 1);

  const addedSkill = {
    ...bodyEdit,
    articleRevision: 3,
    skillTreeIds: ['rider.mounted.shoulder_in', 'rider.in_hand.turn_on_forehand'],
  };
  await handler(
      makeResourceEvent('art-live', addedSkill, {beforeData: bodyEdit, updateTimeMs: publishTimeMs + 120_000}),
  );
  assert.equal(pushes.length, 2);
  assert.equal(emails.length, 2);
  assert.equal(emails[1].to, reader2Email);
  assert.match(emails[1].mail.html, /Turn on the Forehand/);
});
