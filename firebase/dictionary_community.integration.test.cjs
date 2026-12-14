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

test('Real Firestore Emulator transaction round-trip: launch gate, Model C promotion, lock, hide/restore, and G2 publish + preview', async () => {
  const community = dictionaryCommunityHandler(db);
  const moderate = moderateDictionaryCommunityHandler(db);

  // 1. Server launch gate blocks member writes before admin enables.
  await assert.rejects(
      () => community(req('r1', 'Rider One', {
        action: 'create_post',
        kind: 'definition',
        targetScope: 'meaning',
        meaningId: 'half-halt',
        definition: 'Should fail while disabled',
      })),
      /not enabled yet/i,
  );

  // 2. Admin enables community with threshold 2 for fast integration test.
  await moderate(req('admin1', 'Matt', {
    action: 'set_community_config',
    enabled: true,
    minPrimaryVotes: 2,
  }, {admin: true}));

  // 3. Create two competing definitions and promote via real Firestore tx queries.
  const d1 = await community(req('r1', 'Rider One', {
    action: 'create_post',
    kind: 'definition',
    targetScope: 'meaning',
    meaningId: 'half-halt',
    definition: 'Early definition of half-halt.',
  }));
  const d2 = await community(req('r2', 'Rider Two', {
    action: 'create_post',
    kind: 'definition',
    targetScope: 'meaning',
    meaningId: 'half-halt',
    definition: 'Second definition of half-halt.',
  }));

  // 2 votes on d2 -> promotes d2 in the same transaction.
  await community(req('v1', 'Voter 1', {
    action: 'set_helpful',
    targetType: 'post',
    targetId: d2.postId,
    helpful: true,
    expectedContentRevision: 1,
  }));
  await community(req('v2', 'Voter 2', {
    action: 'set_helpful',
    targetType: 'post',
    targetId: d2.postId,
    helpful: true,
    expectedContentRevision: 1,
  }));

  let summarySnap = await db.collection('DictionaryCommunitySummary').doc('half-halt').get();
  assert.equal(summarySnap.exists, true);
  assert.equal(summarySnap.data().activePrimaryPostId, d2.postId);

  // 2 votes on d1 -> ties at 2 -> earliest (d1) takes #1 atomically!
  await community(req('v3', 'Voter 3', {
    action: 'set_helpful',
    targetType: 'post',
    targetId: d1.postId,
    helpful: true,
  }));
  await community(req('v4', 'Voter 4', {
    action: 'set_helpful',
    targetType: 'post',
    targetId: d1.postId,
    helpful: true,
  }));

  summarySnap = await db.collection('DictionaryCommunitySummary').doc('half-halt').get();
  assert.equal(summarySnap.data().activePrimaryPostId, d1.postId);

  // Moderator hides d1 -> immediate transactional fallback to d2.
  await moderate(req('mod1', 'Mod', {
    action: 'hide_post',
    postId: d1.postId,
    reason: 'Test hide',
  }, {moderator: true}));
  summarySnap = await db.collection('DictionaryCommunitySummary').doc('half-halt').get();
  assert.equal(summarySnap.data().activePrimaryPostId, d2.postId);

  // Moderator invalidates v1's vote on d2 -> drops to 1 -> falls back to baseline (null).
  const inv = await moderate(req('mod1', 'Mod', {
    action: 'invalidate_contributor_votes',
    uid: 'v1',
    reason: 'Test invalidation',
  }, {moderator: true}));
  assert.equal(inv.invalidatedCount, 1);
  summarySnap = await db.collection('DictionaryCommunitySummary').doc('half-halt').get();
  assert.equal(summarySnap.data().activePrimaryPostId, null);

  // G2 publish_groups + sharePreview reading live Firestore DictionaryPublic/groups.
  const pub = await moderate(req('admin1', 'Matt', {
    action: 'publish_groups',
    expectedManifestVersion: 0,
    operationId: 'int_pub_groups_1',
    groups: [{
      groupId: 'grp_pace',
      slug: 'pace',
      headword: 'Pace',
      lookupKeys: ['pace'],
      routeAliases: ['pace-senses'],
      senses: [
        {entryId: 'pace-speed', label: 'Speed', order: 1},
        {entryId: 'pace-gait', label: 'Gait', order: 2},
      ],
    }],
  }, {admin: true}));
  assert.equal(pub.manifestVersion, 1);

  const preview = sharePreviewHandler(db, {
    fetchFn: async () => ({ok: false}),
    groupsCacheTtlMs: 0,
  });
  let html = '';
  await preview({
    headers: {host: 'horseandriderscompanion.com'},
    path: '/Dictionary/pace-senses',
  }, {
    set: () => {},
    status: () => ({send: (body) => { html = body; }}),
  });
  assert.match(html, /Pace — Equestrian Dictionary/);
  assert.match(html, /1\. Speed of travel\./);
  assert.match(html, /2\. Two-beat lateral gait\./);
});
