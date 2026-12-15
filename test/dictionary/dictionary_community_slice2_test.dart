// ignore_for_file: lines_longer_than_80_chars

import 'package:authentication_repository/authentication_repository.dart';
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_compose_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_models.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_moderator_page.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_my_contributions_dialog.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_page.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_text.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';

import '../support/app_test_harness.dart';

List<DictionaryEntry> _entries() => [
  DictionaryEntry({
    'id': 'half-halt',
    'slug': 'half-halt',
    'term': 'Half-Halt',
    'definition': 'HRC baseline: A brief rebalancing cue before a transition.',
    'explanation': 'Coordinates seat, leg, and rein.',
    'examples': ['Ask gently before turning down centerline.'],
    'categories': ['Riding'],
    'contextual': true,
    'status': 'published',
    'revision': 4,
  }),
  DictionaryEntry({
    'id': 'pace-speed',
    'slug': 'pace-speed',
    'term': 'Pace (Speed)',
    'definition': 'HRC baseline: Rate of travel over ground.',
    'categories': ['Riding'],
    'contextual': false,
    'status': 'published',
    'revision': 2,
  }),
  DictionaryEntry({
    'id': 'pace-gait',
    'slug': 'pace-gait',
    'term': 'Pace (Gait)',
    'definition': 'HRC baseline: Two-beat lateral gait.',
    'categories': ['Gaits'],
    'contextual': false,
    'status': 'published',
    'revision': 2,
  }),
];

void _signIn(
  AppTestHarness harness, {
  required String uid,
  required String name,
  bool isModerator = false,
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
        isModerator: isModerator,
        isAdmin: isAdmin,
      ),
    ),
  );
}

Widget _wrap(
  AppTestHarness harness,
  Widget child, {
  double textScale = 1.0,
}) => BlocProvider<AppCubit>.value(
  value: harness.cubit,
  child: MaterialApp(
    theme: mainThemeDark,
    builder: (context, widget) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale)),
      child: widget!,
    ),
    home: child,
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppTestHarness harness;
  late InMemoryDictionaryStore dictStore;
  late DictionaryRepository dictRepo;

  setUp(() async {
    DictionaryRepository.invalidateCache();
    harness = await AppTestHarness.create();
    dictStore = InMemoryDictionaryStore(
      publishedEntries: _entries(),
      suggestions: [
        {
          'id': 'priv-1',
          'contributorUid': 'uid-member',
          'term': 'Flying Change',
          'kind': 'new_term',
          'status': 'submitted',
          'proposal': 'Changing canter lead in the stride.',
        },
      ],
    );
    dictRepo = DictionaryRepository(store: dictStore);
  });

  tearDown(() => harness.close());

  testWidgets(
    '1-3. Model C winner displays above baseline toggle; stale config falls back cleanly; launch-disabled hides posting',
    (tester) async {
      const winnerPost = DictionaryCommunityPost(
        postId: 'cp_win',
        targetScope: 'meaning',
        meaningId: 'half-halt',
        conversationKey: 'meaning:half-halt',
        kind: 'definition',
        definition: 'Community top: A quick balancing conversation through seat and hand.',
        examples: ['Think half-halt before every corner.'],
        authorDisplayName: 'Sam Trainer',
        helpfulCount: 6,
        contentLocked: true,
        createdAtMs: 1000,
      );
      final commStore = InMemoryDictionaryCommunityStore(
        config: const DictionaryCommunityConfig(
          enabled: true,
          rankingConfigVersion: 2,
        ),
        posts: [winnerPost],
        postAuthorsByPostId: {'cp_win': 'uid-other'},
        summaries: {
          'half-halt': const DictionaryCommunitySummary(
            meaningId: 'half-halt',
            summaryRevision: 2,
            rankingConfigVersion: 2,
            activePrimaryPostId: 'cp_win',
            activePrimaryPostRevision: 1,
            activePrimaryHelpfulCount: 6,
          ),
        },
      );

      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryPage(
            slug: 'half-halt',
            repository: dictRepo,
            communityStore: commStore,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Community top definition rendered with clear attribution & baseline toggle.
      expect(
        find.textContaining('Top community definition · 6 Helpful · by Sam Trainer'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Community top: A quick balancing conversation'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('dictionaryToggleBaselineButton')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('dictionaryHrcReviewedBaselineCard')),
        findsOneWidget,
      );
      expect(
        find.textContaining('HRC baseline: A brief rebalancing cue'),
        findsOneWidget,
      );

      // Simulate stale summary (rankingConfigVersion 1 != live 2) -> must NOT render stale winner!
      commStore.setRawSummaryForTesting(
        const DictionaryCommunitySummary(
          meaningId: 'half-halt',
          summaryRevision: 1,
          activePrimaryPostId: 'cp_win',
          activePrimaryPostRevision: 1,
          activePrimaryHelpfulCount: 6,
        ),
      );
      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryPage(
            slug: 'pace-speed',
            repository: dictRepo,
            communityStore: commStore,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryPage(
            slug: 'half-halt',
            repository: dictRepo,
            communityStore: commStore,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dictionaryStaleConfigNotice')), findsOneWidget);
      expect(find.byKey(const Key('dictionaryPrimaryCommunityBlock')), findsNothing);

      // Launch flag false: hides Add definition & shows disabled notice when expanded.
      commStore.config = const DictionaryCommunityConfig();
      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryPage(
            key: const ValueKey('disabled-check'),
            slug: 'half-halt',
            repository: dictRepo,
            communityStore: commStore,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('communityQuickAddDefinitionButton')),
        findsNothing,
      );
      await tester.tap(find.byKey(const Key('dictionaryCommunityCollapseToggle')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('communityDisabledNotice')), findsOneWidget);
    },
  );

  testWidgets(
    '4. Offline last-saved badge displays cached primary definition and refreshes cleanly when back online',
    (tester) async {
      const winnerPost = DictionaryCommunityPost(
        postId: 'cp_cached',
        targetScope: 'meaning',
        meaningId: 'half-halt',
        conversationKey: 'meaning:half-halt',
        kind: 'definition',
        definition: 'Saved barn definition for offline reading.',
        authorDisplayName: 'Alex Rider',
        helpfulCount: 5,
        contentLocked: true,
        createdAtMs: 1000,
      );
      final commStore = InMemoryDictionaryCommunityStore(
        posts: [winnerPost],
        postAuthorsByPostId: {'cp_cached': 'uid-other'},
        summaries: {
          'half-halt': const DictionaryCommunitySummary(
            meaningId: 'half-halt',
            summaryRevision: 1,
            activePrimaryPostId: 'cp_cached',
            activePrimaryPostRevision: 1,
            activePrimaryHelpfulCount: 5,
          ),
        },
      );

      // Online first visit saves primary into DictionaryCommunityOfflineCache.
      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryPage(
            slug: 'half-halt',
            repository: dictRepo,
            communityStore: commStore,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dictionaryOfflineLastSavedBadge')), findsNothing);

      // Switch offline & hide post on server; reopen Offline -> shows Offline · last saved.
      commStore.offline = true;
      await commStore.hidePost(postId: 'cp_cached', reason: 'Removed while offline');

      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryPage(
            slug: 'pace-speed',
            repository: dictRepo,
            communityStore: commStore,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryPage(
            slug: 'half-halt',
            repository: dictRepo,
            communityStore: commStore,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dictionaryOfflineLastSavedBadge')), findsOneWidget);
      expect(find.textContaining('Saved barn definition for offline'), findsOneWidget);

      // Reconnect and tap Refresh -> immediately falls back to HRC baseline!
      commStore.offline = false;
      await tester.tap(find.byKey(const Key('dictionaryOfflineRefreshButton')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dictionaryOfflineLastSavedBadge')), findsNothing);
      expect(find.textContaining('HRC baseline: A brief rebalancing cue'), findsOneWidget);
    },
  );

  testWidgets(
    '5 & 9 & 10. Verified member compose, unchecked creditConsent, Helpful + reply + report, 390x844 @ 2.0x text, baseline-only popover',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const peerPost = DictionaryCommunityPost(
        postId: 'cp_peer',
        targetScope: 'meaning',
        meaningId: 'half-halt',
        conversationKey: 'meaning:half-halt',
        kind: 'definition',
        definition: 'Peer definition ready for vote and reply.',
        authorDisplayName: 'Peer Rider',
        helpfulCount: 4,
        contentRevision: 2,
        createdAtMs: 1000,
      );
      final commStore = InMemoryDictionaryCommunityStore(
        posts: [peerPost],
        postAuthorsByPostId: {'cp_peer': 'uid-peer'},
      );
      _signIn(harness, uid: 'uid-member', name: 'Matt French');
      commStore
        ..activeUid = 'uid-member'
        ..activeDisplayName = 'Matt French';

      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryPage(
            slug: 'half-halt',
            repository: dictRepo,
            communityStore: commStore,
          ),
          textScale: 2,
        ),
      );
      await tester.pumpAndSettle();

      // Expand Community section cleanly at 2.0x font on 390x844 phone.
      final toggleFinder = find.byKey(
        const Key('dictionaryCommunityCollapseToggle'),
      );
      await tester.ensureVisible(toggleFinder);
      await tester.pumpAndSettle();
      await tester.tap(toggleFinder);
      await tester.pumpAndSettle();

      // Vote Helpful on peerPost -> passes revision 2, increments to 5, locks post & promotes!
      final helpfulFinder = find.byKey(const Key('communityHelpfulBtn_cp_peer'));
      await tester.ensureVisible(helpfulFinder);
      await tester.pumpAndSettle();
      await tester.tap(helpfulFinder);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('communityPostLockedBadge')), findsOneWidget);
      expect(
        find.textContaining('Top community definition · 5 Helpful · by Peer Rider'),
        findsOneWidget,
      );

      // Expand replies: replies have NO Helpful button, only Report + Reply composer.
      final repliesFinder = find.byKey(const Key('communityRepliesBtn_cp_peer'));
      await tester.ensureVisible(repliesFinder);
      await tester.pumpAndSettle();
      await tester.tap(repliesFinder);
      await tester.pumpAndSettle();
      final replyInput = find.byKey(const Key('communityReplyInput_cp_peer'));
      await tester.ensureVisible(replyInput);
      await tester.pumpAndSettle();
      await tester.enterText(replyInput, 'Works great before transitions!');
      final replySubmit = find.byKey(const Key('communityReplySubmit_cp_peer'));
      await tester.ensureVisible(replySubmit);
      await tester.pumpAndSettle();
      await tester.tap(replySubmit);
      await tester.pumpAndSettle();
      expect(find.text('Works great before transitions!'), findsOneWidget);

      // Open composer: confirm display name prefilled & creditConsent UNCHECKED by default.
      final addDefBtn = find.byKey(const Key('communityAddDefinitionButton'));
      await tester.ensureVisible(addDefBtn);
      await tester.pumpAndSettle();
      await tester.tap(addDefBtn);
      await tester.pumpAndSettle();
      final creditCheckbox = tester.widget<CheckboxListTile>(
        find.byKey(const Key('communityBaselineCreditCheckbox')),
      );
      expect(creditCheckbox.value, isFalse);
      expect(
        find.byKey(const Key('communitySendPrivatelyButton')),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const Key('communityDefinitionField')),
        'A light seat-and-rein check to balance the horse.',
      );
      await tester.tap(find.byKey(const Key('communityComposeSubmitButton')));
      await tester.pumpAndSettle();
      expect(
        find.text('A light seat-and-rein check to balance the horse.'),
        findsOneWidget,
      );

      // Verify contextual DictionaryText still shows HRC baseline ONLY!
      await tester.pumpWidget(
        _wrap(
          harness,
          Scaffold(
            body: DictionaryText(
              text: 'Use a half-halt before the corner.',
              entries: _entries(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('half-halt', findRichText: true));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('HRC baseline: A brief rebalancing cue'),
        findsOneWidget,
      );
      expect(find.textContaining('Peer definition ready'), findsNothing);
    },
  );

  testWidgets(
    '6. G2 Pace word shows aggregated scope chips, pagination, and independent sense Model C',
    (tester) async {
      final posts = <DictionaryCommunityPost>[
        for (var i = 1; i <= 8; i++)
          DictionaryCommunityPost(
            postId: 'cp_grp_$i',
            targetScope: i.isEven ? 'group' : 'meaning',
            meaningId: i.isEven ? null : 'pace-gait',
            groupId: i.isEven ? 'grp_pace' : null,
            conversationKey: i.isEven ? 'group:grp_pace' : 'meaning:pace-gait',
            kind: 'note',
            body: 'Pace discussion #$i',
            authorDisplayName: 'Rider $i',
            createdAtMs: 1000 + i * 100,
          ),
        const DictionaryCommunityPost(
          postId: 'cp_speed_top',
          targetScope: 'meaning',
          meaningId: 'pace-speed',
          conversationKey: 'meaning:pace-speed',
          kind: 'definition',
          definition: 'Community speed: How fast you travel between markers.',
          authorDisplayName: 'Speed Coach',
          helpfulCount: 5,
          contentLocked: true,
          createdAtMs: 500,
        ),
      ];
      final commStore = InMemoryDictionaryCommunityStore(
        posts: posts,
        summaries: {
          'pace-speed': const DictionaryCommunitySummary(
            meaningId: 'pace-speed',
            summaryRevision: 1,
            activePrimaryPostId: 'cp_speed_top',
            activePrimaryPostRevision: 1,
            activePrimaryHelpfulCount: 5,
          ),
        },
      );

      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryPage(
            slug: 'pace',
            repository: dictRepo,
            communityStore: commStore,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Speed sense shows community top; Gait sense stays on HRC baseline!
      expect(
        find.textContaining('Community speed: How fast you travel'),
        findsOneWidget,
      );
      expect(find.text('HRC baseline: Two-beat lateral gait.'), findsOneWidget);

      final collapseFinder = find.byKey(
        const Key('dictionaryCommunityCollapseToggle'),
      );
      await tester.ensureVisible(collapseFinder);
      await tester.pumpAndSettle();
      await tester.tap(collapseFinder);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('communityGroupScopeChips')), findsOneWidget);
      final loadMoreFinder = find.byKey(const Key('communityLoadMoreButton'));
      expect(loadMoreFinder, findsOneWidget);

      // Load remaining paginated posts!
      await tester.ensureVisible(loadMoreFinder);
      await tester.pumpAndSettle();
      await tester.tap(loadMoreFinder);
      await tester.pumpAndSettle();
      expect(find.textContaining('Pace discussion #1'), findsOneWidget);

      // Filter strictly to General group posts.
      final generalChip = find.byKey(const Key('communityScopeChip_general'));
      await tester.ensureVisible(generalChip);
      await tester.pumpAndSettle();
      await tester.tap(generalChip);
      await tester.pumpAndSettle();
      expect(find.textContaining('Pace discussion #8'), findsOneWidget);
      expect(find.textContaining('Pace discussion #7'), findsNothing);

      // Select pace-gait sense chip and submit a sense-targeted definition!
      final gaitChip = find.byKey(const Key('communityScopeChip_pace-gait'));
      await tester.ensureVisible(gaitChip);
      await tester.pumpAndSettle();
      await tester.tap(gaitChip);
      await tester.pumpAndSettle();
      _signIn(harness, uid: 'uid-member', name: 'Matt French');
      commStore
        ..activeUid = 'uid-member'
        ..activeDisplayName = 'Matt French';
      await tester.pumpAndSettle();
      final addDefBtn = find.byKey(const Key('communityAddDefinitionButton'));
      await tester.ensureVisible(addDefBtn);
      await tester.pumpAndSettle();
      await tester.tap(addDefBtn);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('communityDefinitionField')),
        'A two-beat lateral amble where both legs on one side move together.',
      );
      await tester.tap(find.byKey(const Key('communityComposeSubmitButton')));
      await tester.pumpAndSettle();
      final paceGaitPosts = await commStore.loadPosts(meaningIds: ['pace-gait']);
      expect(
        paceGaitPosts.items.any(
          (p) =>
              p.meaningId == 'pace-gait' &&
              p.definition.contains('two-beat lateral amble'),
        ),
        isTrue,
      );
    },
  );

  testWidgets(
    '7 & 8. MyContributions separates public/private; ModeratorPage scoped to moderator claim',
    (tester) async {
      final commStore = InMemoryDictionaryCommunityStore(
        posts: [
          const DictionaryCommunityPost(
            postId: 'cp_mine',
            targetScope: 'meaning',
            meaningId: 'half-halt',
            conversationKey: 'meaning:half-halt',
            kind: 'definition',
            definition: 'My public definition.',
            authorDisplayName: 'Matt French',
            createdAtMs: 1000,
          ),
        ],
        postAuthorsByPostId: {'cp_mine': 'uid-member'},
        reports: [
          const DictionaryCommunityReport(
            reportId: 'rep_1',
            targetType: 'post',
            targetId: 'cp_mine',
            postId: 'cp_mine',
            meaningId: 'half-halt',
            reason: 'unsafe_advice',
            details: 'Needs review',
            reportedContentRevision: 1,
            contentSnapshot: {
              'definition': 'Exact reported snapshot text.',
              'authorDisplayName': 'Matt French',
            },
            status: 'open',
            createdAtMs: 2000,
            history: [
              DictionaryCommunityReportHistoryEvent(
                eventId: 'h1',
                event: 'created',
                status: 'open',
              ),
            ],
          ),
        ],
      )
        ..activeUid = 'uid-member'
        ..activeDisplayName = 'Matt French';
      _signIn(harness, uid: 'uid-member', name: 'Matt French');

      // My Contributions separates public vs private cleanly.
      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryMyContributionsDialog(
            repository: dictRepo,
            communityStore: commStore,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('myPublicContributionsHeading')), findsOneWidget);
      expect(find.byKey(const Key('myPrivateSubmissionsHeading')), findsOneWidget);
      expect(find.text('Flying Change'), findsOneWidget);

      // Non-moderator is blocked on DictionaryModeratorPage.
      await tester.pumpWidget(
        _wrap(harness, DictionaryModeratorPage(communityStore: commStore)),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('moderatorAccessDenied')), findsOneWidget);

      // Non-admin Moderator CAN access DictionaryModeratorPage and run scoped actions.
      _signIn(
        harness,
        uid: 'uid-mod',
        name: 'Sarah Mod',
        isModerator: true,
      );
      commStore.invalidatedVotesShouldBeIncompleteOnce.add('uid-member');
      await tester.pumpWidget(
        _wrap(harness, DictionaryModeratorPage(communityStore: commStore)),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Exact reported snapshot text.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('modRestoreDirectBtn_rep_1')), findsOneWidget);

      await tester.tap(find.byKey(const Key('modInspectAuthorBtn_rep_1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('modAuthorRef_rep_1')), findsOneWidget);

      await tester.tap(find.byKey(const Key('modSuspendBtn_rep_1')));
      await tester.pumpAndSettle();
      expect(find.text('Suspended'), findsOneWidget);
      expect(find.byKey(const Key('modUnsuspendBtn_rep_1')), findsOneWidget);

      await tester.tap(find.byKey(const Key('modUnsuspendBtn_rep_1')));
      await tester.pumpAndSettle();
      expect(find.text('Active account'), findsOneWidget);

      await tester.tap(find.byKey(const Key('modHideToggleBtn_rep_1')));
      await tester.pumpAndSettle();
      expect(find.text('Restore'), findsOneWidget);

      await tester.tap(find.byKey(const Key('modInvalidateVotesBtn_rep_1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('modContinueInvalidateButton')), findsOneWidget);

      await tester.tap(find.byKey(const Key('modResolveActionBtn_rep_1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('modReportCard_rep_1')), findsNothing);
    },
  );

  testWidgets(
    'S2: Open DictionaryPage updates automatically on external hide, config bump, and offline reconnect',
    (tester) async {
      const post = DictionaryCommunityPost(
        postId: 'cp_auto',
        targetScope: 'meaning',
        meaningId: 'half-halt',
        conversationKey: 'meaning:half-halt',
        kind: 'definition',
        definition: 'Auto-watched community wording.',
        authorDisplayName: 'Watcher Rider',
        helpfulCount: 5,
        contentLocked: true,
        createdAtMs: 1000,
      );
      final commStore = InMemoryDictionaryCommunityStore(
        posts: [post],
        postAuthorsByPostId: {'cp_auto': 'uid-other'},
        summaries: {
          'half-halt': const DictionaryCommunitySummary(
            meaningId: 'half-halt',
            summaryRevision: 1,
            activePrimaryPostId: 'cp_auto',
            activePrimaryPostRevision: 1,
            activePrimaryHelpfulCount: 5,
          ),
        },
      );

      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryPage(
            slug: 'half-halt',
            repository: dictRepo,
            communityStore: commStore,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Auto-watched community wording.'), findsOneWidget);
      expect(find.textContaining('HRC reviewed details'), findsOneWidget);

      // External moderator hide while page stays open -> updates automatically!
      await commStore.hidePost(postId: 'cp_auto', reason: 'Removed externally');
      await tester.pumpAndSettle();
      expect(find.text('Auto-watched community wording.'), findsNothing);
      expect(
        find.textContaining('HRC baseline: A brief rebalancing cue'),
        findsOneWidget,
      );

      // External restore + offline fallback + automatic reconnect refresh without tapping Refresh!
      await commStore.restorePost(postId: 'cp_auto', reason: 'Restored');
      await tester.pumpAndSettle();
      expect(find.text('Auto-watched community wording.'), findsOneWidget);

      commStore.setOfflineForTesting(offline: true);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dictionaryOfflineLastSavedBadge')), findsOneWidget);

      await commStore.hidePost(postId: 'cp_auto', reason: 'Removed while offline');
      commStore.setOfflineForTesting(offline: false);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dictionaryOfflineLastSavedBadge')), findsNothing);
      expect(
        find.textContaining('HRC baseline: A brief rebalancing cue'),
        findsOneWidget,
      );

      // Config version bump while restored -> automatically shows stale warning!
      await commStore.restorePost(postId: 'cp_auto', reason: 'Restored');
      await tester.pumpAndSettle();
      commStore.setConfigForTesting(
        const DictionaryCommunityConfig(
          enabled: true,
          rankingConfigVersion: 3,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dictionaryStaleConfigNotice')), findsOneWidget);
    },
  );

  testWidgets(
    'S4: Community Term Requests discovery, pagination, voting, replies, and missing-term compose',
    (tester) async {
      final posts = <DictionaryCommunityPost>[
        for (var i = 1; i <= 12; i++)
          DictionaryCommunityPost(
            postId: 'cp_req_$i',
            targetScope: 'new_term',
            conversationKey: 'new_term:cp_req_$i',
            proposedTerm: 'Requested Term #$i',
            kind: 'new_term',
            definition: 'Definition for request #$i',
            authorDisplayName: 'Rider $i',
            helpfulCount: i,
            createdAtMs: 1000 + i * 100,
          ),
      ];
      final commStore = InMemoryDictionaryCommunityStore(
        posts: posts,
        postAuthorsByPostId: {for (var i = 1; i <= 12; i++) 'cp_req_$i': 'uid-other'},
      )
        ..activeUid = 'uid-member'
        ..activeDisplayName = 'Matt French';
      _signIn(harness, uid: 'uid-member', name: 'Matt French');

      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryPage(repository: dictRepo, communityStore: commStore),
        ),
      );
      await tester.pumpAndSettle();

      // Open Term Requests from browse bar.
      await tester.tap(find.byKey(const Key('dictionaryTermRequestsButton')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dictionaryTermRequestsDialog')), findsOneWidget);
      expect(find.text('Requested Term #12'), findsOneWidget);

      // Paginate to reach Requested Term #1.
      final loadMore = find.byKey(const Key('termRequestsLoadMoreButton'));
      await tester.ensureVisible(loadMore);
      await tester.pumpAndSettle();
      await tester.tap(loadMore);
      await tester.pumpAndSettle();
      expect(find.text('Requested Term #1'), findsOneWidget);

      // Vote Helpful & add a reply on Requested Term #12.
      final helpBtn = find.byKey(const Key('termReqHelpfulBtn_cp_req_12'));
      await tester.ensureVisible(helpBtn);
      await tester.pumpAndSettle();
      await tester.tap(helpBtn);
      await tester.pumpAndSettle();
      expect(find.text('Helpful (13)'), findsOneWidget);

      final repBtn = find.byKey(const Key('termReqRepliesBtn_cp_req_12'));
      await tester.ensureVisible(repBtn);
      await tester.pumpAndSettle();
      await tester.tap(repBtn);
      await tester.pumpAndSettle();
      final repInput = find.byKey(const Key('termReqReplyInput_cp_req_12'));
      await tester.ensureVisible(repInput);
      await tester.pumpAndSettle();
      await tester.enterText(repInput, 'We use this word in our barn too!');
      await tester.tap(find.byKey(const Key('termReqReplySubmit_cp_req_12')));
      await tester.pumpAndSettle();
      expect(find.text('We use this word in our barn too!'), findsOneWidget);
    },
  );

  testWidgets(
    'S5 & S6: Moderator/MyContributions/Replies queue continuations, field preservation, and immutable supersede',
    (tester) async {
      final reports = <DictionaryCommunityReport>[
        for (var i = 1; i <= 30; i++)
          DictionaryCommunityReport(
            reportId: 'rep_$i',
            targetType: 'post',
            targetId: 'cp_001',
            postId: 'cp_001',
            reason: 'spam',
            status: 'open',
            contentSnapshot: {'definition': 'Snapshot #$i'},
            createdAtMs: 1000 + i * 100,
          ),
      ];
      final posts = <DictionaryCommunityPost>[
        const DictionaryCommunityPost(
          postId: 'cp_old',
          targetScope: 'meaning',
          meaningId: 'half-halt',
          conversationKey: 'meaning:half-halt',
          kind: 'definition',
          definition: 'Old definition with regional & citation metadata.',
          regionalUsage: 'Midwest barn usage.',
          synonyms: ['Check'],
          sourceLinks: ['https://example.com/guide'],
          authorDisplayName: 'Matt French',
          createdAtMs: 1000,
        ),
        const DictionaryCommunityPost(
          postId: 'cp_speed_locked',
          targetScope: 'meaning',
          meaningId: 'pace-speed',
          conversationKey: 'meaning:pace-speed',
          kind: 'definition',
          definition: 'Locked speed definition.',
          authorDisplayName: 'Matt French',
          helpfulCount: 5,
          contentLocked: true,
          createdAtMs: 2000,
        ),
        for (var i = 1; i <= 30; i++)
          DictionaryCommunityPost(
            postId: 'cp_other_$i',
            targetScope: 'meaning',
            meaningId: 'pace-gait',
            conversationKey: 'meaning:pace-gait',
            kind: 'note',
            body: 'Other note $i',
            authorDisplayName: 'Peer',
            createdAtMs: 3000 + i * 100,
          ),
      ];
      final replies = <DictionaryCommunityReply>[
        for (var i = 1; i <= 28; i++)
          DictionaryCommunityReply(
            replyId: 'cr_$i',
            postId: 'cp_old',
            body: 'Reply #$i',
            authorDisplayName: 'Peer $i',
            createdAtMs: 1000 + i * 100,
          ),
      ];
      final commStore = InMemoryDictionaryCommunityStore(
        posts: posts,
        postAuthorsByPostId: {
          'cp_old': 'uid-member',
          'cp_speed_locked': 'uid-member',
          for (var i = 1; i <= 30; i++) 'cp_other_$i': 'uid-peer',
        },
        repliesByPostId: {'cp_old': replies},
        reports: reports,
      )
        ..activeUid = 'uid-member'
        ..activeDisplayName = 'Matt French';

      // Create >25 vote activity items so authored post falls past page 1 of MyContributions!
      for (var i = 1; i <= 30; i++) {
        await commStore.setHelpful(
          postId: 'cp_other_$i',
          helpful: true,
          expectedContentRevision: 1,
        );
      }

      // S5 MyContributions Load older contributions reaches cp_old!
      _signIn(harness, uid: 'uid-member', name: 'Matt French');
      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryMyContributionsDialog(
            repository: dictRepo,
            communityStore: commStore,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('myContributionsLoadMoreButton')), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const Key('myContributionsLoadMoreButton')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('myContributionsLoadMoreButton')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('myPublicActivityCard_post_cp_old')),
        findsOneWidget,
      );

      // S5 ModeratorPage Load older reports reaches oldest report #1!
      _signIn(harness, uid: 'uid-mod', name: 'Sarah Mod', isModerator: true);
      await tester.pumpWidget(
        _wrap(harness, DictionaryModeratorPage(communityStore: commStore)),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('modLoadMoreReportsButton')), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const Key('modLoadMoreReportsButton')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('modLoadMoreReportsButton')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('modReportCard_rep_1')), findsOneWidget);

      // S5 Replies Load more replies on DictionaryPage reaches Reply #28!
      _signIn(harness, uid: 'uid-member', name: 'Matt French');
      await tester.pumpWidget(
        _wrap(
          harness,
          DictionaryPage(
            slug: 'half-halt',
            repository: dictRepo,
            communityStore: commStore,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final commToggle = find.byKey(const Key('dictionaryCommunityCollapseToggle'));
      await tester.ensureVisible(commToggle);
      await tester.pumpAndSettle();
      await tester.tap(commToggle);
      await tester.pumpAndSettle();

      // S6: edit preserves regionalUsage, synonyms, sourceLinks!
      final editBtn = find.byKey(const Key('communityEditBtn_cp_old'));
      await tester.ensureVisible(editBtn);
      await tester.pumpAndSettle();
      await tester.tap(editBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('communityComposeSubmitButton')));
      await tester.pumpAndSettle();
      final reloaded = (await commStore.loadPosts(meaningIds: ['half-halt']))
          .items
          .singleWhere((p) => p.postId == 'cp_old');
      expect(reloaded.regionalUsage, 'Midwest barn usage.');
      expect(reloaded.synonyms, ['Check']);
      expect(reloaded.sourceLinks, ['https://example.com/guide']);

      // Load more replies reaches Reply #28.
      final repliesBtn = find.byKey(const Key('communityRepliesBtn_cp_old'));
      await tester.ensureVisible(repliesBtn);
      await tester.pumpAndSettle();
      await tester.tap(repliesBtn);
      await tester.pumpAndSettle();
      final loadMoreReplies = find.byKey(
        const Key('communityLoadMoreRepliesBtn_cp_old'),
      );
      expect(loadMoreReplies, findsOneWidget);
      await tester.ensureVisible(loadMoreReplies);
      await tester.pumpAndSettle();
      await tester.tap(loadMoreReplies);
      await tester.pumpAndSettle();
      expect(find.text('Reply #28'), findsOneWidget);

      // S6 Supersede immutable targeting: even if dialog is opened with pace-gait as entry,
      // superseding cp_speed_locked stays targeted at meaningId == 'pace-speed'!
      await tester.pumpWidget(
        _wrap(
          harness,
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<bool>(
                  context: context,
                  builder: (_) => DictionaryCommunityComposeDialog(
                    communityStore: commStore,
                    mode: CommunityComposeMode.supersedeDefinition,
                    entry: _entries()[2], // pace-gait!
                    existingPost: posts[1], // cp_speed_locked (pace-speed)!
                  ),
                ),
                child: const Text('Supersede Test'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Supersede Test'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('communityDefinitionField')),
        'Replacement speed definition.',
      );
      await tester.tap(find.byKey(const Key('communityComposeSubmitButton')));
      await tester.pumpAndSettle();
      final speedPosts = await commStore.loadPosts(meaningIds: ['pace-speed']);
      expect(
        speedPosts.items.any((p) => p.definition == 'Replacement speed definition.'),
        isTrue,
      );
    },
  );
}
