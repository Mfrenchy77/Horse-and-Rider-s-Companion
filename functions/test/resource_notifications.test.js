/* eslint-disable require-jsdoc */
/* eslint max-len: ["error", { "code": 120, "ignoreUrls": true, "ignoreStrings": true, "ignoreTemplateLiterals": true, "ignoreComments": true }] */

'use strict';

const assert = require('node:assert/strict');
const {test} = require('node:test');

const {
  createEmailSender,
  createUnsubscribeToken,
  verifyUnsubscribeToken,
} = require('../email_delivery');
const {
  DELIVERIES_COLLECTION,
  PREFERENCES_COLLECTION,
  WEEKLY_QUEUE_COLLECTION,
  formatInstantEmail,
  formatWeeklyRoundupEmail,
  onResourceWrittenHandler,
  profileIdForEmail,
  runWeeklyResourceRoundup,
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

  function makeQuery(colPath, filters = []) {
    return {
      where(field, op, value) {
        return makeQuery(colPath, [...filters, {field, op, value}]);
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
            return false;
          });
          if (matches) {
            docs.push(makeSnap(path, data));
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

  return {
    store,
    collection(name) {
      return makeCol(name);
    },
    async runTransaction(fn) {
      const tx = {
        async get(ref) {
          return ref.get();
        },
        set(ref, data, opts) {
          return ref.set(data, opts);
        },
      };
      return fn(tx);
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

function makeResourceEvent(resourceId, afterData, {updateTimeMs} = {}) {
  return {
    params: {resourceId},
    data: {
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
      'https://horse-and-riders-compani-d2bd4.web.app/Resources/Comments/res-eliza-shoulder-in',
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
    unsubscribeUrl: 'https://horse-and-riders-compani-d2bd4.web.app/notifications/unsubscribe?token=abc',
  });

  assert.match(instant.html, /#14272D/);
  assert.match(instant.html, /#F29A81/);
  assert.match(instant.html, /https:\/\/horse-and-riders-compani-d2bd4\.web\.app\/assets\/assets\/horse_logo\.png/);
  assert.match(instant.html, /https:\/\/horse-and-riders-compani-d2bd4\.web\.app\/assets\/assets\/horse_text\.png/);
  assert.match(instant.html, /href="https:\/\/horse-and-riders-compani-d2bd4\.web\.app\/"/);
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
    unsubscribeUrl: 'https://horse-and-riders-compani-d2bd4.web.app/notifications/unsubscribe?token=abc',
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
    unsubscribeUrl: 'https://horse-and-riders-compani-d2bd4.web.app/notifications/unsubscribe?token=abc',
  });

  assert.match(weekly.html, /WEEKLY ROUNDUP/);
  assert.match(weekly.html, /https:\/\/horse-and-riders-compani-d2bd4\.web\.app\/assets\/assets\/horse_logo\.png/);
  assert.match(weekly.html, /https:\/\/horse-and-riders-compani-d2bd4\.web\.app\/assets\/assets\/horse_text\.png/);
  assert.match(weekly.html, /href="https:\/\/horse-and-riders-compani-d2bd4\.web\.app\/"/);
  assert.match(weekly.html, /Shoulder-In/);
  assert.match(weekly.html, /Turn on the Forehand/);
  assert.match(weekly.html, /for Bella/);
});
