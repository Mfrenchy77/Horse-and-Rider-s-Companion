// ignore_for_file: lines_longer_than_80_chars

import 'dart:async';

import 'package:authentication_repository/authentication_repository.dart';
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_admin_community_panel.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_admin_page.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_compose_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_models.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_section.dart';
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

class _ReleaseFlagMyContributionsDialog
    extends DictionaryMyContributionsDialog {
  const _ReleaseFlagMyContributionsDialog({
    required super.repository,
    super.communityStore,
  });

  @override
  StatefulElement createElement() => _ReleaseFlagStatefulElement(this);
}

class _ReleaseFlagComposeDialog extends DictionaryCommunityComposeDialog {
  const _ReleaseFlagComposeDialog({
    required super.communityStore,
    required super.mode,
    super.entry,
  });

  @override
  StatefulElement createElement() => _ReleaseFlagStatefulElement(this);
}

class _ReleaseFlagStatefulElement extends StatefulElement {
  _ReleaseFlagStatefulElement(super.widget);

  @override
  bool get debugDoingBuild => false;
}

class _RecomputeTrackingCommunityStore
    extends InMemoryDictionaryCommunityStore {
  _RecomputeTrackingCommunityStore({super.config});

  int setConfigCalls = 0;
  int recomputeCalls = 0;

  @override
  Future<DictionaryCommunityConfigUpdateResult> setCommunityConfig({
    required bool enabled,
    required int minPrimaryVotes,
    String reason = '',
  }) {
    setConfigCalls += 1;
    return super.setCommunityConfig(
      enabled: enabled,
      minPrimaryVotes: minPrimaryVotes,
      reason: reason,
    );
  }

  @override
  Future<DictionaryCommunityConfigUpdateResult> recomputeCommunitySummaries() {
    recomputeCalls += 1;
    return super.recomputeCommunitySummaries();
  }
}

class _PagedWatchCommunityStore extends InMemoryDictionaryCommunityStore {
  _PagedWatchCommunityStore({super.config, super.posts});

  final List<int> requestedWatchLimits = [];
  final List<int> requestedLoadPageSizes = [];

  @override
  Stream<int> watchPostsInvalidation({
    List<String> meaningIds = const [],
    String? groupId,
    String? targetScope,
    int watchLimit = 30,
  }) {
    requestedWatchLimits.add(watchLimit);
    return super.watchPostsInvalidation(
      meaningIds: meaningIds,
      groupId: groupId,
      targetScope: targetScope,
      watchLimit: watchLimit,
    );
  }

  @override
  Future<DictionaryCommunityPostsPage> loadPosts({
    List<String> meaningIds = const [],
    String? groupId,
    String? targetScope,
    int pageSize = 10,
    Object? cursor,
  }) {
    if (cursor == null) {
      requestedLoadPageSizes.add(pageSize);
    }
    return super.loadPosts(
      meaningIds: meaningIds,
      groupId: groupId,
      targetScope: targetScope,
      pageSize: pageSize,
      cursor: cursor,
    );
  }
}

DictionaryEntry _sampleEntry({int revision = 1}) => DictionaryEntry({
  'id': 'half-halt',
  'slug': 'half-halt',
  'term': 'Half-Halt',
  'definition': 'Brief balancing cue.',
  'categories': const ['Riding'],
  'revision': revision,
  'status': 'published',
});

void _signIn(
  AppTestHarness harness, {
  required String uid,
  required String name,
  bool isAdmin = false,
  bool emailVerified = true,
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
        emailVerified: emailVerified,
        isAdmin: isAdmin,
      ),
    ),
  );
}

void _signOut(AppTestHarness harness) {
  harness.cubit.emit(
    harness.cubit.state.copyWith(isGuest: true, user: User.empty),
  );
}

Widget _wrap(AppTestHarness harness, Widget child) =>
    BlocProvider<AppCubit>.value(
      value: harness.cubit,
      child: MaterialApp(
        theme: mainThemeDark,
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );

void main() {
  late AppTestHarness harness;

  setUp(() async {
    DictionaryRepository.invalidateCache();
    harness = await AppTestHarness.create();
  });

  tearDown(() => harness.close());

  testWidgets(
    'Release-flag C1: My Contributions, Compose, and Section isolate A->B switch and clear drafts/replies',
    (tester) async {
      final delayedStore = _DelayedSuggestionsStore(
        publishedEntries: const [],
        suggestions: [
          {
            'id': 'b_sug',
            'contributorUid': 'uid-b',
            'term': 'Beta Private Term',
            'proposal': 'Beta private proposal text',
            'status': 'submitted',
          },
        ],
      )..uidAPending = Completer<List<Map<String, dynamic>>>();
      final repo = DictionaryRepository(store: delayedStore);

      _signIn(harness, uid: 'uid-a', name: 'Alpha Rider');
      await tester.pumpWidget(
        _wrap(
          harness,
          _ReleaseFlagMyContributionsDialog(
            repository: repo,
            communityStore: InMemoryDictionaryCommunityStore(),
          ),
        ),
      );
      await tester.pump();

      // Account switch while Account A private suggestion load is in flight (with debugDoingBuild == false).
      _signIn(harness, uid: 'uid-b', name: 'Beta Rider');
      await tester.pumpAndSettle();

      delayedStore.uidAPending!.complete([
        {
          'id': 'a_sug',
          'term': 'Alpha Secret Term',
          'proposal': 'Alpha confidential suggestion',
          'status': 'submitted',
        },
      ]);
      await tester.pumpAndSettle();

      expect(find.text('Alpha confidential suggestion'), findsNothing);
      expect(find.text('Beta private proposal text'), findsOneWidget);

      // Logout immediately clears private items and shows guest auth prompt.
      _signOut(harness);
      await tester.pumpAndSettle();
      expect(find.text('Beta private proposal text'), findsNothing);
      expect(find.byKey(const Key('dictionarySignInButton')), findsOneWidget);

      // Compose dialog with debugDoingBuild == false clears entered text & consent on UID change.
      final composeStore = InMemoryDictionaryCommunityStore(
        config: const DictionaryCommunityConfig(enabled: true),
      );
      _signIn(harness, uid: 'uid-a', name: 'Alpha Rider');
      await tester.pumpWidget(
        _wrap(
          harness,
          _ReleaseFlagComposeDialog(
            communityStore: composeStore,
            mode: CommunityComposeMode.definition,
            entry: _sampleEntry(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('communityDefinitionField')),
        'Account A draft wording.',
      );
      final creditBox = find.byKey(
        const Key('communityBaselineCreditCheckbox'),
      );
      await tester.ensureVisible(creditBox);
      await tester.tap(creditBox);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const Key('communityBaselineCreditCheckbox')),
            )
            .value,
        isTrue,
      );

      _signIn(harness, uid: 'uid-b', name: 'Beta Rider');
      await tester.pumpAndSettle();
      expect(find.text('Account A draft wording.'), findsNothing);
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const Key('communityBaselineCreditCheckbox')),
            )
            .value,
        isFalse,
      );
      expect(find.text('Beta Rider'), findsOneWidget);

      // Community section clears open reply draft text when switching accounts.
      final entry = _sampleEntry();
      const post = DictionaryCommunityPost(
        postId: 'cp_switch',
        targetScope: 'meaning',
        meaningId: 'half-halt',
        conversationKey: 'meaning:half-halt',
        kind: 'note',
        body: 'Post for reply switch clearing.',
        authorDisplayName: 'Other Rider',
        createdAtMs: 1000,
      );
      final secStore = InMemoryDictionaryCommunityStore(
        config: const DictionaryCommunityConfig(enabled: true),
        posts: const [post],
      );
      _signIn(harness, uid: 'uid-a', name: 'Alpha Rider');
      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryCommunitySection(
            communityStore: secStore,
            entry: entry,
            config: const DictionaryCommunityConfig(enabled: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('dictionaryCommunityCollapseToggle')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('communityRepliesBtn_cp_switch')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('communityReplyInput_cp_switch')),
        'Alpha private reply draft',
      );
      await tester.pump();
      expect(find.text('Alpha private reply draft'), findsOneWidget);

      _signIn(harness, uid: 'uid-b', name: 'Beta Rider');
      await tester.pumpAndSettle();
      expect(find.text('Alpha private reply draft'), findsNothing);
    },
  );

  testWidgets(
    'Reply ownership key reply_{postId}_{replyId} works across both open feeds and >30 invalidation preserves loaded depth',
    (tester) async {
      final entry = _sampleEntry();
      final posts = <DictionaryCommunityPost>[
        for (var i = 1; i <= 35; i++)
          DictionaryCommunityPost(
            postId: 'cp_$i',
            targetScope: 'meaning',
            meaningId: 'half-halt',
            conversationKey: 'meaning:half-halt',
            kind: 'note',
            body: 'Community note #$i',
            authorDisplayName: 'Rider',
            replyCount: i == 5 ? 1 : 0,
            createdAtMs: 100000 - i * 100,
          ),
      ];
      final store = _PagedWatchCommunityStore(
        config: const DictionaryCommunityConfig(enabled: true),
        posts: posts,
      )..activeUid = 'uid-owner';

      // Create canonical reply_{postId}_{replyId} activity on post cp_5.
      final repId = await store.createReply(
        operationId: 'op_reply_owner_1',
        postId: 'cp_5',
        body: 'Owned reply via canonical key.',
        displayName: 'Owner',
      );
      expect(
        (await store.loadMyActivityByKeys('uid-owner', [
          DictionaryMemberActivityItem.replyActivityKey('cp_5', repId),
        ])).containsKey('reply_cp_5_$repId'),
        isTrue,
      );

      _signIn(harness, uid: 'uid-owner', name: 'Owner');
      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryCommunitySection(
            communityStore: store,
            entry: entry,
            config: const DictionaryCommunityConfig(enabled: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('dictionaryCommunityCollapseToggle')),
      );
      await tester.pumpAndSettle();

      // Open replies on cp_5 -> Withdraw button appears via reply_{postId}_{replyId}.
      final repliesBtn5 = find.byKey(const Key('communityRepliesBtn_cp_5'));
      await tester.ensureVisible(repliesBtn5);
      await tester.tap(repliesBtn5);
      await tester.pumpAndSettle();
      expect(
        find.byKey(Key('communityWithdrawReplyBtn_$repId')),
        findsOneWidget,
      );

      // Load past 30 posts (35 total, 6 per page -> 5 Load More taps).
      for (var step = 0; step < 5; step++) {
        await tester.ensureVisible(
          find.byKey(const Key('communityLoadMoreButton')),
        );
        await tester.tap(find.byKey(const Key('communityLoadMoreButton')));
        await tester.pumpAndSettle();
      }
      expect(find.text('Community note #31'), findsOneWidget);
      expect(store.requestedWatchLimits.last, greaterThan(30));

      // Moderator hides post #31 -> invalidation reloads preserving loaded depth and removing #31 without collapsing #5 replies.
      await store.hidePost(postId: 'cp_31', reason: 'Off-topic');
      await tester.pumpAndSettle();
      expect(find.text('Community note #31'), findsNothing);
      expect(find.text('Community note #35'), findsOneWidget);
      expect(find.text('Owned reply via canonical key.'), findsOneWidget);
      expect(store.requestedLoadPageSizes.last, greaterThanOrEqualTo(34));

      // Same canonical reply ownership key in Term Requests dialog.
      final trStore = InMemoryDictionaryCommunityStore(
        config: const DictionaryCommunityConfig(enabled: true),
        posts: const [
          DictionaryCommunityPost(
            postId: 'tr_1',
            targetScope: 'new_term',
            proposedTerm: 'Bascule',
            conversationKey: 'new_term:bascule',
            kind: 'new_term',
            definition: 'Arc over a fence.',
            authorDisplayName: 'Author',
            createdAtMs: 1000,
          ),
        ],
      )..activeUid = 'uid-owner';
      final trRepId = await trStore.createReply(
        operationId: 'op_tr_rep_1',
        postId: 'tr_1',
        body: 'Term request reply.',
        displayName: 'Owner',
      );
      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryTermRequestsDialog(
            communityStore: trStore,
            config: const DictionaryCommunityConfig(enabled: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('termReqRepliesBtn_tr_1')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(Key('termReqWithdrawReplyBtn_$trRepId')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Safe Continue recomputing preserves live disabled pause and disabled Term Requests stays reportable',
    (tester) async {
      final trackingStore = _RecomputeTrackingCommunityStore(
        config: const DictionaryCommunityConfig(enabled: true),
      )..configRecomputeShouldBeIncompleteOnce = true;

      _signIn(harness, uid: 'admin-1', name: 'Matt Admin', isAdmin: true);
      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryAdminCommunityDialog(
            communityStore: trackingStore,
            publishedEntries: [_sampleEntry()],
            onIncorporatePost: (_, {initialNote}) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('adminCommSaveConfigButton')));
      await tester.pumpAndSettle();
      expect(trackingStore.setConfigCalls, 1);
      expect(
        find.byKey(const Key('adminCommContinueRecomputeButton')),
        findsOneWidget,
      );

      // Simulate a second administrator pausing community posting in the background!
      trackingStore.config = const DictionaryCommunityConfig();

      final continueBtn = find.byKey(
        const Key('adminCommContinueRecomputeButton'),
      );
      await tester.ensureVisible(continueBtn);
      await tester.tap(continueBtn);
      await tester.pumpAndSettle();

      // Continuation MUST NOT call setCommunityConfig (which would re-enable!) and MUST reflect paused state.
      expect(trackingStore.setConfigCalls, 1);
      expect(trackingStore.recomputeCalls, 1);
      expect(trackingStore.config.enabled, isFalse);
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const Key('adminCommEnabledSwitch')),
            )
            .value,
        isFalse,
      );

      // Disabled-mode Term Requests button stays visible on DictionaryPage & live pause updates open dialog cleanly while keeping Report.
      final disabledStore = InMemoryDictionaryCommunityStore(
        config: const DictionaryCommunityConfig(),
        posts: const [
          DictionaryCommunityPost(
            postId: 'tr_paused',
            targetScope: 'new_term',
            proposedTerm: 'Leg Yield',
            conversationKey: 'new_term:leg-yield',
            kind: 'new_term',
            definition: 'Lateral step away from leg.',
            authorDisplayName: 'Author',
            createdAtMs: 1000,
          ),
        ],
      );
      final repo = DictionaryRepository(store: InMemoryDictionaryStore());
      _signIn(harness, uid: 'uid-viewer', name: 'Viewer');
      await tester.pumpWidget(
        BlocProvider<AppCubit>.value(
          value: harness.cubit,
          child: MaterialApp(
            theme: mainThemeDark,
            home: DictionaryPage(
              repository: repo,
              communityStore: disabledStore,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('dictionaryTermRequestsButton')),
        findsOneWidget,
      );

      // Open Term Requests while initially enabled -> live config switches to false -> posting hides, Report remains.
      disabledStore.config = const DictionaryCommunityConfig(enabled: true);
      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryTermRequestsDialog(
            communityStore: disabledStore,
            config: const DictionaryCommunityConfig(enabled: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('termRequestsSuggestButton')),
        findsOneWidget,
      );

      await disabledStore.setCommunityConfig(
        enabled: false,
        minPrimaryVotes: 5,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('termRequestsPausedNotice')), findsOneWidget);
      expect(find.byKey(const Key('termRequestsSuggestButton')), findsNothing);
      expect(
        find.byKey(const Key('termReqReportBtn_tr_paused')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Editor clears removed incorporationNote with empty string and enforces Mark rev N reviewed on updated linked post',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final baseEntry = _sampleEntry();
      const stalePost = DictionaryCommunityPost(
        postId: 'cp_stale',
        targetScope: 'meaning',
        meaningId: 'half-halt',
        conversationKey: 'meaning:half-halt',
        kind: 'definition',
        definition: 'Author updated wording rev 2.',
        authorDisplayName: 'Author',
        contentRevision: 2,
        reviewStatus: 'added_to_draft',
        linkedEntryId: 'half-halt',
        createdAtMs: 1000,
      );
      final dictStore = InMemoryDictionaryStore(publishedEntries: [baseEntry]);
      final commStore = InMemoryDictionaryCommunityStore(
        posts: const [stalePost],
      );
      final repo = DictionaryRepository(store: dictStore);
      await repo.call('editDictionary', {
        'action': 'save',
        'id': 'half-halt',
        'entry': const {
          'id': 'half-halt',
          'slug': 'half-halt',
          'term': 'Half-Halt',
          'definition': 'Draft edited definition.',
          'categories': ['Riding'],
        },
        'expectedRevision': 1,
        'communityPostIds': const ['cp_stale'],
        'communityPostRevisions': const {'cp_stale': 1},
        'incorporationNote': 'Old editorial feedback.',
      });
      dictStore.executedActions.clear();

      Future<void> openStaleDraftEditor() async {
        await tester.pumpWidget(
          BlocProvider<AppCubit>.value(
            value: harness.cubit,
            child: MaterialApp(
              theme: mainThemeDark,
              home: DictionaryAdminPage(
                repository: repo,
                communityStore: commStore,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('dictionaryAdminCommunityControlsButton')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('adminCommTab_incorporate')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('adminIncorporatePostBtn_cp_stale')),
        );
        await tester.pumpAndSettle();
      }

      _signIn(harness, uid: 'admin-1', name: 'Matt', isAdmin: true);
      await openStaleDraftEditor();

      // Shows stale rev warning and Mark rev 2 reviewed button!
      expect(
        find.byKey(const Key('adminStaleCommunityRevWarning_cp_stale')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('adminMarkCommunityRevReviewed_cp_stale')),
        findsOneWidget,
      );

      // Clear incorporation note & save draft -> sends explicit empty incorporationNote while keeping reviewed rev 1.
      final noteField = find.byKey(
        const Key('adminEditorIncorporationNoteField'),
      );
      await tester.ensureVisible(noteField);
      await tester.enterText(noteField, '');
      final saveBtn = find.text('Save draft');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      final savePayload = dictStore.executedActions.last.$2;
      expect(savePayload['action'], 'save');
      expect(savePayload['incorporationNote'], '');
      expect(savePayload['communityPostRevisions'], {'cp_stale': 1});

      // Reopen and attempt Publish without reviewing rev 2 -> blocked locally; Mark rev 2 reviewed -> Publish sends rev 2.
      dictStore.executedActions.clear();
      await openStaleDraftEditor();

      final publishBtn = find.byKey(const Key('dictionaryPublishButton'));
      await tester.ensureVisible(publishBtn);
      await tester.tap(publishBtn);
      await tester.pumpAndSettle();
      expect(dictStore.executedActions, isEmpty);

      final markBtn = find.byKey(
        const Key('adminMarkCommunityRevReviewed_cp_stale'),
      );
      await tester.ensureVisible(markBtn);
      await tester.tap(markBtn);
      await tester.pumpAndSettle();

      await tester.ensureVisible(publishBtn);
      await tester.tap(publishBtn);
      await tester.pumpAndSettle();

      expect(dictStore.executedActions.length, 1);
      expect(dictStore.executedActions.single.$2['action'], 'publish');
      expect(dictStore.executedActions.single.$2['communityPostRevisions'], {
        'cp_stale': 2,
      });
    },
  );
}
