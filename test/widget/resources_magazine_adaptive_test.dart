import 'package:authentication_repository/authentication_repository.dart'
    as auth;
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/App/Routes/routes.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_view.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_reader_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_item.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_magazine_card.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Widgets/resource_rating_buttons.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_web_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resources_page.dart';
import 'package:horseandriderscompanion/Settings/settings_controller.dart';
import 'package:horseandriderscompanion/Settings/settings_controller_scope.dart';
import 'package:horseandriderscompanion/Settings/settings_service.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';

import '../support/app_test_harness.dart';
import '../support/visual_test_helpers.dart';

void main() {
  setUpAll(() async {
    await loadPortableTestFonts();
  });

  List<Resource> buildSampleCatalogue() {
    final base = DateTime(2026, 12, 10, 12);
    return <Resource>[
      Resource(
        id: 'art-lead',
        type: ResourceType.article,
        name: 'Supple Shoulder-In and Straightness Guide',
        authorName: 'Morgan Trainer',
        description:
            'Readable step-by-step exercises for building steady bend '
            'and rhythm.',
        content: r'[{"insert":"Article body on straightness\n"}]',
        contentFormat: 'quill_delta_v1',
        rating: 12,
        numberOfRates: 4,
        lastEditBy: 'morgan@example.com',
        lastEditDate: base.add(const Duration(hours: 6)),
        skillTreeIds: const ['s-halt'],
        thumbnail: '',
      ),
      Resource(
        id: 'web-lead',
        type: ResourceType.link,
        name: 'Equine Conditioning Fundamentals for Trail & Arena Horses',
        sourceName: 'Practical Horsemanship',
        description: 'Structured weekly fitness building without sourness.',
        url: 'https://example.com/conditioning',
        rating: 8,
        numberOfRates: 3,
        lastEditBy: 'other@example.com',
        lastEditDate: base.add(const Duration(hours: 5)),
      ),
      Resource(
        id: 'pdf-guide',
        type: ResourceType.pdf,
        name: 'Barn Pre-Purchase & Hoof Balance Printable Checklist',
        sourceName: 'Barn Field Manual',
        description:
            'Image-free printable checklist for farrier and vet visits.',
        url: 'https://example.com/hoof-checklist.pdf',
        rating: 5,
        numberOfRates: 2,
        lastEditBy: 'other@example.com',
        lastEditDate: base.add(const Duration(hours: 4)),
      ),
      Resource(
        id: 'yt-video',
        type: ResourceType.link,
        name: 'Groundwork Backing & Trailer Loading Calibration',
        sourceName: 'YouTube Demo',
        description: 'Quiet pressure-release timing near the trailer ramp.',
        url: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
        rating: 3,
        numberOfRates: 1,
        lastEditBy: 'other@example.com',
        lastEditDate: base.add(const Duration(hours: 3)),
      ),
      Resource(
        id: 'long-title-support',
        type: ResourceType.externalArticle,
        name:
            'Understanding Rein-Back Footfall Patterns, Hindquarter '
            'Engagement, and Calm Vocal Cues Across Disciplines Without '
            'Hastening',
        sourceName: 'All-Around Horsemanship',
        description: 'Long title and extended summary stress check.',
        url: 'https://example.com/rein-back-study',
        rating: 1,
        numberOfRates: 1,
        lastEditBy: 'other@example.com',
        lastEditDate: base.add(const Duration(hours: 2)),
      ),
      for (var i = 1; i <= 6; i++)
        Resource(
          id: 'sup-$i',
          type: ResourceType.link,
          name: 'Supporting Horsemanship Exercise $i',
          sourceName: 'Arena Notes',
          description:
              'Practical gymnastic exercise $i for balance and rhythm.',
          url: 'https://example.com/sup-$i',
          rating: 1,
          numberOfRates: 1,
          lastEditBy: 'other@example.com',
          lastEditDate: base.subtract(Duration(hours: i)),
        ),
    ];
  }

  Future<({AppTestHarness harness, GoRouter router, List<MethodCall> launches})>
  pumpShell(
    WidgetTester tester, {
    required Size size,
    double textScale = 1.0,
    bool isGuest = false,
    ThemeData? theme,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final launches = <MethodCall>[];
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(channel, (call) async {
        launches.add(call);
        return true;
      });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final harness = await AppTestHarness.create();
    addTearDown(harness.close);
    final settings = SettingsController(SettingsService());
    await settings.loadSettings();
    addTearDown(settings.dispose);

    final resources = buildSampleCatalogue();
    final rider = RiderProfile(
      id: 'morgan@example.com',
      name: 'Morgan',
      email: 'morgan@example.com',
      savedResourcesList: const ['pdf-guide', 'yt-video'],
    );
    harness.cubit.emit(
      harness.cubit.state.copyWith(
        isGuest: isGuest,
        status: isGuest ? AppStatus.unauthenticated : AppStatus.authenticated,
        user: isGuest
            ? auth.User.empty
            : const auth.User(
                id: 'morgan',
                email: 'morgan@example.com',
                name: 'Morgan',
                isGuest: false,
                emailVerified: true,
              ),
        usersProfile: isGuest ? null : rider,
        isEdit: !isGuest,
        resources: resources,
        savedResources: [resources[2], resources[3]],
        hasResourceCatalogue: true,
        pageStatus: AppPageStatus.loaded,
        allSkills: [
          Skill(
            id: 's-halt',
            skillName: 'Halt',
            description: 'Square halt.',
            learningDescription: 'Steady rhythm.',
            proficientDescription: 'Light halt.',
            rider: true,
            position: 0,
            lastEditBy: 'morgan@example.com',
            lastEditDate: DateTime(2026),
          ),
        ],
      ),
    );

    final router = Routes().router(
      settingsContoller: settings,
      appCubit: harness.cubit,
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      SettingsControllerScope(
        controller: settings,
        child: BlocProvider<AppCubit>.value(
          value: harness.cubit,
          child: MaterialApp.router(
            theme: theme ?? mainThemeDark,
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(textScale),
              ),
              child: child!,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    router.go(ResourcesPage.path);
    await tester.pumpAndSettle();
    return (harness: harness, router: router, launches: launches);
  }

  testWidgets(
    'Adaptive magazine layout breaks cleanly across 390, 900, 1280, 1440, '
    'and 1920px, preserves scroll and selection across resizes, and falls '
    'back inline at 1440px 2.0x text',
    (tester) async {
      final ctx = await pumpShell(tester, size: const Size(1920, 1080));

      // 1920px aligns to 1600px workspace: 2-col lead + 3-col supporting row.
      final cards1920 = tester
          .widgetList<ResourceMagazineCard>(find.byType(ResourceMagazineCard))
          .toList();
      expect(cards1920.length, 11);
      expect(cards1920[0].variant, ResourceMagazineCardVariant.lead);
      expect(cards1920[1].variant, ResourceMagazineCardVariant.lead);
      expect(cards1920[2].variant, ResourceMagazineCardVariant.supporting);

      final lead0 = tester.getRect(find.byKey(const ValueKey('mag_art-lead')));
      final lead1 = tester.getRect(find.byKey(const ValueKey('mag_web-lead')));
      expect(lead0.top, closeTo(lead1.top, 0.5));
      expect(lead1.left, greaterThan(lead0.right));
      expect(lead0.left, greaterThanOrEqualTo(160));
      expect(lead1.right, lessThanOrEqualTo(1760));

      final sup0 = tester.getRect(find.byKey(const ValueKey('mag_pdf-guide')));
      final sup1 = tester.getRect(find.byKey(const ValueKey('mag_yt-video')));
      final sup2 = tester.getRect(
        find.byKey(const ValueKey('mag_long-title-support')),
      );
      expect(sup0.top, closeTo(sup1.top, 0.5));
      expect(sup1.top, closeTo(sup2.top, 0.5));

      // FAB right edge aligns inside 1600px workspace.
      final fabRect = tester.getRect(find.byType(FloatingActionButton));
      expect(fabRect.right, lessThanOrEqualTo(1760));
      expect(fabRect.right, greaterThan(1680));

      // Scroll slightly, then open Details side pane at 1440x900: scroll and
      // coral selection state persist without duplicate Edit/Delete in Details.
      tester.view.physicalSize = const Size(1440, 900);
      await tester.pumpAndSettle();
      final scrollable = tester.state<ScrollableState>(
        find.descendant(
          of: find.byKey(const Key('resourcesListScrollView')),
          matching: find.byType(Scrollable),
        ),
      );
      scrollable.position.jumpTo(120);
      await tester.pump();
      expect(scrollable.position.pixels, closeTo(120, 0.5));

      await tester.tap(
        find.byKey(const Key('resourceDetailsToggle_art-lead')),
      );
      await tester.pumpAndSettle();
      expect(scrollable.position.pixels, closeTo(120, 0.5));
      expect(
        find.byKey(const ValueKey('sideDetails_art-lead')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('resourceSelectedBadge_art-lead')),
        findsOneWidget,
      );
      expect(find.byType(ResourceRatingButtons), findsOneWidget);
      // Single overflow button per resource: zero inside ResourceDetailsPane.
      expect(
        find.descendant(
          of: find.byKey(const Key('resourceDetailsPanel_art-lead')),
          matching: find.byIcon(Icons.more_vert),
        ),
        findsNothing,
      );

      // Resize down to 1280 & 900: inline Details below band keeps selection
      // and scroll offset without Reset.
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('inlineDetails_art-lead')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('sideDetails_art-lead')),
        findsNothing,
      );
      expect(scrollable.position.pixels, closeTo(120, 0.5));

      tester.view.physicalSize = const Size(900, 900);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('inlineDetails_art-lead')),
        findsOneWidget,
      );

      // Narrow below 900px: full-bleed ResourcesItem keeps selection expanded.
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(find.byType(ResourceMagazineCard), findsNothing);
      expect(find.byType(ResourcesItem), findsWidgets);
      expect(
        find.byKey(const Key('resourceDetailsPanel_art-lead')),
        findsOneWidget,
      );

      // Back up to 1440px: restores sticky right side pane for art-lead.
      tester.view.physicalSize = const Size(1440, 900);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('sideDetails_art-lead')),
        findsOneWidget,
      );

      // Press Close inside Details pane: closes and returns focus to toggle.
      await tester.tap(find.byKey(const Key('resourceDetailsClose_art-lead')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('resourceDetailsPanel_art-lead')),
        findsNothing,
      );
      final toggleBtn = find.byKey(const Key('resourceDetailsToggle_art-lead'));
      expect(
        FocusScope.of(tester.element(toggleBtn)).focusedChild,
        isNotNull,
      );

      // Escape key path inside Details pane also closes & restores focus.
      await tester.tap(toggleBtn);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('resourceDetailsPanel_art-lead')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('resourceDetailsOpen_art-lead')));
      // Verify direct-open article pushed ArticleReaderPage, then Back returns
      // cleanly to Resources with shell Back preserved.
      await tester.pumpAndSettle();
      expect(find.byType(ArticleReaderPage), findsOneWidget);
      await tester.tap(find.byKey(const Key('desktopTopNavBackButton')));
      await tester.pumpAndSettle();
      expect(
        ctx.router.routeInformationProvider.value.uri.path,
        ResourcesPage.path,
      );

      // Focus inside side pane and press Escape to close & restore focus.
      final closeFinder = find.byKey(
        const Key('resourceDetailsClose_art-lead'),
      );
      await tester.ensureVisible(closeFinder);
      Focus.of(
        tester.element(
          find.descendant(of: closeFinder, matching: find.byType(Icon)),
        ),
      ).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('resourceDetailsPanel_art-lead')),
        findsNothing,
      );
      expect(
        FocusScope.of(tester.element(toggleBtn)).focusedChild,
        isNotNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Direct card clicks follow openResourceDirect policy and filter/sort '
    'changes prune stale selection without hijack or errors',
    (tester) async {
      final ctx = await pumpShell(
        tester,
        size: const Size(1440, 900),
        theme: mainThemeLight,
      );

      // Light theme renders ✓ Selected and coral border on selected card.
      await tester.tap(
        find.byKey(const Key('resourceDetailsToggle_art-lead')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('resourceSelectedBadge_art-lead')),
        findsOneWidget,
      );

      // Switching sort to Saved prunes art-lead (unsaved) cleanly.
      await tester.tap(find.byKey(const Key('resourcesOverflowMenu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Saved').last, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('sideDetails_art-lead')), findsNothing);
      expect(find.byKey(const ValueKey('mag_pdf-guide')), findsOneWidget);
      expect(find.byKey(const ValueKey('mag_yt-video')), findsOneWidget);

      // Tapping PDF / YouTube cards opens externally via openResource.
      await tester.tap(
        find.text('Barn Pre-Purchase & Hoof Balance Printable Checklist'),
      );
      await tester.pumpAndSettle();
      expect(ctx.launches.length, 1);

      await tester.tap(
        find.text('Groundwork Backing & Trailer Loading Calibration'),
      );
      await tester.pumpAndSettle();
      expect(ctx.launches.length, 2);
      expect(
        find.byKey(const ValueKey('resourceActions_pdf-guide')),
        findsOneWidget,
      );

      // Guest hides owner Edit/Delete and Report actions.
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpShell(tester, size: const Size(1440, 900), isGuest: true);
      expect(find.byIcon(Icons.more_vert), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Direct tap on standard web link pushes ResourceWebPage and Back returns',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final harness = await AppTestHarness.create();
      addTearDown(harness.close);
      final webLink = Resource(
        id: 'web-lead',
        type: ResourceType.link,
        name: 'Equine Conditioning Fundamentals',
        sourceName: 'Practical Horsemanship',
        description: 'Structured weekly fitness building without sourness.',
        url: 'https://example.com/conditioning',
        lastEditDate: DateTime(2026),
      );
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, __) => Scaffold(
              body: ResourceMagazineCard(
                resource: webLink,
                variant: ResourceMagazineCardVariant.lead,
                selected: false,
                onToggleDetails: () {},
              ),
            ),
          ),
          GoRoute(
            path: '/web/:url/:title',
            name: ResourceWebPage.name,
            builder: (_, state) => Scaffold(
              body: Text('Web: ${state.pathParameters['title']}'),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        BlocProvider<AppCubit>.value(
          value: harness.cubit,
          child: MaterialApp.router(theme: mainThemeDark, routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Equine Conditioning Fundamentals'));
      await tester.pumpAndSettle();
      expect(
        find.text('Web: Equine Conditioning Fundamentals'),
        findsOneWidget,
      );
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('Equine Conditioning Fundamentals'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '1440px at 2.0x system text falls back to inline Details cleanly',
    (tester) async {
      await pumpShell(tester, size: const Size(1440, 900), textScale: 2);
      await tester.tap(
        find.byKey(const Key('resourceDetailsToggle_art-lead')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('sideDetails_art-lead')), findsNothing);
      expect(
        find.byKey(const ValueKey('inlineDetails_art-lead')),
        findsOneWidget,
      );
      expect(find.byType(NavigationView), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
