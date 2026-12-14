'use strict';

const {readFileSync} = require('node:fs');
const {join} = require('node:path');
const {before, after, test} = require('node:test');
const assert = require('node:assert/strict');
const {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
  doc,
  collection,
  getDoc,
  getDocs,
  setDoc,
  updateDoc,
  deleteDoc,
} = require('./rules_test_harness.cjs');

let env;

const memberClaims = (uid) => ({email: `${uid}@example.com`, email_verified: true});
const authed = (uid, extra = {}) =>
  env.authenticatedContext(uid, {...memberClaims(uid), ...extra}).firestore();
const guest = () => env.unauthenticatedContext().firestore();

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-dictionary-community-rules',
    firestore: {rules: readFileSync(join(__dirname, 'firestore.rules'), 'utf8')},
  });
  await env.withSecurityRulesDisabled(async ({firestore}) => {
    const db = firestore();
    await setDoc(doc(db, 'DictionaryPublic/groups'), {
      schemaVersion: 1,
      manifestVersion: 1,
      minCatalogueVersion: 1,
      groups: [],
    });
    await setDoc(doc(db, 'DictionaryConfig/community'), {
      schemaVersion: 1,
      enabled: false,
      minPrimaryVotes: 5,
    });
    await setDoc(doc(db, 'DictionaryConfig/internal'), {secret: true});
    await setDoc(doc(db, 'DictionaryCommunitySummary/half-halt'), {
      schemaVersion: 1,
      meaningId: 'half-halt',
      summaryRevision: 1,
      activePrimaryPostId: 'cp_visible',
      activePrimaryPostRevision: 1,
      activePrimaryHelpfulCount: 5,
    });
    await setDoc(doc(db, 'DictionaryCommunityPosts/cp_visible'), {
      postId: 'cp_visible',
      meaningId: 'half-halt',
      kind: 'definition',
      visibility: 'visible',
      definition: 'A brief rebalancing cue.',
    });
    await setDoc(doc(db, 'DictionaryCommunityPosts/cp_visible/Replies/cr_visible'), {
      replyId: 'cr_visible',
      postId: 'cp_visible',
      visibility: 'visible',
      body: 'Helpful explanation!',
    });
    await setDoc(doc(db, 'DictionaryCommunityPosts/cp_visible/Replies/cr_hidden'), {
      replyId: 'cr_hidden',
      postId: 'cp_visible',
      visibility: 'hidden',
      body: 'Hidden reply',
    });
    await setDoc(doc(db, 'DictionaryCommunityPosts/cp_hidden'), {
      postId: 'cp_hidden',
      meaningId: 'half-halt',
      kind: 'definition',
      visibility: 'hidden',
      definition: 'Hidden text',
    });
    await setDoc(doc(db, 'DictionaryCommunityPosts/cp_hidden/Replies/cr_under_hidden'), {
      replyId: 'cr_under_hidden',
      postId: 'cp_hidden',
      visibility: 'visible',
      body: 'Reply under hidden parent must stay protected',
    });
    await setDoc(doc(db, 'DictionaryCommunityPosts/cp_removed'), {
      postId: 'cp_removed',
      meaningId: 'half-halt',
      kind: 'definition',
      visibility: 'removed',
      definition: '',
    });
    await setDoc(doc(db, 'DictionaryCommunityPosts/cp_removed/Replies/cr_under_removed'), {
      replyId: 'cr_under_removed',
      postId: 'cp_removed',
      visibility: 'visible',
      body: 'Reply under withdrawn parent must stay protected',
    });
    await setDoc(doc(db, 'DictionaryCommunityMeta/post_cp_visible'), {
      authorUid: 'author1',
    });
    await setDoc(doc(db, 'DictionaryCommunityVotes/post_cp_visible_voter1'), {
      voterUid: 'voter1',
      active: true,
    });
    await setDoc(doc(db, 'DictionaryMemberActivity/author1/Items/post_cp_visible'), {
      role: 'author',
      targetId: 'cp_visible',
    });
    await setDoc(doc(db, 'DictionaryReports/rep_1'), {
      reporterUid: 'voter1',
      reason: 'spam',
      status: 'open',
      contentSnapshot: {body: 'Hidden evidence snapshot'},
    });
    await setDoc(doc(db, 'DictionaryReports/rep_1/History/h1'), {
      event: 'created',
      status: 'open',
    });
    await setDoc(doc(db, 'DictionaryGroupsRegistry/state'), {
      manifestVersion: 1,
      groupsById: {},
    });
    await setDoc(doc(db, 'DictionaryModerationEvents/ev_1'), {
      type: 'hide_post',
    });
    await setDoc(doc(db, 'DictionaryContributorModeration/u1'), {
      suspended: true,
    });
    await setDoc(doc(db, 'DictionaryContributorModeration/u1/AuditEvents/e1'), {
      action: 'suspend',
    });
    await setDoc(doc(db, 'DictionaryDrafts/half-halt'), {
      id: 'half-halt',
      status: 'draft',
    });
    await setDoc(doc(db, 'DictionaryDrafts/half-halt/Revisions/1'), {
      revision: 1,
    });
    await setDoc(doc(db, 'DictionarySuggestions/legacy1'), {
      contributorUid: 'author1',
      status: 'submitted',
    });
    await setDoc(doc(db, 'DictionaryGroupsHistory/1'), {
      manifestVersion: 1,
    });
  });
});

after(async () => env?.cleanup());

test('public reads allow groups, community config, summary, visible posts, and replies under visible parents only', async () => {
  for (const db of [guest(), authed('member1')]) {
    await assertSucceeds(getDoc(doc(db, 'DictionaryPublic/groups')));
    await assertSucceeds(getDoc(doc(db, 'DictionaryConfig/community')));
    await assertFails(getDoc(doc(db, 'DictionaryConfig/internal')));
    await assertSucceeds(getDoc(doc(db, 'DictionaryCommunitySummary/half-halt')));
    await assertSucceeds(getDoc(doc(db, 'DictionaryCommunityPosts/cp_visible')));
    await assertSucceeds(getDoc(doc(db, 'DictionaryCommunityPosts/cp_visible/Replies/cr_visible')));

    // Hidden/removed posts AND replies under hidden/removed parents are denied.
    await assertFails(getDoc(doc(db, 'DictionaryCommunityPosts/cp_visible/Replies/cr_hidden')));
    await assertFails(getDoc(doc(db, 'DictionaryCommunityPosts/cp_hidden')));
    await assertFails(getDoc(doc(db, 'DictionaryCommunityPosts/cp_hidden/Replies/cr_under_hidden')));
    await assertFails(getDoc(doc(db, 'DictionaryCommunityPosts/cp_removed')));
    await assertFails(getDoc(doc(db, 'DictionaryCommunityPosts/cp_removed/Replies/cr_under_removed')));
  }
});

test('all client writes to community collections are denied for every role including moderator and admin', async () => {
  const roles = [
    guest(),
    authed('member1'),
    authed('mod1', {moderator: true}),
    authed('admin1', {admin: true}),
  ];
  for (const db of roles) {
    await assertFails(setDoc(doc(db, 'DictionaryPublic/groups'), {manifestVersion: 99}));
    await assertFails(setDoc(doc(db, 'DictionaryConfig/community'), {enabled: true}));
    await assertFails(setDoc(doc(db, 'DictionaryCommunitySummary/half-halt'), {activePrimaryPostId: null}));
    await assertFails(setDoc(doc(db, 'DictionaryCommunityPosts/spoof'), {visibility: 'visible'}));
    await assertFails(updateDoc(doc(db, 'DictionaryCommunityPosts/cp_visible'), {helpfulCount: 999}));
    await assertFails(deleteDoc(doc(db, 'DictionaryCommunityPosts/cp_visible')));
    await assertFails(setDoc(doc(db, 'DictionaryCommunityPosts/cp_visible/Replies/r2'), {visibility: 'visible'}));
    await assertFails(setDoc(doc(db, 'DictionaryCommunityVotes/v_spoof'), {active: true}));
    await assertFails(setDoc(doc(db, 'DictionaryReports/r_spoof'), {reason: 'spam'}));
    await assertFails(setDoc(doc(db, 'DictionaryMemberActivity/member1/Items/i1'), {role: 'author'}));
  }
});

test('strict privacy: Meta & Votes denied to all; MemberActivity owner-only; Moderator scoped away from Drafts/Revisions/Legacy', async () => {
  const author = authed('author1');
  const other = authed('other1');
  const unverifiedAuthor = authed('author1', {email_verified: false});
  const mod = authed('mod1', {moderator: true});
  const admin = authed('admin1', {admin: true});

  // Meta & Votes are strictly server-only (even admin cannot read directly).
  for (const db of [guest(), author, mod, admin]) {
    await assertFails(getDoc(doc(db, 'DictionaryCommunityMeta/post_cp_visible')));
    await assertFails(getDoc(doc(db, 'DictionaryCommunityVotes/post_cp_visible_voter1')));
  }

  // MemberActivity is strictly verified-owner-only (not even admin).
  await assertSucceeds(getDoc(doc(author, 'DictionaryMemberActivity/author1/Items/post_cp_visible')));
  await assertSucceeds(getDocs(collection(author, 'DictionaryMemberActivity/author1/Items')));
  for (const db of [guest(), unverifiedAuthor, other, mod, admin]) {
    await assertFails(getDoc(doc(db, 'DictionaryMemberActivity/author1/Items/post_cp_visible')));
  }

  // Moderator CAN read hidden posts/replies, reports, moderation events, and contributor suspensions...
  await assertSucceeds(getDoc(doc(mod, 'DictionaryCommunityPosts/cp_hidden')));
  await assertSucceeds(getDoc(doc(mod, 'DictionaryCommunityPosts/cp_hidden/Replies/cr_under_hidden')));
  await assertSucceeds(getDoc(doc(mod, 'DictionaryReports/rep_1')));
  await assertSucceeds(getDoc(doc(mod, 'DictionaryReports/rep_1/History/h1')));
  await assertSucceeds(getDoc(doc(mod, 'DictionaryModerationEvents/ev_1')));
  await assertSucceeds(getDoc(doc(mod, 'DictionaryContributorModeration/u1')));
  await assertSucceeds(getDoc(doc(mod, 'DictionaryContributorModeration/u1/AuditEvents/e1')));

  // ...but Moderator is DENIED private editorial drafts, revisions, legacy suggestions, group history & registry!
  await assertFails(getDoc(doc(mod, 'DictionaryDrafts/half-halt')));
  await assertFails(getDoc(doc(mod, 'DictionaryDrafts/half-halt/Revisions/1')));
  await assertFails(getDoc(doc(mod, 'DictionarySuggestions/legacy1')));
  await assertFails(getDoc(doc(mod, 'DictionaryGroupsHistory/1')));
  await assertFails(getDoc(doc(mod, 'DictionaryGroupsRegistry/state')));

  // Ordinary users/guests cannot read reports, report history, or moderation logs.
  for (const db of [guest(), other]) {
    await assertFails(getDoc(doc(db, 'DictionaryReports/rep_1')));
    await assertFails(getDoc(doc(db, 'DictionaryReports/rep_1/History/h1')));
    await assertFails(getDoc(doc(db, 'DictionaryModerationEvents/ev_1')));
    await assertFails(getDoc(doc(db, 'DictionaryContributorModeration/u1')));
    await assertFails(getDoc(doc(db, 'DictionaryGroupsRegistry/state')));
  }

  // Admin retains full editorial access.
  await assertSucceeds(getDoc(doc(admin, 'DictionaryDrafts/half-halt')));
  await assertSucceeds(getDoc(doc(admin, 'DictionaryDrafts/half-halt/Revisions/1')));
  await assertSucceeds(getDoc(doc(admin, 'DictionarySuggestions/legacy1')));
  await assertSucceeds(getDoc(doc(admin, 'DictionaryGroupsHistory/1')));
  await assertSucceeds(getDoc(doc(admin, 'DictionaryGroupsRegistry/state')));
  assert.ok(true);
});
