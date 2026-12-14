'use strict';

const {before, after, test} = require('node:test');
const assert = require('node:assert/strict');
const admin = require('../functions/node_modules/firebase-admin');
const {
  dictionaryCommunityHandler,
  moderateDictionaryCommunityHandler,
} = require('../functions/dictionary_community');
const {sharePreviewHandler} = require('../functions/share_preview');

const PROJECT_ID = 'demo-dictionary-community-int';
let app;
let db;
let opCounter = 0;
const op = (p = 'emu_op') => `${p}_${++opCounter}_${Date.now()}`;

function req(uid, name, data, extra = {}) {
  return {
    auth: {
      uid,
      token: {email: `${uid}@example.com`, email_verified: true, name, ...extra},
    },
    data,
  };
}

before(async () => {
  process.env.FIRESTORE_EMULATOR_HOST = process.env.FIRESTORE_EMULATOR_HOST || '127.0.0.1:8080';
  app = admin.initializeApp({projectId: PROJECT_ID}, 'dict-comm-int');
  db = app.firestore();

  await db.collection('DictionaryPublic').doc('catalogue').set({
    initialized: true,
    version: 1,
  });
  await db.collection('DictionaryEntries').doc('half-halt').set({
    id: 'half-halt',
    slug: 'half-halt',
    term: 'Half-Halt',
    definition: 'A brief rebalancing cue.',
    status: 'published',
    revision: 2,
    publishedAt: new Date('2026-12-01T00:00:00Z'),
  });
  await db.collection('DictionaryEntries').doc('pace-speed').set({
    id: 'pace-speed',
    slug: 'pace-speed',
    term: 'Pace (Speed)',
    definition: 'Speed of travel.',
    status: 'published',
    revision: 1,
    publishedAt: new Date('2026-12-01T00:00:00Z'),
  });
  await db.collection('DictionaryEntries').doc('pace-gait').set({
    id: 'pace-gait',
    slug: 'pace-gait',
    term: 'Pace (Gait)',
    definition: 'Two-beat lateral gait.',
    status: 'published',
    revision: 1,
    publishedAt: new Date('2026-12-01T00:00:00Z'),
  });
});

after(async () => {
  if (app) await app.delete();
});

test('Real Firestore Emulator: 5-voter Model C flow, bounded candidate query, F1/F3/F5/F6/F7/F8 & real concurrent edit/vote race', async () => {
  const community = dictionaryCommunityHandler(db);
  const moderate = moderateDictionaryCommunityHandler(db);

  // 1. Launch gate blocks member writes until admin enables (with adopted 5-vote minimum).
  await assert.rejects(
      () => community(req('r1', 'Rider One', {
        action: 'create_post',
        operationId: op(),
        kind: 'definition',
        targetScope: 'meaning',
        meaningId: 'half-halt',
        definition: 'Should fail while disabled',
      })),
      /not enabled yet/i,
  );
  await moderate(req('admin1', 'Matt', {
    action: 'set_community_config',
    enabled: true,
    minPrimaryVotes: 5,
  }, {admin: true}));

  // 2. F1: public proposedTerm email rejected in real emulator.
  await assert.rejects(
      () => community(req('r1', 'Rider One', {
        action: 'create_post',
        operationId: op(),
        kind: 'new_term',
        targetScope: 'new_term',
        proposedTerm: 'private.person@example.com',
        definition: 'Should reject',
      })),
      /email/i,
  );

  // 3. F3: real concurrent edit_post + first set_helpful race on rev 1 ->
  //    EXACTLY ONE succeeds and the other fails cleanly with revision/lock protection!
  const racePost = await community(req('race_author', 'Race Author', {
    action: 'create_post',
    operationId: op(),
    kind: 'definition',
    targetScope: 'meaning',
    meaningId: 'half-halt',
    definition: 'Version 1 text before concurrent race.',
  }));
  const [editOutcome, voteOutcome] = await Promise.allSettled([
    community(req('race_author', 'Race Author', {
      action: 'edit_post',
      postId: racePost.postId,
      expectedContentRevision: 1,
      definition: 'Version 2 edited concurrently.',
    })),
    community(req('race_voter', 'Race Voter', {
      action: 'set_helpful',
      targetType: 'post',
      targetId: racePost.postId,
      helpful: true,
      expectedContentRevision: 1,
    })),
  ]);
  const succeeded = [editOutcome, voteOutcome].filter((r) => r.status === 'fulfilled');
  const rejected = [editOutcome, voteOutcome].filter((r) => r.status === 'rejected');
  assert.equal(succeeded.length, 1, 'Exactly one of concurrent edit/first-vote must win');
  assert.equal(rejected.length, 1, 'Exactly one of concurrent edit/first-vote must reject');

  // Missing expectedContentRevision on positive endorsement is rejected.
  await assert.rejects(
      () => community(req('race_voter2', 'Voter 2', {
        action: 'set_helpful',
        targetType: 'post',
        targetId: racePost.postId,
        helpful: true,
      })),
      /expectedContentRevision is required/i,
  );

  // 4. F6: manual incorporated outcome rejected in real emulator.
  await assert.rejects(
      () => moderate(req('admin1', 'Matt', {
        action: 'set_post_outcome',
        postId: racePost.postId,
        reviewStatus: 'incorporated',
        linkedEntryId: 'half-halt',
        incorporatedRevision: 9999,
        expectedContentRevision: 1,
        resolutionNote: 'Should reject',
      }, {admin: true})),
      /editorial publication/i,
  );

  // 5. Real 5-voter Model C promotion + earliest tie-break + bounded visible-definition query + hide/invalidation.
  // Add a note on pace-speed to confirm bounded candidate query ignores notes cleanly.
  await community(req('note_u', 'Note Writer', {
    action: 'create_post',
    operationId: op(),
    kind: 'note',
    targetScope: 'meaning',
    meaningId: 'pace-speed',
    body: 'Ordinary barn note that must not interfere with definition ranking.',
  }));
  const d1 = await community(req('r1', 'Rider One', {
    action: 'create_post',
    operationId: op(),
    kind: 'definition',
    targetScope: 'meaning',
    meaningId: 'pace-speed',
    definition: 'Early definition of pace speed.',
  }));
  const d2 = await community(req('r2', 'Rider Two', {
    action: 'create_post',
    operationId: op(),
    kind: 'definition',
    targetScope: 'meaning',
    meaningId: 'pace-speed',
    definition: 'Later definition of pace speed.',
  }));

  for (let i = 1; i <= 5; i++) {
    await community(req(`vb${i}`, `Voter B${i}`, {
      action: 'set_helpful',
      targetType: 'post',
      targetId: d2.postId,
      helpful: true,
      expectedContentRevision: 1,
    }));
  }
  let summarySnap = await db.collection('DictionaryCommunitySummary').doc('pace-speed').get();
  assert.equal(summarySnap.data().activePrimaryPostId, d2.postId);

  // 5 votes on d1 ties at 5 -> earlier submission d1 takes #1!
  for (let i = 1; i <= 5; i++) {
    await community(req(`va${i}`, `Voter A${i}`, {
      action: 'set_helpful',
      targetType: 'post',
      targetId: d1.postId,
      helpful: true,
      expectedContentRevision: 1,
    }));
  }
  summarySnap = await db.collection('DictionaryCommunitySummary').doc('pace-speed').get();
  assert.equal(summarySnap.data().activePrimaryPostId, d1.postId);

  // F5: Report d1, then author withdraws -> snapshot survives in DictionaryReports!
  const rep = await community(req('rep_u', 'Reporter', {
    action: 'report_content',
    targetType: 'post',
    targetId: d1.postId,
    reason: 'misinformation',
  }));
  await community(req('r1', 'Rider One', {
    action: 'withdraw_post',
    postId: d1.postId,
  }));
  const repDoc = await db.collection('DictionaryReports').doc(rep.reportId).get();
  assert.equal(repDoc.data().contentSnapshot.definition, 'Early definition of pace speed.');
  summarySnap = await db.collection('DictionaryCommunitySummary').doc('pace-speed').get();
  assert.equal(summarySnap.data().activePrimaryPostId, d2.postId);

  // F7: Raising threshold from 5 to 6 immediately recomputes pace-speed summary to null!
  const cfg = await moderate(req('admin1', 'Matt', {
    action: 'set_community_config',
    enabled: true,
    minPrimaryVotes: 6,
  }, {admin: true}));
  assert.ok(cfg.recomputedCount >= 1);
  summarySnap = await db.collection('DictionaryCommunitySummary').doc('pace-speed').get();
  assert.equal(summarySnap.data().activePrimaryPostId, null);

  // F8: G2 publish + rename automatically preserves historical /Dictionary/pace in sharePreview!
  await moderate(req('admin1', 'Matt', {
    action: 'publish_groups',
    expectedManifestVersion: 0,
    operationId: op('pub_g'),
    groups: [{
      groupId: 'grp_pace',
      slug: 'pace',
      headword: 'Pace',
      lookupKeys: ['pace'],
      routeAliases: [],
      senses: [
        {entryId: 'pace-speed', label: 'Speed', order: 1},
        {entryId: 'pace-gait', label: 'Gait', order: 2},
      ],
    }],
  }, {admin: true}));
  await moderate(req('admin1', 'Matt', {
    action: 'publish_groups',
    expectedManifestVersion: 1,
    operationId: op('pub_g'),
    groups: [{
      groupId: 'grp_pace',
      slug: 'pace-overview',
      headword: 'Pace Overview',
      lookupKeys: ['pace overview'],
      routeAliases: [],
      senses: [
        {entryId: 'pace-speed', label: 'Speed', order: 1},
        {entryId: 'pace-gait', label: 'Gait', order: 2},
      ],
    }],
  }, {admin: true}));

  const preview = sharePreviewHandler(db, {
    fetchFn: async () => ({ok: false}),
    groupsCacheTtlMs: 0,
  });
  let htmlOld = '';
  await preview({
    headers: {host: 'horseandriderscompanion.com'},
    path: '/Dictionary/pace',
  }, {set: () => {}, status: () => ({send: (body) => { htmlOld = body; }})});
  assert.match(htmlOld, /Pace Overview — Equestrian Dictionary/);
  assert.match(htmlOld, /1\. Speed of travel\./);
  assert.match(htmlOld, /2\. Two-beat lateral gait\./);
});

test('Real Firestore Emulator R1: >200 visible definitions keep winner, promote runner-up, and pin beyond top cutoff', async () => {
  const community = dictionaryCommunityHandler(db);
  const moderate = moderateDictionaryCommunityHandler(db);

  await moderate(req('admin1', 'Matt', {
    action: 'set_community_config',
    enabled: true,
    minPrimaryVotes: 5,
  }, {admin: true}));

  const batch = db.batch();
  for (let i = 0; i < 201; i++) {
    const id = 'r1_' + String(i).padStart(4, '0');
    const helpfulCount = i === 200 ? 6 : (i === 199 ? 5 : 0);
    batch.set(db.collection('DictionaryCommunityPosts').doc(id), {
      postId: id,
      schemaVersion: 1,
      targetScope: 'meaning',
      meaningId: 'half-halt',
      kind: 'definition',
      visibility: 'visible',
      contentRevision: 1,
      helpfulCount,
      contentLocked: helpfulCount > 0,
      createdAt: new Date('2026-12-14T00:00:00Z'),
      definition: `R1 definition ${i}`,
    });
    batch.set(db.collection('DictionaryCommunityMeta').doc(`post_${id}`), {
      type: 'post',
      postId: id,
      authorUid: `r1_author_${i}`,
      meaningId: 'half-halt',
      kind: 'definition',
    });
  }
  batch.set(db.collection('DictionaryCommunitySummary').doc('half-halt'), {
    schemaVersion: 1,
    meaningId: 'half-halt',
    summaryRevision: 1,
    rankingConfigVersion: 1,
    minPrimaryVotes: 5,
    primaryOverride: {mode: 'auto', postId: null, postContentRevision: null, publicReason: null},
    activePrimaryPostId: 'r1_0200',
    activePrimaryPostRevision: 1,
    activePrimaryHelpfulCount: 6,
  });
  await batch.commit();

  // Voting on r1_0000 MUST leave r1_0200 (6 votes) intact!
  await community(req('r1_voter_a', 'Voter A', {
    action: 'set_helpful',
    targetType: 'post',
    targetId: 'r1_0000',
    helpful: true,
    expectedContentRevision: 1,
  }));
  let sum = await db.collection('DictionaryCommunitySummary').doc('half-halt').get();
  assert.equal(sum.data().activePrimaryPostId, 'r1_0200');

  // Hiding r1_0200 immediately promotes runner-up r1_0199 (5 votes).
  await moderate(req('mod1', 'Mod', {
    action: 'hide_post',
    postId: 'r1_0200',
    reason: 'Cleanup',
  }, {moderator: true}));
  sum = await db.collection('DictionaryCommunitySummary').doc('half-halt').get();
  assert.equal(sum.data().activePrimaryPostId, 'r1_0199');

  // Admin can pin r1_0150 (0 votes, outside top-5 ranking cutoff) and it persists across votes.
  await moderate(req('admin1', 'Matt', {
    action: 'set_primary_override',
    meaningId: 'half-halt',
    mode: 'pin_post',
    postId: 'r1_0150',
    expectedContentRevision: 1,
    publicReason: 'Pinned clear definition.',
  }, {admin: true}));
  sum = await db.collection('DictionaryCommunitySummary').doc('half-halt').get();
  assert.equal(sum.data().activePrimaryPostId, 'r1_0150');

  await community(req('r1_voter_b', 'Voter B', {
    action: 'set_helpful',
    targetType: 'post',
    targetId: 'r1_0002',
    helpful: true,
    expectedContentRevision: 1,
  }));
  sum = await db.collection('DictionaryCommunitySummary').doc('half-halt').get();
  assert.equal(sum.data().activePrimaryPostId, 'r1_0150');
});
