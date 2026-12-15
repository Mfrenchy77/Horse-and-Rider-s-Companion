'use strict';

const {before, after, test} = require('node:test');
const assert = require('node:assert/strict');
const admin = require('../functions/node_modules/firebase-admin');
const {
  dictionaryCommunityHandler,
  moderateDictionaryCommunityHandler,
} = require('../functions/dictionary_community');
const {editDictionary} = require('../functions/dictionary');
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

test('Real Firestore Emulator Slice 3: atomic incorporation via editDictionary publish sets incorporatedRevision and creditConsent attribution', async () => {
  const community = dictionaryCommunityHandler(db);
  const edit = editDictionary(db);

  const pYes = await community(req('inc_yes', 'Elena Credit', {
    action: 'create_post',
    operationId: op('inc_y'),
    kind: 'definition',
    targetScope: 'meaning',
    meaningId: 'pace-gait',
    definition: 'Clarified two-beat gait explanation.',
    displayName: 'Elena Credit',
    creditConsent: true,
  }));
  const pNo = await community(req('inc_no', 'Private Rider', {
    action: 'create_post',
    operationId: op('inc_n'),
    kind: 'note',
    targetScope: 'meaning',
    meaningId: 'pace-gait',
    body: 'Mention harness vs saddle use.',
    displayName: 'Private Rider',
    creditConsent: false,
  }));

  const updatedEntry = {
    id: 'pace-gait',
    slug: 'pace-gait',
    term: 'Pace (Gait)',
    definition: 'Two-beat lateral gait seen in harness racing and gaited breeds.',
    categories: ['Gaits'],
    contextual: false,
  };

  await edit({
    auth: {uid: 'admin1', token: {admin: true, email_verified: true, name: 'Matt'}},
    data: {
      action: 'save',
      id: 'pace-gait',
      expectedRevision: 1,
      entry: updatedEntry,
      communityPostIds: [pYes.postId, pNo.postId],
    },
  });
  let postYesSnap = await db.collection('DictionaryCommunityPosts').doc(pYes.postId).get();
  assert.equal(postYesSnap.data().reviewStatus, 'added_to_draft');
  assert.equal(postYesSnap.data().incorporatedRevision, null);

  await edit({
    auth: {uid: 'admin1', token: {admin: true, email_verified: true, name: 'Matt'}},
    data: {
      action: 'publish',
      id: 'pace-gait',
      expectedRevision: 2,
      entry: updatedEntry,
      incorporationNote: 'Adopted gait clarification in revision 3.',
    },
  });

  const entrySnap = await db.collection('DictionaryEntries').doc('pace-gait').get();
  assert.equal(entrySnap.data().revision, 3);
  assert.deepEqual(entrySnap.data().attributions, ['Elena Credit']);

  const revSnap = await db.collection('DictionaryDrafts').doc('pace-gait').collection('Revisions').doc('3').get();
  assert.deepEqual(revSnap.data().incorporatedCommunityPostIds, [pYes.postId, pNo.postId]);

  postYesSnap = await db.collection('DictionaryCommunityPosts').doc(pYes.postId).get();
  assert.equal(postYesSnap.data().reviewStatus, 'incorporated');
  assert.equal(postYesSnap.data().incorporatedRevision, 3);

  const actNoSnap = await db.collection('DictionaryMemberActivity').doc('inc_no').collection('Items').doc(`post_${pNo.postId}`).get();
  assert.equal(actNoSnap.data().reviewStatus, 'incorporated');
  assert.equal(actNoSnap.data().incorporatedRevision, 3);
});

test('Real Firestore Emulator Slice 3 C3–C6: consent attributions, revision lock, detach, distinct additional_meaning, disabled reporting & durable baselineRevision', async () => {
  const community = dictionaryCommunityHandler(db);
  const moderate = moderateDictionaryCommunityHandler(db);
  const edit = editDictionary(db);
  const adminToken = {uid: 'admin_c36', token: {admin: true, email_verified: true, name: 'Matt'}};

  // Ensure seeded entries for this test exist with prior credit.
  for (const id of ['c36-credit', 'c36-summary', 'c36-nosum', 'c36-drift', 'c36-detach', 'c36-race']) {
    await db.collection('DictionaryEntries').doc(id).set({
      id,
      slug: id,
      term: id,
      definition: `Baseline wording for ${id}.`,
      categories: ['Riding'],
      contextual: false,
      status: 'published',
      revision: 1,
      attributions: ['Earlier Author'],
    });
  }
  await db.collection('DictionaryPublic').doc('catalogue').set({version: 52, initialized: true}, {merge: true});
  await moderate({
    auth: adminToken,
    data: {action: 'set_community_config', enabled: true, minPrimaryVotes: 5},
  });

  // 1. C3: Explicit client attributions cannot overwrite existing credits or credit unconsented author.
  const unconsented = await community(req('u_uncon', 'Unconsented Member', {
    action: 'create_post',
    operationId: op('u_uncon'),
    kind: 'definition',
    targetScope: 'meaning',
    meaningId: 'c36-credit',
    definition: 'Unconsented wording.',
    creditConsent: false,
  }));
  await assert.rejects(
      () => edit({
        auth: adminToken,
        data: {
          action: 'publish',
          id: 'c36-credit',
          expectedRevision: 1,
          communityPostIds: [unconsented.postId],
          entry: {
            id: 'c36-credit',
            slug: 'c36-credit',
            term: 'c36-credit',
            definition: 'Revised baseline wording.',
            categories: ['Riding'],
            contextual: false,
            attributions: ['Unconsented Member'],
          },
        },
      }),
      {code: 'failed-precondition'},
  );
  assert.deepEqual(
      (await db.collection('DictionaryEntries').doc('c36-credit').get()).data().attributions,
      ['Earlier Author'],
  );

  // 2. C4: Author editing linked post invalidates draft publish until re-reviewed; explicit detach reverts added_to_draft.
  const driftPost = await community(req('u_drift', 'Drift Member', {
    action: 'create_post',
    operationId: op('u_drift'),
    kind: 'definition',
    targetScope: 'meaning',
    meaningId: 'c36-drift',
    definition: 'Initial suggestion.',
    creditConsent: true,
  }));
  await edit({
    auth: adminToken,
    data: {
      action: 'save',
      id: 'c36-drift',
      expectedRevision: 1,
      communityPostIds: [driftPost.postId],
      incorporationNote: 'Carried editorial feedback.',
      entry: {
        id: 'c36-drift',
        slug: 'c36-drift',
        term: 'c36-drift',
        definition: 'Edited wording for c36-drift.',
        categories: ['Riding'],
        contextual: false,
      },
    },
  });
  await community(req('u_drift', 'Drift Member', {
    action: 'edit_post',
    postId: driftPost.postId,
    definition: 'Changed without re-review.',
    expectedContentRevision: 1,
  }));
  await assert.rejects(
      () => edit({
        auth: adminToken,
        data: {
          action: 'publish',
          id: 'c36-drift',
          expectedRevision: 2,
          entry: {
            id: 'c36-drift',
            slug: 'c36-drift',
            term: 'c36-drift',
            definition: 'Edited wording for c36-drift.',
            categories: ['Riding'],
            contextual: false,
          },
        },
      }),
      {code: 'aborted'},
  );
  await edit({
    auth: adminToken,
    data: {
      action: 'save',
      id: 'c36-drift',
      expectedRevision: 2,
      communityPostIds: [],
      entry: {
        id: 'c36-drift',
        slug: 'c36-drift',
        term: 'c36-drift',
        definition: 'Edited wording for c36-drift.',
        categories: ['Riding'],
        contextual: false,
      },
    },
  });
  const revertedDrift = await db.collection('DictionaryCommunityPosts').doc(driftPost.postId).get();
  assert.equal(revertedDrift.data().reviewStatus, 'open');

  // 3. C5: Additional meaning publishes under distinct ID; General (group) scope incorporates cleanly; later outcome cannot erase incorporation.
  const addMeaning = await community(req('u_add', 'Sense Author', {
    action: 'create_post',
    operationId: op('u_add_m'),
    kind: 'additional_meaning',
    targetScope: 'meaning',
    meaningId: 'pace-speed',
    definition: 'Steady rhythm between obstacles.',
    creditConsent: true,
  }));
  await assert.rejects(
      () => edit({
        auth: adminToken,
        data: {
          action: 'publish',
          id: 'pace-speed',
          expectedRevision: 1,
          communityPostIds: [addMeaning.postId],
          entry: {
            id: 'pace-speed',
            slug: 'pace-speed',
            term: 'Pace (Speed)',
            definition: 'Overwriting wrong meaning.',
            categories: ['Riding'],
            contextual: false,
          },
        },
      }),
      {code: 'failed-precondition'},
  );
  await edit({
    auth: adminToken,
    data: {
      action: 'publish',
      id: 'pace-cadence',
      expectedRevision: 0,
      communityPostIds: [addMeaning.postId],
      entry: {
        id: 'pace-cadence',
        slug: 'pace-cadence',
        term: 'Pace (Cadence)',
        definition: 'Steady rhythm between obstacles.',
        categories: ['Riding'],
        contextual: false,
      },
    },
  });
  assert.equal((await db.collection('DictionaryEntries').doc('pace-cadence').get()).data().revision, 1);
  await assert.rejects(
      () => moderate({
        auth: adminToken,
        data: {
          action: 'set_post_outcome',
          postId: addMeaning.postId,
          reviewStatus: 'not_adopted',
          resolutionNote: 'Should not erase finalized incorporation.',
        },
      }),
      {code: 'failed-precondition'},
  );

  // 4. C6: Missing summary created; baselineRevision == baselineRevisionConsidered across publish/pin/republish.
  const sumPost = await community(req('u_sum', 'Summary Rider', {
    action: 'create_post',
    operationId: op('u_sum'),
    kind: 'definition',
    targetScope: 'meaning',
    meaningId: 'c36-nosum',
    definition: 'Summary creation test wording.',
    creditConsent: true,
  }));
  await edit({
    auth: adminToken,
    data: {
      action: 'publish',
      id: 'c36-nosum',
      expectedRevision: 1,
      communityPostIds: [sumPost.postId],
      entry: {
        id: 'c36-nosum',
        slug: 'c36-nosum',
        term: 'c36-nosum',
        definition: 'Adopted summary creation wording.',
        categories: ['Riding'],
        contextual: false,
      },
    },
  });
  const createdSum = (await db.collection('DictionaryCommunitySummary').doc('c36-nosum').get()).data();
  assert.equal(createdSum.baselineRevision, 2);
  assert.equal(createdSum.baselineRevisionConsidered, 2);
  await edit({
    auth: adminToken,
    data: {
      action: 'publish',
      id: 'c36-nosum',
      expectedRevision: 2,
      entry: {
        id: 'c36-nosum',
        slug: 'c36-nosum',
        term: 'c36-nosum',
        definition: 'Further baseline update rev 3.',
        categories: ['Riding'],
        contextual: false,
      },
    },
  });
  const updatedSum = (await db.collection('DictionaryCommunitySummary').doc('c36-nosum').get()).data();
  assert.equal(updatedSum.baselineRevision, 3);
  assert.equal(updatedSum.baselineRevisionConsidered, 3);

  // 5. Disabled mode keeps safety reporting working for visible community posts.
  await moderate({
    auth: adminToken,
    data: {action: 'set_community_config', enabled: false, minPrimaryVotes: 5},
  });
  const repRes = await community(req('u_rep', 'Reporter Rider', {
    action: 'report_content',
    targetType: 'post',
    targetId: driftPost.postId,
    reason: 'misinformation',
    details: 'Safety reporting stays available while posting is paused.',
  }));
  assert.ok(repRes.reportId);

  // 6. Final closure checks: incorporated winner moderation/withdrawal/voting preserves history,
  // additional_meaning rejects existing entries, detach->publish reconciles, stale saves stay pinned,
  // and recompute_community_summaries respects live paused config.
  await moderate({
    auth: adminToken,
    data: {action: 'set_community_config', enabled: true, minPrimaryVotes: 5},
  });
  await db.collection('DictionaryEntries').doc('c36-inc-mod').set({
    id: 'c36-inc-mod',
    slug: 'c36-inc-mod',
    term: 'c36-inc-mod',
    definition: 'Baseline inc mod.',
    categories: ['Riding'],
    contextual: false,
    status: 'published',
    revision: 1,
  });
  await db.collection('DictionaryEntries').doc('c36-unrelated').set({
    id: 'c36-unrelated',
    slug: 'c36-unrelated',
    term: 'c36-unrelated',
    definition: 'Unrelated entry.',
    categories: ['Riding'],
    contextual: false,
    status: 'published',
    revision: 1,
  });
  const incMod = await community(req('u_incmod', 'Inc Mod Author', {
    action: 'create_post',
    operationId: op('u_incmod'),
    kind: 'definition',
    targetScope: 'meaning',
    meaningId: 'c36-inc-mod',
    definition: 'Community definition later incorporated.',
    creditConsent: true,
  }));
  for (let v = 1; v <= 5; v++) {
    await community(req(`u_incv_${v}`, `Voter ${v}`, {
      action: 'set_helpful',
      targetType: 'post',
      targetId: incMod.postId,
      helpful: true,
      expectedContentRevision: 1,
    }));
  }
  await edit({
    auth: adminToken,
    data: {
      action: 'publish',
      id: 'c36-inc-mod',
      expectedRevision: 1,
      communityPostIds: [incMod.postId],
      communityPostRevisions: {[incMod.postId]: 1},
      entry: {
        id: 'c36-inc-mod',
        slug: 'c36-inc-mod',
        term: 'c36-inc-mod',
        definition: 'Updated baseline inc mod.',
        categories: ['Riding'],
        contextual: false,
      },
    },
  });
  // Unvote -> hides as winner, history preserved; revote -> restores as winner.
  await community(req('u_incv_1', 'Voter 1', {
    action: 'set_helpful',
    targetType: 'post',
    targetId: incMod.postId,
    helpful: false,
  }));
  assert.equal((await db.collection('DictionaryCommunitySummary').doc('c36-inc-mod').get()).data().activePrimaryPostId, null);
  await community(req('u_incv_1', 'Voter 1', {
    action: 'set_helpful',
    targetType: 'post',
    targetId: incMod.postId,
    helpful: true,
    expectedContentRevision: 1,
  }));
  assert.equal((await db.collection('DictionaryCommunitySummary').doc('c36-inc-mod').get()).data().activePrimaryPostId, incMod.postId);

  // Moderator hide & restore preserve incorporated history.
  await moderate({
    auth: {uid: 'mod-closure', token: {moderator: true, email_verified: true}},
    data: {action: 'hide_post', postId: incMod.postId, reason: 'Mod check.'},
  });
  assert.equal((await db.collection('DictionaryCommunitySummary').doc('c36-inc-mod').get()).data().activePrimaryPostId, null);
  assert.equal((await db.collection('DictionaryCommunityPosts').doc(incMod.postId).get()).data().incorporatedRevision, 2);
  await moderate({
    auth: {uid: 'mod-closure', token: {moderator: true, email_verified: true}},
    data: {action: 'restore_post', postId: incMod.postId, reason: 'Cleared.'},
  });
  assert.equal((await db.collection('DictionaryCommunitySummary').doc('c36-inc-mod').get()).data().activePrimaryPostId, incMod.postId);

  // Author withdrawal keeps incorporatedRevision & attributions.
  await community(req('u_incmod', 'Inc Mod Author', {
    action: 'withdraw_post',
    postId: incMod.postId,
  }));
  const withdrawnInc = (await db.collection('DictionaryCommunityPosts').doc(incMod.postId).get()).data();
  assert.equal(withdrawnInc.visibility, 'removed');
  assert.equal(withdrawnInc.reviewStatus, 'incorporated');
  assert.equal(withdrawnInc.incorporatedRevision, 2);
  assert.deepEqual((await db.collection('DictionaryEntries').doc('c36-inc-mod').get()).data().attributions, ['Inc Mod Author']);

  // Group-scoped additional_meaning cannot overwrite another existing entry.
  const grpAdd = await community(req('u_grpadd', 'Group Sense Author', {
    action: 'create_post',
    operationId: op('u_grpadd'),
    kind: 'additional_meaning',
    targetScope: 'group',
    groupId: 'grp_pace',
    definition: 'New distinct meaning in pace group.',
  }));
  await assert.rejects(
      () => edit({
        auth: adminToken,
        data: {
          action: 'publish',
          id: 'c36-unrelated',
          expectedRevision: 1,
          communityPostIds: [grpAdd.postId],
          communityPostRevisions: {[grpAdd.postId]: 1},
          entry: {
            id: 'c36-unrelated',
            slug: 'c36-unrelated',
            term: 'c36-unrelated',
            definition: 'Attempted overwrite.',
            categories: ['Riding'],
            contextual: false,
          },
        },
      }),
      {code: 'failed-precondition'},
  );

  // Detach -> publish directly resets both public post and owner activity to open + linkedEntryId null.
  const detachClos = await community(req('u_detachclos', 'Detach Closure Author', {
    action: 'create_post',
    operationId: op('u_detachclos'),
    kind: 'definition',
    targetScope: 'meaning',
    meaningId: 'c36-unrelated',
    definition: 'Temporary definition before direct detach publish.',
  }));
  await edit({
    auth: adminToken,
    data: {
      action: 'save',
      id: 'c36-unrelated',
      expectedRevision: 1,
      communityPostIds: [detachClos.postId],
      communityPostRevisions: {[detachClos.postId]: 1},
      entry: {
        id: 'c36-unrelated',
        slug: 'c36-unrelated',
        term: 'c36-unrelated',
        definition: 'Saved with temporary link.',
        categories: ['Riding'],
        contextual: false,
      },
    },
  });
  await edit({
    auth: adminToken,
    data: {
      action: 'publish',
      id: 'c36-unrelated',
      expectedRevision: 2,
      communityPostIds: [],
      communityPostRevisions: {},
      entry: {
        id: 'c36-unrelated',
        slug: 'c36-unrelated',
        term: 'c36-unrelated',
        definition: 'Published without link.',
        categories: ['Riding'],
        contextual: false,
      },
    },
  });
  const detachPostAfter = (await db.collection('DictionaryCommunityPosts').doc(detachClos.postId).get()).data();
  const detachActAfter = (await db.collection('DictionaryMemberActivity').doc('u_detachclos').collection('Items').doc(`post_${detachClos.postId}`).get()).data();
  assert.equal(detachPostAfter.reviewStatus, 'open');
  assert.equal(detachPostAfter.linkedEntryId, null);
  assert.equal(detachActAfter.reviewStatus, 'open');
  assert.equal(detachActAfter.linkedEntryId, null);

  // recompute_community_summaries preserves live paused enabled=false while finishing summary recomputes.
  await db.collection('DictionaryConfig').doc('community').set({
    schemaVersion: 1,
    enabled: false,
    minPrimaryVotes: 5,
    rankingConfigVersion: 9,
  });
  const recRes = await moderate({
    auth: adminToken,
    data: {action: 'recompute_community_summaries'},
  });
  assert.equal(recRes.enabled, false);
  assert.equal(recRes.rankingConfigVersion, 9);
  assert.equal((await db.collection('DictionaryConfig').doc('community').get()).data().enabled, false);
});

test('Real Firestore Emulator editorial re-review: feedback-only save preserves old revision and direct Mark-rev-reviewed publish succeeds', async () => {
  const community = dictionaryCommunityHandler(db);
  const moderate = moderateDictionaryCommunityHandler(db);
  const edit = editDictionary(db);
  const adminToken = {uid: 'admin_rerev', token: {admin: true, email_verified: true, name: 'Matt'}};

  await moderate({
    auth: adminToken,
    data: {action: 'set_community_config', enabled: true, minPrimaryVotes: 5},
  });

  for (const id of ['rerev-save-only', 'rerev-direct-pub']) {
    await db.collection('DictionaryEntries').doc(id).set({
      id,
      slug: id,
      term: id,
      definition: `Baseline wording for ${id}.`,
      categories: ['Riding'],
      contextual: false,
      status: 'published',
      revision: 1,
    });
    const created = await community(req(`u_${id}`, 'Rerev Member', {
      action: 'create_post',
      operationId: op(`u_${id}`),
      kind: 'definition',
      targetScope: 'meaning',
      meaningId: id,
      definition: `Initial wording for ${id}.`,
      creditConsent: true,
    }));
    await edit({
      auth: adminToken,
      data: {
        action: 'save',
        id,
        expectedRevision: 1,
        communityPostIds: [created.postId],
        communityPostRevisions: {[created.postId]: 1},
        incorporationNote: 'Initial saved note.',
        entry: {
          id,
          slug: id,
          term: id,
          definition: `Reviewed wording for ${id}.`,
          categories: ['Riding'],
          contextual: false,
        },
      },
    });
    await community(req(`u_${id}`, 'Rerev Member', {
      action: 'edit_post',
      postId: created.postId,
      expectedContentRevision: 1,
      definition: `Updated wording v2 for ${id}.`,
    }));

    if (id === 'rerev-save-only') {
      // Editing feedback while still passing old reviewed rev 1 preserves rev 1 without silently accepting v2.
      await edit({
        auth: adminToken,
        data: {
          action: 'save',
          id,
          expectedRevision: 2,
          communityPostIds: [created.postId],
          communityPostRevisions: {[created.postId]: 1},
          incorporationNote: '',
          entry: {
            id,
            slug: id,
            term: id,
            definition: `Reviewed wording for ${id}.`,
            categories: ['Riding'],
            contextual: false,
          },
        },
      });
      const draftSnap = (await db.collection('DictionaryDrafts').doc(id).get()).data();
      assert.equal(draftSnap.communityPostRevisions[created.postId], 1);
      assert.equal(draftSnap.incorporationNote, null);
      // Stale publish remains blocked at rev 1.
      await assert.rejects(
          () => edit({
            auth: adminToken,
            data: {
              action: 'publish',
              id,
              expectedRevision: 3,
              communityPostIds: [created.postId],
              communityPostRevisions: {[created.postId]: 1},
              entry: {
                id,
                slug: id,
                term: id,
                definition: `Reviewed wording for ${id}.`,
                categories: ['Riding'],
                contextual: false,
              },
            },
          }),
          {code: 'aborted'},
      );
    } else {
      // Direct publish after explicitly reviewing rev 2 succeeds without an extra save round-trip.
      await edit({
        auth: adminToken,
        data: {
          action: 'publish',
          id,
          expectedRevision: 2,
          communityPostIds: [created.postId],
          communityPostRevisions: {[created.postId]: 2},
          incorporationNote: '',
          entry: {
            id,
            slug: id,
            term: id,
            definition: `Adopted v2 wording for ${id}.`,
            categories: ['Riding'],
            contextual: false,
          },
        },
      });
      const postAfter = (await db.collection('DictionaryCommunityPosts').doc(created.postId).get()).data();
      assert.equal(postAfter.reviewStatus, 'incorporated');
      assert.equal(postAfter.incorporatedRevision, 3);
    }
  }
});
