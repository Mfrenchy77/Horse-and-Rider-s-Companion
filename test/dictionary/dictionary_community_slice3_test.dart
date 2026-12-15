// ignore_for_file: lines_longer_than_80_chars

import 'dart:async';

import 'package:authentication_repository/authentication_repository.dart';
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_admin_page.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_models.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_moderator_page.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_my_contributions_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_page.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_term_requests_dialog.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';

import '../support/app_test_harness.dart';

class _DelayedSuggestionsStore extends InMemoryDictionaryStore {
  _DelayedSuggestionsStore({
    required super.publishedEntries,
    super.suggestions,
  });

  Completer<List<Map<String, dynamic>>>? uidAPending;

  @override
  Future<List<Map<String, dynamic>>> loadMySuggestions(
    String contributorUid, {
    int limit = 50,
  }) {
    if (contributorUid == 'uid-a' && uidAPending != null) {
      return uidAPending!.future;
    }
    return super.loadMySuggestions(contributorUid, limit: limit);
  }
}

class _FailingRepliesCommunityStore extends InMemoryDictionaryCommunityStore {
  _FailingRepliesCommunityStore({super.posts});

  bool failNextRepliesLoad = true;

  @override
  Future<DictionaryCommunityRepliesPage> loadRepliesPage(
    String postId, {
    int pageSize = 25,
    Object? cursor,
  }) async {
    if (failNextRepliesLoad) {
      failNextRepliesLoad = false;
      throw StateError('Temporary replies fetch failure');
    }
    return super.loadRepliesPage(postId, pageSize: pageSize, cursor: cursor);
  }
}

List<DictionaryEntry> _entries() => [
  DictionaryEntry({
    'id': 'half-halt',
    'slug': 'half-halt',
    'term': 'Half-Halt',
    'definition': 'A brief rebalancing cue before a transition.',
    'categories': ['Riding'],
    'contextual': true,
    'status': 'published',
    'revision': 2,
  }),
  DictionaryEntry({
    'id': 'pace-speed',
    'slug': 'pace-speed',
    'term': 'Pace (Speed)',
    'definition': 'Rate of travel over ground.',
    'categories': ['Riding'],
    'status': 'published',
    'revision': 1,
  }),
  DictionaryEntry({
    'id': 'pace-gait',
    'slug': 'pace-gait',
    'term': 'Pace (Gait)',
    'definition': 'Two-beat lateral gait.',
    'categories': ['Gaits'],
    'status': 'published',
    'revision': 1,
  }),
];

void _signIn(
  AppTestHarness harness, {
  required String uid,
  required String name,
  bool isModerator = false,
  bool isAdmin = false,
}) {
  harness.cubit.emit(
    harness.cubit.state.copyWith(
      isGuest: false,
      usersProfile: RiderProfile(
        id: uid,
        email: '$uid@example.com',
        name: name,
      ),
      user: User(
        id: uid,
        email: '$uid@example.com',
        name: name,
        isGuest: false,
        emailVerified: true,
        isModerator: isModerator,
        isAdmin: isAdmin,
      ),
    ),
  );
}

Widget _wrap(AppTestHarness harness, Widget child) => BlocProvider<AppCubit>.value(
  value: harness.cubit,
  child: MaterialApp(theme: mainThemeDark, home: child),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppTestHarness harness;
  late InMemoryDictionaryStore dictStore;
  late DictionaryRepository dictRepo;

  setUp(() async {
    DictionaryRepository.invalidateCache();
    harness = await AppTestHarness.create();
    dictStore = InMemoryDictionaryStore(publishedEntries: _entries());
    dictRepo = DictionaryRepository(store: dictStore);
  });

  tearDown(() => harness.close());

  testWidgets(
    'Slice 3: Non-admin moderator blocked on DictionaryAdminPage; Admin controls config, Safety Pin, outcomes, atomic incorporate & Word Groups',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      const candidate = DictionaryCommunityPost(
        postId: 'cp_cand',
        targetScope: 'meaning',
        meaningId: 'half-halt',
        conversationKey: 'meaning:half-halt',
        kind: 'definition',
        definition: 'Clearer seat-and-rein half-halt phrasing.',
        authorDisplayName: 'Sam Trainer',
        creditConsent: true,
        helpfulCount: 6,
        contentLocked: true,
        contentRevision: 2,
        createdAtMs: 1000,
      );
      final commStore = InMemoryDictionaryCommunityStore(
        posts: [candidate],
        postAuthorsByPostId: {'cp_cand': 'uid-sam'},
        summaries: {
          'half-halt': const DictionaryCommunitySummary(
            meaningId: 'half-halt',
            summaryRevision: 1,
            activePrimaryPostId: 'cp_cand',
            activePrimaryPostRevision: 2,
            activePrimaryHelpfulCount: 6,
          ),
        },
        wordGroupsManifest: const DictionaryWordGroupsManifest(
          schemaVersion: kDictionaryWordGroupsSchemaVersion,
          manifestVersion: 3,
          minCatalogueVersion: 50,
          groups: [
            DictionaryWordGroup(
              groupId: 'grp_pace',
              slug: 'pace',
              headword: 'Pace',
              lookupKeys: ['pace'],
              senses: [
                DictionarySenseSpec(
                  entryId: 'pace-speed',
                  label: 'Speed',
                  order: 1,
                ),
                DictionarySenseSpec(
                  entryId: 'pace-gait',
                  label: 'Gait',
                  order: 2,
                ),
              ],
            ),
          ],
        ),
      );

      // 1. Non-admin moderator is blocked on DictionaryAdminPage.
      _signIn(harness, uid: 'uid-mod', name: 'Sarah Mod', isModerator: true);
      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryAdminPage(repository: dictRepo, communityStore: commStore),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Administrator access required.'), findsOneWidget);

      // 2. Sign in as verified Admin -> open Community & Safety Pin controls.
      _signIn(harness, uid: 'uid-admin', name: 'Matt French', isAdmin: true);
      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryAdminPage(repository: dictRepo, communityStore: commStore),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('dictionaryAdminCommunityControlsButton')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('dictionaryAdminCommunityDialog')),
        findsOneWidget,
      );

      // 2a. Launch & Threshold settings: raise minPrimaryVotes to 7 -> rankingConfigVersion bumps to 2!
      await tester.enterText(
        find.byKey(const Key('adminCommMinVotesField')),
        '7',
      );
      await tester.tap(find.byKey(const Key('adminCommSaveConfigButton')));
      await tester.pumpAndSettle();
      expect(find.textContaining('ranking v2'), findsOneWidget);

      // 2b. Safety Pin: pin baseline -> pin_post -> auto!
      await tester.tap(find.byKey(const Key('adminCommTab_pin')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('adminPinPublicReasonField')),
        'Needs safety review.',
      );
      await tester.tap(find.byKey(const Key('adminPinBaselineButton')));
      await tester.pumpAndSettle();
      expect(
        (await commStore.loadSummary('half-halt'))?.primaryOverride.mode,
        'pin_baseline',
      );

      await tester.tap(find.byKey(const Key('adminPinPostBtn_cp_cand')));
      await tester.pumpAndSettle();
      expect(
        (await commStore.loadSummary('half-halt'))?.activePrimaryPostId,
        'cp_cand',
      );

      await tester.tap(find.byKey(const Key('adminPinAutoButton')));
      await tester.pumpAndSettle();
      expect(
        (await commStore.loadSummary('half-halt'))?.primaryOverride.mode,
        'auto',
      );

      // 2c. Editorial Outcomes & Draft & Incorporate!
      await tester.tap(find.byKey(const Key('adminCommTab_incorporate')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('adminOutcomeNote_cp_cand')),
        'Queueing wording clarification for review.',
      );
      await tester.tap(find.byKey(const Key('adminOutcomeUnderReview_cp_cand')));
      await tester.pumpAndSettle();
      expect(
        (await commStore.loadPosts(meaningIds: ['half-halt']))
            .items
            .single
            .reviewStatus,
        'under_review',
      );

      // Launch Draft & Incorporate -> opens _EntryEditor with creditConsent banner + apply wording + publishes communityPostIds & note!
      await tester.tap(find.byKey(const Key('adminIncorporatePostBtn_cp_cand')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('adminEditorLinkedCommunityBanner')),
        findsOneWidget,
      );
      expect(find.textContaining('Public credit consented'), findsOneWidget);

      final applyBtn = find.byKey(const Key('adminApplyCommunityProposal_cp_cand'));
      await tester.ensureVisible(applyBtn);
      await tester.tap(applyBtn);
      await tester.pumpAndSettle();

      final publishBtn = find.byKey(const Key('dictionaryPublishButton'));
      await tester.ensureVisible(publishBtn);
      await tester.pumpAndSettle();
      await tester.tap(publishBtn);
      await tester.pumpAndSettle();
      expect(
        dictStore.executedActions.any(
          (call) =>
              call.$1 == 'editDictionary' &&
              call.$2['action'] == 'publish' &&
              ((call.$2['communityPostIds'] as List?)?.contains('cp_cand') ??
                  false) &&
              call.$2['incorporationNote'] == 'Queueing wording clarification for review.',
        ),
        isTrue,
      );

      // 3. Word Groups (G2) publisher UI increments manifestVersion cleanly!
      await tester.tap(
        find.byKey(const Key('dictionaryAdminWordGroupsButton')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('dictionaryAdminWordGroupsDialog')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('adminEditGroupBtn_grp_pace')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('groupFormHeadwordField')),
        'Pace & Speed',
      );
      await tester.tap(find.byKey(const Key('groupFormSaveButton')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('adminPublishWordGroupsButton')));
      await tester.pumpAndSettle();
      expect(commStore.wordGroupsManifest?.manifestVersion, 4);
      expect(commStore.wordGroupsManifest?.groups.single.headword, 'Pace & Speed');
    },
  );

  testWidgets(
    'C1 & C5: My Contributions isolates delayed A->B loads, shows Rev badge + View entry link, and supports reply withdrawal',
    (tester) async {
      final delayedStore = _DelayedSuggestionsStore(
        publishedEntries: _entries(),
        suggestions: const [
          {
            'id': 'priv_b',
            'term': 'Account B Private Term',
            'kind': 'correction',
            'proposal': 'Only Account B should see this.',
            'status': 'submitted',
            'contributorUid': 'uid-b',
          },
        ],
      )..uidAPending = Completer<List<Map<String, dynamic>>>();
      final delayedRepo = DictionaryRepository(store: delayedStore);

      const commStoreInitial = [
        DictionaryCommunityPost(
          postId: 'cp_b_inc',
          targetScope: 'meaning',
          meaningId: 'half-halt',
          conversationKey: 'meaning:half-halt',
          kind: 'definition',
          definition: 'Accepted half-halt phrasing.',
          authorDisplayName: 'Rider B',
          reviewStatus: 'incorporated',
          linkedEntryId: 'half-halt',
          incorporatedRevision: 4,
          createdAtMs: 1000,
        ),
      ];
      final commStore = InMemoryDictionaryCommunityStore(
        posts: commStoreInitial,
        postAuthorsByPostId: const {'cp_b_inc': 'uid-b'},
        repliesByPostId: const {
          'cp_b_inc': [
            DictionaryCommunityReply(
              replyId: 'rep_b_1',
              postId: 'cp_b_inc',
              body: 'Barn follow-up reply.',
              authorDisplayName: 'Rider B',
              createdAtMs: 1500,
            ),
          ],
        },
        replyAuthorsByReplyId: const {'rep_b_1': 'uid-b'},
      );

      String? openedTarget;
      _signIn(harness, uid: 'uid-a', name: 'Rider A');
      await tester.pumpWidget(
        _wrap(
          harness,
          Builder(
            builder: (context) => Scaffold(
              body: DictionaryMyContributionsDialog(
                repository: delayedRepo,
                communityStore: commStore,
                onOpenEntry: (t) => openedTarget = t,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      // Switch to Account B while Account A's suggestion request is still in flight.
      commStore.activeUid = 'uid-b';
      _signIn(harness, uid: 'uid-b', name: 'Rider B');
      await tester.pumpAndSettle();

      // Complete stale Account A request AFTER B has already loaded.
      delayedStore.uidAPending!.complete([
        {
          'id': 'priv_a',
          'term': 'Account A Secret Suggestion',
          'proposal': 'Must never leak to B.',
          'status': 'submitted',
        },
      ]);
      await tester.pumpAndSettle();

      expect(find.text('Account A Secret Suggestion'), findsNothing);
      expect(find.text('Account B Private Term'), findsOneWidget);
      expect(find.text('Rev 4'), findsOneWidget);
      expect(
        find.byKey(const Key('myContributionOpenEntry_post_cp_b_inc')),
        findsOneWidget,
      );

      // Reply withdrawal works for own reply.
      await tester.ensureVisible(
        find.byKey(const Key('myContributionWithdraw_reply_cp_b_inc_rep_b_1')),
      );
      await tester.tap(
        find.byKey(const Key('myContributionWithdraw_reply_cp_b_inc_rep_b_1')),
      );
      await tester.pumpAndSettle();
      final remainingReplies = await commStore.loadRepliesPage('cp_b_inc');
      expect(remainingReplies.items, isEmpty);

      // Open Dictionary entry link navigates to linked entry.
      await tester.ensureVisible(
        find.byKey(const Key('myContributionOpenEntry_post_cp_b_inc')),
      );
      await tester.tap(
        find.byKey(const Key('myContributionOpenEntry_post_cp_b_inc')),
      );
      await tester.pumpAndSettle();
      expect(openedTarget, 'half-halt');
    },
  );

  testWidgets(
    'C2 & Part 2: Open discussion & Term Requests invalidate on external hide, surface reply errors + Retry, and allow Report when disabled',
    (tester) async {
      const termReq = DictionaryCommunityPost(
        postId: 'cp_req_1',
        targetScope: 'new_term',
        proposedTerm: 'Cavalletti',
        conversationKey: 'new_term:cavalletti',
        kind: 'new_term',
        definition: 'Low raised poles for rhythm work.',
        authorDisplayName: 'Other Rider',
        createdAtMs: 1000,
      );
      final failingStore = _FailingRepliesCommunityStore(posts: [termReq]);
      _signIn(harness, uid: 'uid-viewer', name: 'Viewer');

      // 1. Term Requests dialog live invalidates hidden term requests.
      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryTermRequestsDialog(
            communityStore: failingStore,
            config: const DictionaryCommunityConfig(enabled: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('termReqCard_cp_req_1')), findsOneWidget);

      // Expand replies -> triggers simulated reply fetch failure -> Retry recovers!
      await tester.tap(find.byKey(const Key('termReqRepliesBtn_cp_req_1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('termReqReplyError_cp_req_1')), findsOneWidget);
      await tester.tap(find.byKey(const Key('termReqRetryRepliesBtn_cp_req_1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('termReqReplyError_cp_req_1')), findsNothing);

      // Moderator hides Term Request externally -> dialog updates live.
      await failingStore.hidePost(postId: 'cp_req_1', reason: 'Off-topic');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('termReqCard_cp_req_1')), findsNothing);

      // 2. DictionaryPage with community disabled STILL keeps Report on visible posts!
      const visiblePost = DictionaryCommunityPost(
        postId: 'cp_disabled_report',
        targetScope: 'meaning',
        meaningId: 'half-halt',
        conversationKey: 'meaning:half-halt',
        kind: 'note',
        body: 'Legacy visible note after kill switch.',
        authorDisplayName: 'Poster',
        createdAtMs: 1000,
      );
      final disabledStore = InMemoryDictionaryCommunityStore(
        config: const DictionaryCommunityConfig(),
        posts: [visiblePost],
        postAuthorsByPostId: const {'cp_disabled_report': 'uid-poster'},
      );
      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryPage(
            slug: 'half-halt',
            repository: dictRepo,
            communityStore: disabledStore,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final toggle = find.byKey(const Key('dictionaryCommunityCollapseToggle'));
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('communityReportPostBtn_cp_disabled_report')),
        findsOneWidget,
      );

      // 3. Newly submitted reply immediately shows Withdraw (own reply) rather than Report.
      const openPost = DictionaryCommunityPost(
        postId: 'cp_open_reply',
        targetScope: 'meaning',
        meaningId: 'half-halt',
        conversationKey: 'meaning:half-halt',
        kind: 'note',
        body: 'Post for immediate reply withdrawal test.',
        authorDisplayName: 'Poster',
        createdAtMs: 1200,
      );
      final openStore = InMemoryDictionaryCommunityStore(
        posts: const [openPost],
        postAuthorsByPostId: const {'cp_open_reply': 'uid-poster'},
        activeUid: 'uid-viewer',
        activeDisplayName: 'Viewer',
      );
      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryPage(
            key: const ValueKey('open_reply_page'),
            slug: 'half-halt',
            repository: dictRepo,
            communityStore: openStore,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final toggle2 = find.byKey(const Key('dictionaryCommunityCollapseToggle'));
      await tester.ensureVisible(toggle2);
      await tester.tap(toggle2);
      await tester.pumpAndSettle();
      final repliesBtn = find.byKey(
        const Key('communityRepliesBtn_cp_open_reply'),
      );
      await tester.ensureVisible(repliesBtn);
      await tester.tap(repliesBtn);
      await tester.pumpAndSettle();
      final replyInput = find.byKey(
        const Key('communityReplyInput_cp_open_reply'),
      );
      await tester.ensureVisible(replyInput);
      await tester.enterText(replyInput, 'Fresh own reply.');
      final replySubmit = find.byKey(
        const Key('communityReplySubmit_cp_open_reply'),
      );
      await tester.ensureVisible(replySubmit);
      await tester.tap(replySubmit);
      await tester.pumpAndSettle();
      final repliesAfter = await openStore.loadRepliesPage('cp_open_reply');
      expect(
        find.byKey(Key('communityWithdrawReplyBtn_${repliesAfter.items.single.replyId}')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'C4 & C5: Unedited baseline blocked, working draft preserved on reopen, Detach clears link without losing edits, additional_meaning uses distinct ID, Mark duplicate picks target',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      const postDef = DictionaryCommunityPost(
        postId: 'cp_edit_def',
        targetScope: 'meaning',
        meaningId: 'half-halt',
        conversationKey: 'meaning:half-halt',
        kind: 'definition',
        definition: 'Clearer community wording for half-halt.',
        authorDisplayName: 'Rider A',
        contentRevision: 2,
        creditConsent: true,
      );
      const postAddMeaning = DictionaryCommunityPost(
        postId: 'cp_add_sense',
        targetScope: 'meaning',
        meaningId: 'pace-speed',
        conversationKey: 'meaning:pace-speed',
        kind: 'additional_meaning',
        definition: 'Controlled rhythm in working equitation obstacles.',
        authorDisplayName: 'Rider B',
        createdAtMs: 2000,
      );
      final commStore = InMemoryDictionaryCommunityStore(
        posts: [postDef, postAddMeaning],
      );

      // Save a pre-existing working draft on half-halt BEFORE opening Draft & Incorporate.
      await dictRepo.call('editDictionary', {
        'action': 'save_draft',
        'id': 'half-halt',
        'entry': {
          'id': 'half-halt',
          'slug': 'half-halt',
          'term': 'Half-Halt',
          'definition': 'Admin working draft wording.',
          'categories': ['Riding'],
          'contextual': true,
        },
        'expectedRevision': 0,
      });

      _signIn(harness, uid: 'uid-admin', name: 'Admin', isAdmin: true);
      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryAdminPage(repository: dictRepo, communityStore: commStore),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('dictionaryAdminCommunityControlsButton')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('adminCommTab_incorporate')));
      await tester.pumpAndSettle();

      // Open Mark duplicate target picker on cp_edit_def -> confirm -> marks duplicate cleanly.
      await tester.enterText(
        find.byKey(const Key('adminOutcomeNote_cp_edit_def')),
        'Covered under main Half-Halt entry.',
      );
      await tester.tap(
        find.byKey(const Key('adminOutcomeDuplicate_cp_edit_def')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('adminDuplicateTargetDialog')), findsOneWidget);
      await tester.tap(find.byKey(const Key('duplicateConfirmButton')));
      await tester.pumpAndSettle();
      expect(
        (await commStore.loadPostById('cp_edit_def'))?.reviewStatus,
        'duplicate',
      );

      // Launch Draft & Incorporate on cp_edit_def -> existing working draft is NOT overwritten!
      await tester.tap(
        find.byKey(const Key('adminIncorporatePostBtn_cp_edit_def')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Admin working draft wording.'), findsOneWidget);

      // Detach post -> clears banner and preserves draft wording.
      await tester.tap(
        find.byKey(const Key('adminDetachCommunityPost_cp_edit_def')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('adminEditorLinkedCommunityBanner')),
        findsNothing,
      );
      expect(find.text('Admin working draft wording.'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Launch additional_meaning -> creates distinct new ID rather than pace-speed!
      await tester.tap(
        find.byKey(const Key('dictionaryAdminCommunityControlsButton')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('adminCommTab_incorporate')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('adminCommMeaningDropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pace (Speed) (pace-speed)').last);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('adminIncorporatePostBtn_cp_add_sense')),
      );
      await tester.pumpAndSettle();

      final saveDraftBtn = find.byKey(const Key('dictionarySaveDraftButton'));
      await tester.ensureVisible(saveDraftBtn);
      await tester.tap(saveDraftBtn);
      await tester.pumpAndSettle();
      final addDraftCall = dictStore.executedActions.lastWhere(
        (c) => c.$1 == 'editDictionary' && c.$2['action'] == 'save_draft',
      );
      expect(addDraftCall.$2['id'], isNot('pace-speed'));
    },
  );

  testWidgets(
    'Part 2 Admin & Moderator: Word group scope, 30+ pagination + missing active winner lookup, config continuation, and moderator vote continuation',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final posts = <DictionaryCommunityPost>[
        const DictionaryCommunityPost(
          postId: 'cp_00_old_winner',
          targetScope: 'meaning',
          meaningId: 'half-halt',
          conversationKey: 'meaning:half-halt',
          kind: 'definition',
          definition: 'Oldest high-voted winner outside first 30.',
          authorDisplayName: 'First Rider',
          helpfulCount: 12,
          contentLocked: true,
          createdAtMs: 100,
        ),
        for (var i = 1; i <= 32; i++)
          DictionaryCommunityPost(
            postId: 'cp_${i.toString().padLeft(2, '0')}',
            targetScope: 'meaning',
            meaningId: 'half-halt',
            conversationKey: 'meaning:half-halt',
            kind: 'note',
            body: 'Half-halt post #$i',
            authorDisplayName: 'Member $i',
            createdAtMs: 1000 + i * 10,
          ),
        const DictionaryCommunityPost(
          postId: 'cp_group_pace',
          targetScope: 'group',
          groupId: 'grp_pace',
          conversationKey: 'group:grp_pace',
          kind: 'note',
          body: 'General question about Pace meanings.',
          authorDisplayName: 'Group Rider',
          createdAtMs: 5000,
        ),
      ];
      final commStore = InMemoryDictionaryCommunityStore(
        posts: posts,
        postAuthorsByPostId: const {
          'cp_00_old_winner': 'uid-spam',
        },
        summaries: const {
          'half-halt': DictionaryCommunitySummary(
            meaningId: 'half-halt',
            summaryRevision: 1,
            activePrimaryPostId: 'cp_00_old_winner',
            activePrimaryPostRevision: 1,
            activePrimaryHelpfulCount: 12,
          ),
        },
        reports: const [
          DictionaryCommunityReport(
            reportId: 'rep_batch',
            targetType: 'post',
            targetId: 'cp_00_old_winner',
            postId: 'cp_00_old_winner',
            reason: 'vote_manipulation',
            status: 'open',
            createdAtMs: 9000,
          ),
        ],
        wordGroupsManifest: const DictionaryWordGroupsManifest(
          schemaVersion: kDictionaryWordGroupsSchemaVersion,
          manifestVersion: 1,
          minCatalogueVersion: 1,
          groups: [
            DictionaryWordGroup(
              groupId: 'grp_pace',
              slug: 'pace',
              headword: 'Pace',
              lookupKeys: ['pace'],
              senses: [
                DictionarySenseSpec(entryId: 'pace-speed', label: 'Speed', order: 1),
                DictionarySenseSpec(entryId: 'pace-gait', label: 'Gait', order: 2),
              ],
            ),
          ],
        ),
      )
        ..configRecomputeShouldBeIncompleteOnce = true
        ..invalidatedVotesShouldBeIncompleteOnce.add('uid-spam');

      // 1. Moderator: Invalidate votes without Inspect author -> shows Continue invalidating button!
      _signIn(harness, uid: 'uid-mod', name: 'Mod', isModerator: true);
      await tester.pumpWidget(
        _wrap(harness, DictionaryModeratorPage(communityStore: commStore)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('modInvalidateVotesBtn_rep_batch')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('modContinueInvalidateButton')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('modContinueInvalidateButton')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('modContinueInvalidateButton')),
        findsNothing,
      );

      // 2. Admin: config recompute continuation, active winner outside top 30, Load more posts, Word group scope!
      _signIn(harness, uid: 'uid-admin', name: 'Admin', isAdmin: true);
      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryAdminPage(repository: dictRepo, communityStore: commStore),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('dictionaryAdminCommunityControlsButton')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('adminCommSaveConfigButton')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('adminCommContinueRecomputeButton')),
        findsOneWidget,
      );

      // Safety Pin shows cp_00_old_winner even though >30 newer posts exist.
      await tester.tap(find.byKey(const Key('adminCommTab_pin')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('adminPinCandidate_cp_00_old_winner')),
        findsOneWidget,
      );

      // Editorial tab paginates past 30 posts & switches to Word group scope.
      await tester.tap(find.byKey(const Key('adminCommTab_incorporate')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('adminCommLoadMorePostsButton')),
        findsOneWidget,
      );
      await tester.ensureVisible(
        find.byKey(const Key('adminCommLoadMorePostsButton')),
      );
      await tester.tap(find.byKey(const Key('adminCommLoadMorePostsButton')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('adminCommPostCard_cp_01')), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const Key('adminCommScope_group')),
      );
      await tester.tap(find.byKey(const Key('adminCommScope_group')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('adminCommPostCard_cp_group_pace')),
        findsOneWidget,
      );
    },
  );
}
