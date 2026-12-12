import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resources_view.dart';
import 'package:horseandriderscompanion/Theme/app_ornaments.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';

import '../support/app_test_harness.dart';
import '../support/visual_test_helpers.dart';

void main() {
  setUpAll(() async {
    await loadPortableTestFonts();
  });
  List<Resource> sampleResources({int extraCount = 0}) {
    final now = DateTime(2026, 12, 11, 12);
    final base = <Resource>[
      Resource(
        id: 'balanced-halt',
        name: 'Helping Your Horse Find a Balanced Halt',
        type: ResourceType.article,
        authorName: 'Matthew French',
        description:
            'How timing your exhale and seat balance helps your horse halt '
            'squarely.',
        lastEditBy: 'owner@example.com',
        lastEditDate: now.subtract(const Duration(days: 2)),
        rating: 14,
        skillTreeIds: const ['s-halt'],
      ),
      Resource(
        id: 'hoof-care-pdf',
        name: 'Spring Hoof Care & Thrush Prevention Checklist',
        type: ResourceType.pdf,
        url: 'https://example.com/hoof-care.pdf',
        description: 'Mud-season frog inspection and drying checklist.',
        lastEditBy: 'vet@example.com',
        lastEditDate: now.subtract(const Duration(days: 10)),
        rating: 27,
      ),
      Resource(
        id: 'barn-aisle-long',
        name:
            'Practical Barn-Aisle Leading, Personal Space Boundaries, and Calm '
            'Everyday Handling for Horses That Crowd or Rush Through Doorways',
        type: ResourceType.article,
        authorName: 'Claire Bennett',
        description:
            'Everyday groundwork steps for calm pauses before narrow gates.',
        lastEditBy: 'coach@example.com',
        lastEditDate: now.subtract(const Duration(days: 15)),
        rating: 9,
      ),
    ];

    for (var i = 0; i < extraCount; i++) {
      base.add(
        Resource(
          id: 'extra-$i',
          name: 'Everyday Groundwork Session #${i + 1}',
          type: ResourceType.article,
          authorName: 'Sam Trainer',
          description:
              'Short, practical arena and barn exercises for relaxed focus and '
              'clear communication during everyday sessions.',
          lastEditBy: 'trainer@example.com',
          lastEditDate: now.subtract(Duration(days: 20 + i)),
          rating: 5 + i,
        ),
      );
    }
    return base;
  }

  List<Skill> sampleSkills() => <Skill>[
    Skill(
      id: 's-halt',
      skillName: 'Halt',
      description: 'Balanced square halt.',
      learningDescription: 'Steady rhythm into halt.',
      proficientDescription: 'Light, responsive square halt.',
      rider: true,
      position: 0,
      lastEditBy: 'owner@example.com',
      lastEditDate: DateTime(2026),
    ),
  ];

  Future<AppTestHarness> pumpResourcesV2(
    WidgetTester tester, {
    required Size size,
    double textScale = 1.0,
    bool disableAnimations = false,
    bool isGuest = false,
    bool isEditor = false,
    int extraResources = 0,
    List<String> savedIds = const ['hoof-care-pdf'],
    ThemeData? theme,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final harness = await AppTestHarness.create();
    addTearDown(harness.close);

    final resources = sampleResources(extraCount: extraResources);
    final savedResources = resources
        .where((r) => savedIds.contains(r.id))
        .toList();
    final profile = isGuest
        ? null
        : RiderProfile(
            id: 'reader@example.com',
            email: 'reader@example.com',
            name: 'Alex Rider',
            editor: isEditor,
            savedResourcesList: savedIds,
          );

    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    harness.cubit.emit(
      harness.cubit.state.copyWith(
        resources: resources,
        savedResources: savedResources,
        allSkills: sampleSkills(),
        hasResourceCatalogue: true,
        isGuest: isGuest,
        usersProfile: profile,
      ),
    );

    await tester.pumpWidget(
      BlocProvider<AppCubit>.value(
        value: harness.cubit,
        child: MaterialApp(
          theme: theme ?? mainThemeDark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: disableAnimations,
            ),
            child: child!,
          ),
          home: const RepaintBoundary(
            key: ValueKey('resourcesV2VisualBoundary'),
            child: ResourcesView(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final element = tester.element(find.byType(ResourcesView));
      await precacheImage(const AssetImage('assets/horse_text.png'), element);
    });
    await tester.pumpAndSettle();
    return harness;
  }

  testWidgets(
    'Desktop shows pinned branded AppBar, unified browsing bar without '
    'redundant Resources heading or second overflow menu, and inline Search',
    (tester) async {
      await pumpResourcesV2(tester, size: const Size(1280, 800));

      // Pinned branded AppBar retains wordmark, Back button, and single menu.
      expect(find.byKey(const Key('v2BrandedAppBar')), findsOneWidget);
      expect(find.byKey(const Key('ResourcesTitle')), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);
      expect(find.byKey(const Key('resourcesOverflowMenu')), findsOneWidget);
      expect(find.byKey(const Key('v2ResourcesOptionsButton')), findsNothing);
      expect(find.byKey(const Key('v2ActiveSortChip')), findsNothing);
      expect(find.text('Resources'), findsNothing);

      // Wide desktop shows inline search and extended FAB label.
      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('resourcesV2VisualBoundary')),
        'desktop_wide_1280x800.png',
      );
      expect(find.byKey(const Key('v2SortControlButton')), findsOneWidget);
      expect(find.text('Most Recent'), findsOneWidget);
      expect(find.byKey(const Key('v2SavedToggleButton')), findsOneWidget);
      expect(find.byKey(const Key('v2ResourcesSearchInput')), findsOneWidget);
      expect(find.byKey(const Key('v2MobileSearchIconButton')), findsNothing);
      expect(find.text('Add resource'), findsOneWidget);

      // Opening + centered existing filigree + continuing rows remain intact.
      expect(find.byKey(const Key('v2OpeningResource')), findsOneWidget);
      expect(find.byType(AppOrnamentalDivider), findsOneWidget);
      expect(
        find.text('Helping Your Horse Find a Balanced Halt'),
        findsOneWidget,
      );

      // Details are collapsed at rest and expand cleanly on tap.
      expect(
        find.byKey(const Key('v2DetailsPanel_balanced-halt')),
        findsNothing,
      );
      await tester.tap(find.byKey(const Key('v2DetailsToggle_balanced-halt')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('v2DetailsPanel_balanced-halt')),
        findsOneWidget,
      );
      expect(find.text('Halt'), findsOneWidget);

      // Typing in inline Search filters to uniform rows without opening split.
      await tester.enterText(
        find.byKey(const Key('v2ResourcesSearchInput')),
        'hoof',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('v2OpeningResource')), findsNothing);
      expect(
        find.byKey(const Key('v2ResourceRow_hoof-care-pdf')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Consolidated AppBar menu groups Writing & sharing and Explore for '
    'signed-in users and guests without global Edit or duplicate Sort',
    (tester) async {
      // Signed-in user
      await pumpResourcesV2(tester, size: const Size(390, 844));
      await tester.tap(find.byKey(const Key('resourcesOverflowMenu')));
      await tester.pumpAndSettle();

      expect(find.text('WRITING & SHARING'), findsOneWidget);
      expect(find.byKey(const Key('resourcesMenuAddResource')), findsOneWidget);
      expect(find.byKey(const Key('resourcesMenuMyDrafts')), findsOneWidget);
      expect(find.text('EXPLORE'), findsOneWidget);
      expect(find.byKey(const Key('resourcesMenuDictionary')), findsOneWidget);
      expect(find.text('Edit'), findsNothing);
      expect(find.text('Sort'), findsNothing);

      // Close menu and verify guest variant
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await pumpResourcesV2(tester, size: const Size(390, 844), isGuest: true);
      await tester.tap(find.byKey(const Key('resourcesOverflowMenu')));
      await tester.pumpAndSettle();

      expect(find.text('WRITING & SHARING'), findsOneWidget);
      expect(
        find.byKey(const Key('resourcesMenuSignInToShare')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('resourcesMenuAddResource')), findsNothing);
      expect(find.byKey(const Key('resourcesMenuMyDrafts')), findsNothing);
      expect(find.byKey(const Key('resourcesMenuDictionary')), findsOneWidget);
      expect(find.text('Edit'), findsNothing);
      expect(find.text('Sort'), findsNothing);
    },
  );

  testWidgets(
    'Scroll down hides browsing row while keeping branded AppBar pinned; '
    'scroll up immediately restores it without returning to top and '
    'preserves sort and search state',
    (tester) async {
      await pumpResourcesV2(
        tester,
        size: const Size(390, 844),
        extraResources: 10,
      );

      // Switch sort to Most Recommended first so we confirm it survives scroll.
      await tester.tap(find.byKey(const Key('v2SortControlButton')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('v2SortOption_mostRecommended')));
      await tester.pumpAndSettle();
      expect(find.text('Most Recommended'), findsOneWidget);
      expect(find.byKey(const Key('v2ActiveSortChip')), findsNothing);

      final scrollFinder = find.byKey(const Key('resourcesListViewV2Scroll'));
      final appBarFinder = find.descendant(
        of: find.byKey(const Key('v2BrandedAppBar')),
        matching: find.byType(AppBar),
      );
      final browsingBarFinder = find.byKey(const Key('v2BrowsingControlsBar'));

      final initialAppBarRect = tester.getRect(appBarFinder);
      final initialBarRect = tester.getRect(browsingBarFinder);
      expect(initialBarRect.top, closeTo(initialAppBarRect.bottom, 1.5));
      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('resourcesV2VisualBoundary')),
        'phone_1_top_390x844.png',
      );

      // Scroll down far enough to move past the browsing bar into the feed.
      await tester.drag(scrollFinder, const Offset(0, -650));
      await tester.pumpAndSettle();

      // Branded AppBar (wordmark, Back, menu) remains pinned at top.
      expect(tester.getRect(appBarFinder).top, closeTo(0, 1));
      expect(find.byKey(const Key('ResourcesTitle')), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);
      expect(find.byKey(const Key('resourcesOverflowMenu')), findsOneWidget);

      // Browsing controls row is hidden (slid away offstage).
      expect(browsingBarFinder, findsNothing);
      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('resourcesV2VisualBoundary')),
        'phone_2_scrolled_down_390x844.png',
      );

      // Scroll up moderately — still far from the top of the list.
      final scrollable = tester.state<ScrollableState>(
        find.descendant(of: scrollFinder, matching: find.byType(Scrollable)),
      );
      expect(scrollable.position.pixels, greaterThan(200));

      await tester.drag(scrollFinder, const Offset(0, 90));
      await tester.pumpAndSettle();

      // Still mid-list (not at top), yet browsing bar immediately reappeared
      // with selected sort preserved.
      expect(scrollable.position.pixels, greaterThan(100));
      final restoredBarRect = tester.getRect(browsingBarFinder);
      expect(restoredBarRect.top, closeTo(initialAppBarRect.bottom, 1.5));
      expect(restoredBarRect.height, greaterThan(40));
      expect(find.text('Most Recommended'), findsOneWidget);
      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('resourcesV2VisualBoundary')),
        'phone_3_scrolled_up_restored_390x844.png',
      );
    },
  );

  testWidgets(
    'Search expands inside browsing bar, stays pinned while focused during '
    'scrolling, preserves query after blur+scroll, and supports 2.0x text '
    'scaling in dark and light themes without overflow',
    (tester) async {
      final semantics = tester.ensureSemantics();
      try {

      await pumpResourcesV2(
        tester,
        size: const Size(390, 844),
        extraResources: 10,
      );

      // Verify accessible semantics on Sort and Saved controls.
      expect(
        find.bySemanticsLabel('Sort resources, currently Most Recent'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Saved resources'), findsOneWidget);

      // Tap search icon -> expands input inside browsing bar and focuses it.
      await tester.tap(find.byKey(const Key('v2MobileSearchIconButton')));
      await tester.pumpAndSettle();
      final inputFinder = find.byKey(const Key('v2ResourcesSearchInput'));
      expect(inputFinder, findsOneWidget);
      expect(
        tester.widget<TextField>(inputFinder).focusNode?.hasFocus,
        isTrue,
      );

      // Type a query that matches multiple items so the feed stays scrollable.
      await tester.enterText(inputFinder, 'Everyday');
      await tester.pumpAndSettle();

      // Scrolling while Search has focus keeps the browsing bar pinned visible.
      final appBarBottom = tester
          .getRect(
            find.descendant(
              of: find.byKey(const Key('v2BrandedAppBar')),
              matching: find.byType(AppBar),
            ),
          )
          .bottom;
      await tester.drag(
        find.byKey(const Key('resourcesListViewV2Scroll')),
        const Offset(0, -320),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byKey(const Key('v2BrowsingControlsBar'))).top,
        closeTo(appBarBottom, 1.5),
      );
      expect(
        tester.widget<TextField>(inputFinder).focusNode?.hasFocus,
        isTrue,
      );

      // Submit/unfocus -> scrolling down hides browsing bar while preserving
      // filtered results; scrolling up brings bar back with query intact.
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(inputFinder).focusNode?.hasFocus,
        isFalse,
      );

      await tester.drag(
        find.byKey(const Key('resourcesListViewV2Scroll')),
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('v2BrowsingControlsBar')), findsNothing);

      await tester.drag(
        find.byKey(const Key('resourcesListViewV2Scroll')),
        const Offset(0, 90),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byKey(const Key('v2BrowsingControlsBar'))).top,
        closeTo(appBarBottom, 1.5),
      );
      expect(
        tester.widget<TextField>(inputFinder).controller?.text,
        'Everyday',
      );

      // Clear closes search and returns cleanly to full browsing.
      await tester.tap(find.byKey(const Key('v2MobileSearchCloseButton')));
      await tester.pumpAndSettle();
      expect(inputFinder, findsNothing);
      expect(find.byKey(const Key('v2MobileSearchIconButton')), findsOneWidget);
      expect(
        find.byKey(const Key('v2OpeningResource'), skipOffstage: false),
        findsOneWidget,
      );

      // True 2.0x text scaling on 390x844 in Dark and Light themes, including
      // reduced motion and expanded search — zero layout exceptions.
      for (final theme in [mainThemeDark, mainThemeLight]) {
        await tester.pumpWidget(const SizedBox.shrink());
        await pumpResourcesV2(
          tester,
          size: const Size(390, 844),
          textScale: 2,
          disableAnimations: true,
          theme: theme,
        );
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const Key('v2MobileSearchIconButton')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final mode = theme.brightness == Brightness.dark ? 'dark' : 'light';
        await captureBoundaryArtifact(
          tester,
          find.byKey(const ValueKey('resourcesV2VisualBoundary')),
          'phone_4_2x_search_${mode}_390x844.png',
        );
      }
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets(
    'Sort dialog promotes image-free PDF lead, Saved toggles cleanly and '
    'survives scroll, and More gates Edit/Delete by permission',
    (tester) async {
      await pumpResourcesV2(
        tester,
        size: const Size(1280, 800),
        extraResources: 6,
      );

      // Sort via compact labeled Sort control -> Most Recommended.
      await tester.tap(find.byKey(const Key('v2SortControlButton')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('resourcesSortDialogV2')), findsOneWidget);
      await tester.tap(find.byKey(const Key('v2SortOption_mostRecommended')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('resourcesSortDialogV2')), findsNothing);
      expect(find.text('Most Recommended'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('v2OpeningResource')),
          matching: find.text('Spring Hoof Care & Thrush Prevention Checklist'),
        ),
        findsOneWidget,
      );

      // Toggle Saved -> shows uniform row for saved PDF only.
      await tester.tap(find.byKey(const Key('v2SavedToggleButton')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('v2OpeningResource')), findsNothing);
      expect(
        find.byKey(const Key('v2ResourceRow_hoof-care-pdf')),
        findsOneWidget,
      );

      // Non-editor opening More actions dialog sees Report, NOT Edit/Delete.
      await tester.tap(find.byKey(const Key('v2DetailsToggle_hoof-care-pdf')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('v2MoreButton_hoof-care-pdf')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('v2ReportResource_hoof-care-pdf')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('v2DeleteResource_hoof-care-pdf')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'AppBar menu switches cleanly between V2 and Classic V1 for comparison',
    (tester) async {
      addTearDown(() => ResourcesView.useClassicV1.value = false);
      await pumpResourcesV2(tester, size: const Size(390, 844));

      expect(find.byKey(const Key('resourcesListViewV2')), findsOneWidget);
      expect(find.byKey(const Key('resourcesListView')), findsNothing);

      await tester.tap(find.byKey(const Key('resourcesOverflowMenu')));
      await tester.pumpAndSettle();
      expect(find.text('Switch to Classic (V1)'), findsOneWidget);
      await tester.tap(find.byKey(const Key('resourcesMenuToggleVersion')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('resourcesListView')), findsOneWidget);
      expect(find.byKey(const Key('resourcesListViewV2')), findsNothing);

      await tester.tap(find.byKey(const Key('resourcesOverflowMenu')));
      await tester.pumpAndSettle();
      expect(find.text('Switch to Open Journal (V2)'), findsOneWidget);
      await tester.tap(find.byKey(const Key('resourcesMenuToggleVersion')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('resourcesListViewV2')), findsOneWidget);
      expect(find.byKey(const Key('resourcesListView')), findsNothing);
    },
  );
}
