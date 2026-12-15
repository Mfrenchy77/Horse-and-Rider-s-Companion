// ignore_for_file: lines_longer_than_80_chars

import 'package:authentication_repository/authentication_repository.dart';
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_admin_page.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_models.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';

import '../support/app_test_harness.dart';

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

      // Launch Draft & Incorporate -> opens _EntryEditor with creditConsent banner + publishes communityPostIds!
      await tester.tap(find.byKey(const Key('adminIncorporatePostBtn_cp_cand')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('adminEditorLinkedCommunityBanner')),
        findsOneWidget,
      );
      expect(find.textContaining('Public credit consented'), findsOneWidget);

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
                  false),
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
}
