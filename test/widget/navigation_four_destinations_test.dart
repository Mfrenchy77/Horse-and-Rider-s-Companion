import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:authentication_repository/authentication_repository.dart'
    as auth;
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/App/Routes/routes.dart';
import 'package:horseandriderscompanion/CommonWidgets/appbar_title.dart';
import 'package:horseandriderscompanion/CommonWidgets/nav_svg_icon.dart';
import 'package:horseandriderscompanion/CommonWidgets/shell_page_toolbar.dart';
import 'package:horseandriderscompanion/CommonWidgets/themed_app_bar.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_page.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_shell_scope.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_view.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/guest_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/Guest/guest_profile.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/HorseProfile/horse_profile_page.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/RiderProfile/profile_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_editor_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_reader_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_recovery.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_service.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_comment_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resources_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resources_view.dart';
import 'package:horseandriderscompanion/MainPages/SkillTree/skill_tree_page.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_view.dart';
import 'package:horseandriderscompanion/Settings/settings_controller.dart';
import 'package:horseandriderscompanion/Settings/settings_controller_scope.dart';
import 'package:horseandriderscompanion/Settings/settings_service.dart';
import 'package:horseandriderscompanion/Settings/settings_view.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Theme/classic_blue_gray.dart';
import 'package:horseandriderscompanion/Theme/surface_gradients.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';
import 'package:horseandriderscompanion/Utilities/SharedPreferences/shared_prefs.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_banners/super_banners.dart';

import '../support/visual_test_helpers.dart';

class _MockAuthRepo extends Mock implements auth.AuthenticationRepository {}

class _MockMessagesRepo extends Mock implements MessagesRepository {}

class _MockSkillRepo extends Mock implements SkillTreeRepository {}

class _MockResourcesRepo extends Mock implements ResourcesRepository {}

class _MockRiderRepo extends Mock implements RiderProfileRepository {}

class _MockHorseRepo extends Mock implements HorseProfileRepository {}

class _MemoryRecovery implements ArticleRecoveryStore {
  final records = <String, ArticleRecoveryRecord>{};

  String _key(String uid, String id) => '$uid/$id';

  @override
  Future<ArticleRecoveryRecord?> read(String uid, String id) async =>
      records[_key(uid, id)];

  @override
  Future<void> write(ArticleRecoveryRecord r) async {
    records[_key(r.draft.draftOwnerUid, r.draft.draftId)] = r;
  }

  @override
  Future<void> remove(String uid, String id) async {
    records.remove(_key(uid, id));
  }

  @override
  Future<void> clearAccount(String uid) async {
    records.removeWhere((_, r) => r.draft.draftOwnerUid == uid);
  }

  @override
  Future<bool> hasDirty(String uid) async =>
      records.values.any((r) => r.draft.draftOwnerUid == uid && r.isDirty);

  @override
  Future<List<ArticleRecoveryRecord>> list(String uid) async =>
      records.values.where((r) => r.draft.draftOwnerUid == uid).toList();
}

class _TestArticleStore implements ArticleStore {
  final drafts = <String, ResourceDraft>{};
  bool offline = false;
  Completer<void>? saveGate;
  int nextId = 0;
  int saveCount = 0;

  @override
  String newId() => 'draft-${++nextId}';

  @override
  Future<ResourceDraft?> get(String id) async {
    if (offline) throw StateError('offline');
    return drafts[id];
  }

  @override
  Future<Resource?> getPublished(String id) async => null;

  @override
  Future<void> deleteDraft(String id) async {
    drafts.remove(id);
  }

  @override
  Stream<List<ResourceDraft>> watchMine(String uid) =>
      Stream.value(drafts.values.where((d) => d.draftOwnerUid == uid).toList());

  @override
  Future<void> save(ResourceDraft d, {required int expectedRevision}) async {
    if (saveGate != null) {
      await saveGate!.future;
    }
    if (offline) throw StateError('offline');
    drafts[d.draftId] = d.copyWith(draftRevision: expectedRevision + 1);
    saveCount++;
  }

  @override
  Future<String> publish(
    String draftId,
    int expectedRevision,
    String operationId, {
    int expectedArticleRevision = 0,
  }) async => 'published-$draftId';
}

double _relativeLuminance(Color color) {
  double linearize(double channel) => channel <= 0.03928
      ? channel / 12.92
      : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * linearize(color.r) +
      0.7152 * linearize(color.g) +
      0.0722 * linearize(color.b);
}

double _contrastRatio(Color fg, Color bg) {
  final composited = Color.alphaBlend(fg, bg);
  final l1 = _relativeLuminance(composited);
  final l2 = _relativeLuminance(bg);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  setUpAll(() async {
    await loadPortableTestFonts();
  });

  late _MockAuthRepo authRepo;
  late _MockMessagesRepo messagesRepo;
  late _MockSkillRepo skillRepo;
  late _MockResourcesRepo resourcesRepo;
  late _MockRiderRepo riderRepo;
  late _MockHorseRepo horseRepo;
  late SkillTreeV2Repository v2Repo;
  late AppCubit appCubit;
  late SettingsController settingsController;

  Future<void> pumpFrames(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefs().init();
    SkillTreeV2View.resetPreviewStoreForTest();
    settingsController = SettingsController(SettingsService());
    await settingsController.loadSettings();

    authRepo = _MockAuthRepo();
    messagesRepo = _MockMessagesRepo();
    skillRepo = _MockSkillRepo();
    resourcesRepo = _MockResourcesRepo();
    riderRepo = _MockRiderRepo();
    horseRepo = _MockHorseRepo();
    v2Repo = SkillTreeV2Repository(
      store: InMemorySkillTreeV2Store(
        families: const [
          SkillFamily(
            id: 'rider.in_hand.haltering_leading',
            subject: SkillSubject.rider,
            realm: SkillCategory.In_Hand,
            name: 'Haltering & Leading',
            description: 'Safe haltering and leading.',
          ),
        ],
        skills: const [
          CurriculumSkill(
            id: 'v2-leading',
            subject: SkillSubject.rider,
            realm: SkillCategory.In_Hand,
            familyId: 'rider.in_hand.haltering_leading',
            name: 'Leading',
            summary: 'Lead calmly and safely.',
            purpose: 'Build safe ground habits.',
            availableLevels: [DifficultyState.Introductory],
            levels: {
              DifficultyState.Introductory: SkillLevelDefinition(
                overview: 'Leading safely',
                learning: 'Practice',
                proficient: 'Reliable',
              ),
            },
          ),
        ],
      ),
    );

    when(() => authRepo.currentUser).thenReturn(auth.User.empty);
    when(() => authRepo.user).thenAnswer((_) => Stream<auth.User?>.value(null));
    when(() => skillRepo.getSkills()).thenAnswer((_) => Stream.value(const []));
    when(
      () => resourcesRepo.getResources(),
    ).thenAnswer((_) => Stream.value(const []));
    when(
      () => resourcesRepo.getResourcesForSkill(skillId: any(named: 'skillId')),
    ).thenAnswer((_) => Stream.value(const []));

    appCubit = AppCubit(
      messagesRepository: messagesRepo,
      skillTreeRepository: skillRepo,
      resourcesRepository: resourcesRepo,
      horseProfileRepository: horseRepo,
      riderProfileRepository: riderRepo,
      authenticationRepository: authRepo,
    );
  });

  tearDown(() async {
    await appCubit.close();
    settingsController.dispose();
  });

  Widget buildApp(
    GoRouter router, {
    ThemeData? theme,
    double textScale = 1.0,
    EdgeInsets viewPadding = EdgeInsets.zero,
  }) {
    return SettingsControllerScope(
      controller: settingsController,
      child: MultiRepositoryProvider(
        providers: [
          RepositoryProvider<auth.AuthenticationRepository>.value(
            value: authRepo,
          ),
          RepositoryProvider<MessagesRepository>.value(value: messagesRepo),
          RepositoryProvider<SkillTreeRepository>.value(value: skillRepo),
          RepositoryProvider<ResourcesRepository>.value(value: resourcesRepo),
          RepositoryProvider<RiderProfileRepository>.value(value: riderRepo),
          RepositoryProvider<HorseProfileRepository>.value(value: horseRepo),
          RepositoryProvider<SkillTreeV2Repository>.value(value: v2Repo),
        ],
        child: BlocProvider<AppCubit>.value(
          value: appCubit,
          child: MaterialApp.router(
            debugShowCheckedModeBanner: false,
            theme: theme ?? mainThemeDark,
            localizationsDelegates: const [
              quill.FlutterQuillLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            builder: (context, child) {
              final mq = MediaQuery.of(context);
              return MediaQuery(
                data: mq.copyWith(
                  textScaler: TextScaler.linear(textScale),
                  padding: viewPadding,
                  viewPadding: viewPadding,
                ),
                child: RepaintBoundary(
                  key: const ValueKey('fourNavShot'),
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: AppTokens.maxTextScale,
                    child: child!,
                  ),
                ),
              );
            },
            routerConfig: router,
          ),
        ),
      ),
    );
  }

  testWidgets(
    'Phone 4-destination bottom nav shows fixed labels in order, handles '
    'safe-area insets and 2.0x system text (clamped to 1.2x in bar), and '
    'uses Horse label in horse mode',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final router = Routes().router(
        settingsContoller: settingsController,
        appCubit: appCubit,
      );
      addTearDown(router.dispose);

      // Seed sample resources so screenshot captures show populated content.
      final sampleResources = [
        Resource(
          id: 'res-halt',
          name: 'Helping Your Horse Find a Balanced Halt',
          description:
              'Build a calm, square halt from walk with clear seat and '
              'breath cues before asking from trot.',
          type: ResourceType.article,
          lastEditBy: 'Matthew French',
          lastEditDate: DateTime.utc(2026, 12, 10),
          rating: 4,
        ),
        Resource(
          id: 'res-lead',
          name: 'Leading Safely Through Narrow Gates',
          description:
              'Practical spacing and body-position habits for everyday '
              'handling at the barn and on the trail.',
          type: ResourceType.link,
          url: 'https://example.com/leading-gates',
          lastEditBy: 'Sarah Chen',
          lastEditDate: DateTime.utc(2026, 12, 9),
          rating: 2,
        ),
      ];
      when(
        () => resourcesRepo.getResources(),
      ).thenAnswer((_) => Stream.value(sampleResources));
      appCubit.emit(appCubit.state.copyWith(resources: sampleResources));

      // Dark 1.0x with iPhone bottom safe-area inset (34px).
      await tester.pumpWidget(
        buildApp(router, viewPadding: const EdgeInsets.only(bottom: 34)),
      );
      await pumpFrames(tester);

      final bar = tester.widget<BottomNavigationBar>(
        find.byType(BottomNavigationBar),
      );
      expect(bar.type, BottomNavigationBarType.fixed);
      expect(bar.items.map((item) => item.label).toList(), [
        'Profile',
        'Skill Tree',
        'Resources',
        'Dictionary',
      ]);
      expect(bar.currentIndex, 0);
      expect(
        find.byWidgetPredicate(
          (w) => w is NavSvgIcon && w.assetPath == NavIconAssets.riderSelected,
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is NavSvgIcon &&
              w.assetPath == NavIconAssets.riderSkillDeselected,
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is NavSvgIcon &&
              w.assetPath == NavIconAssets.resourcesDeselected,
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is NavSvgIcon &&
              w.assetPath == NavIconAssets.dictionaryDeselected,
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      // Tap Dictionary tab -> switches to Branch 3 and updates AppCubit.
      await tester.tap(find.text('Dictionary'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await pumpFrames(tester);
      expect(
        tester
            .widget<BottomNavigationBar>(find.byType(BottomNavigationBar))
            .currentIndex,
        3,
      );
      expect(appCubit.state.index, 3);
      expect(find.byType(DictionaryPage), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is NavSvgIcon && w.assetPath == NavIconAssets.riderDeselected,
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is NavSvgIcon &&
              w.assetPath == NavIconAssets.dictionarySelected,
        ),
        findsOneWidget,
      );

      // Switch to Skill Tree tab -> Rider Skill SVG becomes selected.
      await tester.tap(find.text('Skill Tree'));
      await pumpFrames(tester);
      expect(appCubit.state.index, 1);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is NavSvgIcon &&
              w.assetPath == NavIconAssets.riderSkillSelected,
        ),
        findsOneWidget,
      );

      // Switch to Resources tab for populated visual captures.
      await tester.tap(find.text('Resources'));
      await pumpFrames(tester);
      expect(appCubit.state.index, 2);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is NavSvgIcon && w.assetPath == NavIconAssets.resourcesSelected,
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is NavSvgIcon &&
              w.assetPath == NavIconAssets.riderSkillDeselected,
        ),
        findsOneWidget,
      );

      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('fourNavShot')),
        'phone_nav_dark_1x_390x844.png',
      );

      // Verify Horse mode label is "Horse" (not "Horse Profile").
      appCubit.emit(
        appCubit.state.copyWith(
          isForRider: false,
          horseId: 'atlas',
          horseProfile: HorseProfile(id: 'atlas', name: 'Atlas'),
        ),
      );
      await pumpFrames(tester);
      expect(
        tester
            .widget<BottomNavigationBar>(find.byType(BottomNavigationBar))
            .items
            .first
            .label,
        'Horse',
      );
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is NavSvgIcon && w.assetPath == NavIconAssets.horseDeselected,
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is NavSvgIcon &&
              w.assetPath == NavIconAssets.horseSkillDeselected,
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is NavSvgIcon && w.assetPath == NavIconAssets.resourcesSelected,
        ),
        findsOneWidget,
      );
      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('fourNavShot')),
        'phone_nav_horse_dark_1x_390x844.png',
      );

      // Reset to Rider mode and verify Light theme at 1.0x and 2.0x (1.2x bar).
      appCubit.emit(appCubit.state.copyWith(isForRider: true));
      await tester.pumpWidget(
        buildApp(
          router,
          theme: mainThemeLight,
          viewPadding: const EdgeInsets.only(bottom: 34),
        ),
      );
      await pumpFrames(tester);
      expect(tester.takeException(), isNull);

      // Verify exact WCAG AA contrast across every stop & all four tab slots:
      // - Selected label (#FFFFFF) >= 4.5:1 against gradient
      // - Unselected label/icon (#E4EEF2) >= 4.5:1 against gradient
      // - Selected dark terracotta icon (#7A3025) >= 4.5:1 on light coral pill
      // - Light coral pill (#F4D9D2) >= 3.0:1 against gradient
      final lightBar = tester.widget<BottomNavigationBar>(
        find.byType(BottomNavigationBar),
      );
      final selectedLabelColor = lightBar.selectedItemColor!;
      final unselectedColor = lightBar.unselectedItemColor!;
      expect(
        _contrastRatio(ClassicBlueGray.selectedInk, ClassicBlueGray.selected),
        greaterThanOrEqualTo(4.5),
      );
      for (final t in const [0.0, 0.125, 0.375, 0.625, 0.875, 1.0]) {
        final bg = Color.lerp(
          ClassicBlueGray.bottomNavStart,
          ClassicBlueGray.bottomNavEnd,
          t,
        )!;
        expect(
          _contrastRatio(selectedLabelColor, bg),
          greaterThanOrEqualTo(4.5),
          reason: 'Selected label contrast failed at gradient t=$t',
        );
        expect(
          _contrastRatio(unselectedColor, bg),
          greaterThanOrEqualTo(4.5),
          reason: 'Unselected color contrast failed at gradient t=$t',
        );
        expect(
          _contrastRatio(ClassicBlueGray.selected, bg),
          greaterThanOrEqualTo(3.0),
          reason: 'Selected pill contrast failed at gradient t=$t',
        );
      }

      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('fourNavShot')),
        'phone_nav_light_1x_390x844.png',
      );

      // Verify Tab 0 (Profile) at the lightest left end of the gradient.
      await tester.tap(
        find.descendant(
          of: find.byType(BottomNavigationBar),
          matching: find.text('Profile'),
        ),
      );
      await pumpFrames(tester);
      expect(appCubit.state.index, 0);
      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('fourNavShot')),
        'phone_nav_light_tab0_1x_390x844.png',
      );

      // Verify Light theme at true 2.0x system text (1.2x nav ceiling).
      await tester.tap(
        find.descendant(
          of: find.byType(BottomNavigationBar),
          matching: find.text('Resources'),
        ),
      );
      await pumpFrames(tester);
      await tester.pumpWidget(
        buildApp(
          router,
          theme: mainThemeLight,
          textScale: 2,
          viewPadding: const EdgeInsets.only(bottom: 34),
        ),
      );
      await pumpFrames(tester);
      expect(tester.takeException(), isNull);
      final lightBar2x = tester.widget<BottomNavigationBar>(
        find.byType(BottomNavigationBar),
      );
      expect(lightBar2x.selectedFontSize, closeTo(14.4, 0.01));
      expect(lightBar2x.unselectedFontSize, closeTo(14.4, 0.01));
      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('fourNavShot')),
        'phone_nav_light_2x_390x844.png',
      );

      // Verify true 2.0x system text scaling clamps bottom nav to 1.2x with
      // zero overflow and keeps all 4 labels visible.
      await tester.pumpWidget(
        buildApp(
          router,
          theme: mainThemeDark,
          textScale: 2,
          viewPadding: const EdgeInsets.only(bottom: 34),
        ),
      );
      await pumpFrames(tester);
      expect(tester.takeException(), isNull);
      final bar2x = tester.widget<BottomNavigationBar>(
        find.byType(BottomNavigationBar),
      );
      expect(bar2x.selectedFontSize, closeTo(14.4, 0.01));
      expect(bar2x.unselectedFontSize, closeTo(14.4, 0.01));
      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('fourNavShot')),
        'phone_nav_dark_2x_390x844.png',
      );
    },
  );

  testWidgets(
    'Root Back from Resources, Dictionary, and Skill Tree returns directly '
    'to Profile/Home root rather than stepping by tab index or old Settings; '
    'contextual Dictionary and nested Back return to origin',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final article = Resource(
        id: 'art-1',
        name: 'Balanced Halt Lesson',
        type: ResourceType.article,
        contentFormat: 'quill_delta_v1',
        content: r'[{"insert":"Ask for a balanced half-halt.\n"}]',
        lastEditBy: 'Coach',
        lastEditDate: DateTime(2026, 12),
      );
      when(
        () => resourcesRepo.getResources(),
      ).thenAnswer((_) => Stream.value([article]));
      when(
        () => resourcesRepo.getResourceById('art-1'),
      ).thenAnswer((_) async => article);

      final router = Routes().router(
        settingsContoller: settingsController,
        appCubit: appCubit,
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(buildApp(router));
      await pumpFrames(tester);

      // Open nested Settings inside Branch 0, then switch to Resources.
      router.goNamed(SettingsView.name);
      await pumpFrames(tester);
      expect(router.routeInformationProvider.value.uri.path, '/Settings');

      await tester.tap(find.text('Resources'));
      await pumpFrames(tester);
      expect(
        router.routeInformationProvider.value.uri.path,
        ResourcesPage.path,
      );

      // Tapping Profile tab restores Branch 0's previous nested route.
      await tester.tap(find.text('Profile'));
      await pumpFrames(tester);
      expect(router.routeInformationProvider.value.uri.path, '/Settings');

      // Switch to Resources, then tap root Back -> jumps directly to
      // Profile/Home root (/), NOT Skill Tree and NOT stale /Settings!
      await tester.tap(find.text('Resources'));
      await pumpFrames(tester);
      await tester.tap(find.byType(BackButton).first);
      await pumpFrames(tester);
      expect(router.routeInformationProvider.value.uri.path, ProfilePage.path);
      expect(appCubit.state.index, 0);

      // Direct link to /Dictionary -> root Back goes directly to Profile root.
      router.go(DictionaryPage.path);
      await pumpFrames(tester);
      expect(appCubit.state.index, 3);
      await tester.tap(find.byType(BackButton).first);
      await pumpFrames(tester);
      expect(router.routeInformationProvider.value.uri.path, ProfilePage.path);
      expect(appCubit.state.index, 0);

      // Direct link to /Dictionary/rhythm -> Back goes to /Dictionary parent.
      router.go('/Dictionary/rhythm');
      await pumpFrames(tester);
      expect(appCubit.state.index, 3);
      await tester.tap(find.byType(BackButton).first);
      await pumpFrames(tester);
      expect(
        router.routeInformationProvider.value.uri.path,
        DictionaryPage.path,
      );

      // Contextual Dictionary lookup pushed from ArticleReaderPage returns to
      // the originating article on Back!
      router.goNamed(
        ArticleReaderPage.name,
        pathParameters: {ResourceCommentPage.pathParams: 'art-1'},
      );
      await pumpFrames(tester);
      expect(
        router.routeInformationProvider.value.uri.path,
        '/Resources/Article/art-1',
      );
      unawaited(router.push('/Dictionary/rhythm'));
      await pumpFrames(tester);
      expect(
        router.routeInformationProvider.value.uri.path,
        '/Dictionary/rhythm',
      );
      await tester.tap(find.byType(BackButton).first);
      await pumpFrames(tester);
      expect(
        router.routeInformationProvider.value.uri.path,
        '/Resources/Article/art-1',
      );

      // Root Skill Tree Back goes directly to Profile root (even if Branch 0
      // had Settings open).
      router.goNamed(SettingsView.name);
      await pumpFrames(tester);
      router.go(SkillTreePage.path);
      await pumpFrames(tester);
      expect(appCubit.state.index, 1);
      await tester.tap(find.byKey(const Key('skillTreeV2AppBarBackButton')));
      await pumpFrames(tester);
      expect(router.routeInformationProvider.value.uri.path, ProfilePage.path);
      expect(appCubit.state.index, 0);
    },
  );

  testWidgets(
    'Article Editor routes target root navigator (full-screen over shell), '
    'desktop tabs includes Dictionary, and Horse mode preserves active Horse '
    'Profile on root Back',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final router = Routes().router(
        settingsContoller: settingsController,
        appCubit: appCubit,
      );
      addTearDown(router.dispose);

      // Verify Write and Write/:draftId use the root navigator (full-screen
      // over bottom nav / rail so tab taps cannot bypass unsaved-editor guard).
      final shellRoute = router.configuration.routes
          .whereType<StatefulShellRoute>()
          .single;
      expect(shellRoute.branches.length, 4);
      final resourcesRoot = shellRoute.branches[2].routes.single as GoRoute;
      final writeRoutes = resourcesRoot.routes
          .whereType<GoRoute>()
          .where((r) => r.path == 'Write' || r.path == 'Write/:draftId')
          .toList();
      expect(writeRoutes.length, 2);
      for (final route in writeRoutes) {
        expect(
          route.parentNavigatorKey,
          same(router.configuration.navigatorKey),
        );
      }

      // Desktop top bar keeps all 4 destinations functional.
      await tester.pumpWidget(buildApp(router));
      await pumpFrames(tester);
      router.go(DictionaryPage.path);
      await pumpFrames(tester);
      final topNav = tester.widget<DesktopTopNavigationBar>(
        find.byType(DesktopTopNavigationBar),
      );
      expect(topNav.destinations.length, 4);
      expect(topNav.selectedIndex, 3);
      expect(find.byKey(const Key('desktopTopNavWordmark')), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is NavSvgIcon && w.assetPath == NavIconAssets.riderDeselected,
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is NavSvgIcon &&
              w.assetPath == NavIconAssets.dictionarySelected,
        ),
        findsOneWidget,
      );

      // Horse mode preserves active Horse Profile on root Back.
      final horse = HorseProfile(id: 'atlas', name: 'Atlas');
      when(
        () => horseRepo.getHorseProfile(id: 'atlas'),
      ).thenAnswer((_) => Stream.value(horse));
      appCubit.emit(
        appCubit.state.copyWith(
          isForRider: false,
          horseId: 'atlas',
          horseProfile: horse,
        ),
      );
      router.goNamed(
        HorseProfilePage.name,
        pathParameters: {HorseProfilePage.pathParams: 'atlas'},
      );
      await pumpFrames(tester);
      expect(
        find.byWidgetPredicate(
          (w) => w is NavSvgIcon && w.assetPath == NavIconAssets.horseSelected,
        ),
        findsOneWidget,
      );
      router.go(ResourcesPage.path);
      await pumpFrames(tester);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is NavSvgIcon && w.assetPath == NavIconAssets.horseDeselected,
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is NavSvgIcon &&
              w.assetPath == NavIconAssets.horseSkillDeselected,
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is NavSvgIcon && w.assetPath == NavIconAssets.resourcesSelected,
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Skill Tree'));
      await pumpFrames(tester);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is NavSvgIcon &&
              w.assetPath == NavIconAssets.horseSkillSelected,
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is NavSvgIcon &&
              w.assetPath == NavIconAssets.resourcesDeselected,
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('desktopTopNavBackButton')));
      await pumpFrames(tester);
      expect(
        router.routeInformationProvider.value.uri.path,
        '/Horse_Profile/atlas',
      );
      expect(appCubit.state.isForRider, isFalse);
      expect(appCubit.state.horseProfile?.id, 'atlas');
    },
  );

  testWidgets(
    'Full-screen /Resources/Write covers phone bottom nav, guards dirty '
    'editor Back, system Back, busy saves, and route/browser exits, and '
    'preserves recoverable copy on reopen',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final store = _TestArticleStore();
      final recovery = _MemoryRecovery();
      ArticleEditorPage.testSessionOverride = (
        uid: 'rider-1',
        store: store,
        recovery: recovery,
        skillSelector: false,
      );
      addTearDown(() => ArticleEditorPage.testSessionOverride = null);

      final router = Routes().router(
        settingsContoller: settingsController,
        appCubit: appCubit,
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(buildApp(router));
      await pumpFrames(tester);

      // Navigate into /Resources then open full-screen /Resources/Write.
      router.go('/Resources');
      await pumpFrames(tester);
      expect(find.byType(BottomNavigationBar).hitTestable(), findsOneWidget);

      router.go('/Resources/Write');
      await pumpFrames(tester);
      expect(find.byType(ArticleEditorView), findsOneWidget);
      // Shell bottom navigation must NOT be hit-testable behind editor.
      expect(find.byType(BottomNavigationBar).hitTestable(), findsNothing);

      // 1. Clean editor exits cleanly via Editor Back.
      await tester.tap(find.byIcon(Icons.arrow_back));
      await pumpFrames(tester);
      expect(router.routeInformationProvider.value.uri.path, '/Resources');
      expect(find.byType(ArticleEditorView), findsNothing);

      // 2. Clean editor exits cleanly via system Back.
      router.go('/Resources/Write');
      await pumpFrames(tester);
      expect(find.byType(ArticleEditorView), findsOneWidget);
      await tester.binding.handlePopRoute();
      await pumpFrames(tester);
      expect(router.routeInformationProvider.value.uri.path, '/Resources');

      // 3. Dirty content saves safely to cloud when leaving via Editor Back.
      router.go('/Resources/Write');
      await pumpFrames(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'Title'),
        'Balanced Halt Draft',
      );
      await tester.pump();
      await tester.tap(find.byIcon(Icons.arrow_back));
      await pumpFrames(tester);
      expect(router.routeInformationProvider.value.uri.path, '/Resources');
      expect(store.saveCount, 1);
      expect(
        store.drafts.values.any((d) => d.title == 'Balanced Halt Draft'),
        isTrue,
      );

      // 4. Dirty content with failed cloud save: guard Editor Back, system
      //    Back, busy save, and route/browser exit, then recover on reopen.
      router.go('/Resources/Write');
      await pumpFrames(tester);
      final unsavedDraftId = 'draft-${store.nextId}';
      store.offline = true;
      await tester.enterText(
        find.widgetWithText(TextField, 'Title'),
        'Offline Groundwork Notes',
      );
      await tester.pump();

      // 4a. Editor Back -> Keep writing keeps editor and content intact.
      await tester.tap(find.byIcon(Icons.arrow_back));
      await pumpFrames(tester);
      expect(find.text('Save your draft?'), findsOneWidget);
      await tester.tap(find.text('Keep writing'));
      await pumpFrames(tester);
      expect(find.byType(ArticleEditorView), findsOneWidget);
      expect(find.text('Offline Groundwork Notes'), findsOneWidget);

      // 4b. System Back -> Keep writing keeps editor and content intact.
      await tester.binding.handlePopRoute();
      await pumpFrames(tester);
      expect(find.text('Save your draft?'), findsOneWidget);
      await tester.tap(find.text('Keep writing'));
      await pumpFrames(tester);
      expect(find.byType(ArticleEditorView), findsOneWidget);
      expect(find.text('Offline Groundwork Notes'), findsOneWidget);

      // 4c. Route / browser-Back exit -> Keep writing stays in editor.
      router.go('/Resources');
      await pumpFrames(tester);
      expect(find.text('Save your draft?'), findsOneWidget);
      await tester.tap(find.text('Keep writing'));
      await pumpFrames(tester);
      expect(find.byType(ArticleEditorView), findsOneWidget);
      expect(
        router.routeInformationProvider.value.uri.path,
        '/Resources/Write',
      );

      // 4d. Busy guard: while cloud save is in-flight, Back and route exit
      //     cannot leave until save finishes.
      store
        ..offline = false
        ..saveGate = Completer<void>();
      await tester.tap(find.text('Save draft'));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.binding.handlePopRoute();
      router.go('/Resources');
      await tester.pump();
      expect(find.byType(ArticleEditorView), findsOneWidget);
      store.offline = true;
      store.saveGate!.complete();
      store.saveGate = null;
      await pumpFrames(tester);

      // 4e. Route / browser-Back exit -> Keep device copy and leave retains
      //     account-scoped recovery copy and returns cleanly to /Resources.
      router.go('/Resources');
      await pumpFrames(tester);
      expect(find.text('Save your draft?'), findsOneWidget);
      await tester.tap(find.text('Keep device copy and leave'));
      await pumpFrames(tester);
      expect(router.routeInformationProvider.value.uri.path, '/Resources');
      final savedCopy = await recovery.read('rider-1', unsavedDraftId);
      expect(savedCopy, isNotNull);
      expect(savedCopy!.draft.title, 'Offline Groundwork Notes');

      // 4f. Reopen /Resources/Write/:draftId and verify recovery restores it.
      store.offline = false;
      router.go('/Resources/Write/$unsavedDraftId');
      await pumpFrames(tester);
      expect(find.text('Continue editing'), findsOneWidget);
      await tester.tap(find.text('Continue editing'));
      await pumpFrames(tester);
      expect(find.text('Offline Groundwork Notes'), findsOneWidget);
    },
  );

  testWidgets(
    'Full-screen /Resources/Write/:draftId covers desktop tabs, guards dirty '
    'edits when cloud save fails, and preserves device recovery copy',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final store = _TestArticleStore();
      store.drafts['existing-1'] = const ResourceDraft(
        draftId: 'existing-1',
        draftOwnerUid: 'rider-1',
        draftRevision: 2,
        title: 'Existing Cloud Draft',
        summary: 'Saved summary',
        content: r'[{"insert":"Initial cloud body.\n"}]',
      );
      final recovery = _MemoryRecovery();
      ArticleEditorPage.testSessionOverride = (
        uid: 'rider-1',
        store: store,
        recovery: recovery,
        skillSelector: false,
      );
      addTearDown(() => ArticleEditorPage.testSessionOverride = null);

      final router = Routes().router(
        settingsContoller: settingsController,
        appCubit: appCubit,
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(buildApp(router));
      await pumpFrames(tester);
      router.go('/Resources');
      await pumpFrames(tester);
      expect(
        find.byType(DesktopTopNavigationBar).hitTestable(),
        findsOneWidget,
      );

      // Open existing draft full-screen over desktop top navigation.
      router.go('/Resources/Write/existing-1');
      await pumpFrames(tester);
      expect(find.byType(ArticleEditorView), findsOneWidget);
      expect(find.text('Existing Cloud Draft'), findsOneWidget);
      expect(
        find.byType(DesktopTopNavigationBar).hitTestable(),
        findsNothing,
      );
      for (var i = 0; i < 4; i++) {
        expect(
          find.byKey(Key('desktopNavDestination_$i')).hitTestable(),
          findsNothing,
        );
      }

      // Edit while offline -> Keep writing preserves edits, then Keep device
      // copy and leave retains recoverable copy and exits.
      store.offline = true;
      await tester.enterText(
        find.widgetWithText(TextField, 'Title'),
        'Updated Existing Draft Title',
      );
      await tester.pump();

      await tester.tap(find.byIcon(Icons.arrow_back));
      await pumpFrames(tester);
      expect(find.text('Save your draft?'), findsOneWidget);
      await tester.tap(find.text('Keep writing'));
      await pumpFrames(tester);
      expect(find.byType(ArticleEditorView), findsOneWidget);
      expect(find.text('Updated Existing Draft Title'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await pumpFrames(tester);
      expect(find.text('Save your draft?'), findsOneWidget);
      await tester.tap(find.text('Keep device copy and leave'));
      await pumpFrames(tester);
      expect(router.routeInformationProvider.value.uri.path, '/Resources');

      final rec = await recovery.read('rider-1', 'existing-1');
      expect(rec, isNotNull);
      expect(rec!.draft.title, 'Updated Existing Draft Title');
      expect(rec.baseDraftRevision, 2);

      // Reopen existing draft while online -> recovery prompt restores edits.
      store.offline = false;
      router.go('/Resources/Write/existing-1');
      await pumpFrames(tester);
      expect(find.text('Restore device copy'), findsOneWidget);
      await tester.tap(find.text('Restore device copy'));
      await pumpFrames(tester);
      expect(find.text('Updated Existing Draft Title'), findsOneWidget);
    },
  );

  testWidgets(
    'Seasonal dark themes preserve their original chrome gradient and '
    'inactive foreground on phone bottom navigation',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final router = Routes().router(
        settingsContoller: settingsController,
        appCubit: appCubit,
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(buildApp(router, theme: springThemeDark));
      await pumpFrames(tester);

      final decorations = tester.widgetList<DecoratedBox>(
        find.ancestor(
          of: find.byType(BottomNavigationBar),
          matching: find.byType(DecoratedBox),
        ),
      );
      final gradients = decorations
          .map((w) => w.decoration)
          .whereType<BoxDecoration>()
          .map((d) => d.gradient)
          .whereType<LinearGradient>()
          .toList();
      final expectedGradient = springThemeDark
          .extension<SurfaceGradients>()!
          .chrome;
      expect(gradients, contains(expectedGradient));

      final bar = tester.widget<BottomNavigationBar>(
        find.byType(BottomNavigationBar),
      );
      expect(
        bar.unselectedItemColor,
        springThemeDark.bottomNavigationBarTheme.unselectedItemColor ??
            Colors.grey,
      );
    },
  );

  testWidgets(
    'Desktop top bar honors 900px breakpoint, preserves 48px targets, and '
    'keeps the full brand at 900px and accounts for safe insets',
    (tester) async {
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      tester.view.devicePixelRatio = 1;

      final router = Routes().router(
        settingsContoller: settingsController,
        appCubit: appCubit,
      );
      addTearDown(router.dispose);

      // Narrow/tablet widths below 900 keep BottomNavigationBar.
      for (final size in const [
        Size(390, 844),
        Size(768, 1024),
        Size(899, 800),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(buildApp(router));
        await pumpFrames(tester);
        expect(
          find.byType(BottomNavigationBar),
          findsOneWidget,
          reason: 'Expected bottom nav at $size',
        );
        expect(find.byType(DesktopTopNavigationBar), findsNothing);
      }

      // The four destinations have their own row, freeing space for the
      // centered brand regardless of which branch supplies actions.
      tester.view.physicalSize = const Size(900, 800);
      await tester.pumpWidget(buildApp(router));
      await pumpFrames(tester);
      expect(find.byType(DesktopTopNavigationBar), findsOneWidget);
      expect(find.byType(BottomNavigationBar), findsNothing);
      expect(find.byKey(const Key('desktopTopNavLogo')), findsOneWidget);
      router.go(SkillTreePage.path);
      await pumpFrames(tester);
      expect(find.byKey(const Key('desktopTopNavLogo')), findsOneWidget);
      expect(
        find.byKey(const Key('skillTreeV2AppBarOverflowMenu')),
        findsOneWidget,
      );
      router.go(ProfilePage.path);
      await pumpFrames(tester);

      for (final size in const [
        Size(1024, 768),
        Size(1280, 800),
        Size(1440, 900),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(buildApp(router));
        await pumpFrames(tester);
        expect(
          find.byType(DesktopTopNavigationBar),
          findsOneWidget,
          reason: 'Expected top nav at $size',
        );
        expect(find.byType(BottomNavigationBar), findsNothing);
        expect(
          find.byKey(const Key('desktopTopNavWordmark')),
          findsOneWidget,
          reason: 'Expected full wordmark at $size (1.0x)',
        );
        expect(
          find.byKey(const Key('desktopTopNavLogo')),
          findsOneWidget,
          reason: 'Expected horse shield beside wordmark (B1) at $size',
        );
        for (var i = 0; i < 4; i++) {
          final rect = tester.getRect(
            find.byKey(Key('desktopNavDestination_$i')),
          );
          expect(rect.width, greaterThanOrEqualTo(48));
          expect(rect.height, greaterThanOrEqualTo(48));
        }
        expect(tester.takeException(), isNull);
      }

      // At 900px and 2.0x system text: nav labels cap at 1.2x (16.8px) and
      // full brand still fits above the labels.
      tester.view.physicalSize = const Size(900, 800);
      await tester.pumpWidget(buildApp(router, textScale: 2));
      await pumpFrames(tester);
      expect(find.byType(DesktopTopNavigationBar), findsOneWidget);
      expect(find.byKey(const Key('desktopTopNavLogo')), findsOneWidget);
      expect(find.byKey(const Key('desktopTopNavWordmark')), findsOneWidget);
      final skillTreeLabel = tester.widget<Text>(find.text('Skill Tree'));
      expect(skillTreeLabel.style?.fontSize, closeTo(16.8, 0.01));
      expect(tester.takeException(), isNull);

      // Horizontal safe-area insets reducing available width below 900 drop to
      // bottom navigation rather than squeezing the top bar.
      await tester.pumpWidget(
        buildApp(
          router,
          viewPadding: const EdgeInsets.symmetric(horizontal: 60),
        ),
      );
      await pumpFrames(tester);
      expect(find.byType(BottomNavigationBar), findsOneWidget);
      expect(find.byType(DesktopTopNavigationBar), findsNothing);
    },
  );

  testWidgets(
    'Option A uses one centered, bounded header and a selected tab indicator',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final router = Routes().router(
        settingsContoller: settingsController,
        appCubit: appCubit,
      );
      addTearDown(router.dispose);
      const safe = EdgeInsets.only(left: 30, right: 10, top: 16);
      final bar = find.byType(DesktopTopNavigationBar);
      final brand = find.byKey(const Key('desktopBrand'));
      final marker = find.byKey(const Key('desktopTabIndicator'));
      var lastBrandWidth = 0.0;
      for (final width in [900.0, 1179.0, 1180.0, 1440.0, 2194.0, 3840.0]) {
        tester.view.physicalSize = Size(width + safe.horizontal, 900);
        await tester.pumpWidget(
          buildApp(router, viewPadding: safe, textScale: 2),
        );
        await pumpFrames(tester);
        final frame = tester.getRect(bar);
        final logo = tester.getRect(brand);
        expect(frame.center.dx, closeTo(safe.left + width / 2, 0.05));
        expect(frame.top, width < 1180 ? 16 : 24);
        expect(
          frame.width,
          closeTo(width < 1180 ? width : math.min(1600, width * .96), .05),
        );
        expect(logo.center.dx, closeTo(frame.center.dx, .05));
        expect(logo.width, greaterThanOrEqualTo(lastBrandWidth));
        expect(logo.width, width >= 2194 ? 448 : lessThan(448));
        lastBrandWidth = logo.width;
        final tabs = [
          for (var i = 0; i < 4; i++)
            tester.getRect(find.byKey(Key('desktopNavDestination_$i'))),
        ];
        expect(tabs.first.top, greaterThan(logo.bottom));
        for (final tab in tabs) {
          expect(tab.width, closeTo(tabs.first.width, .05));
          expect(tab.height, greaterThanOrEqualTo(48));
        }
        expect(
          (tabs.first.left + tabs.last.right) / 2,
          closeTo(frame.center.dx, .05),
        );
        expect(
          tester.getRect(marker).center.dx,
          closeTo(tabs.first.center.dx, .05),
        );
        expect(tester.takeException(), isNull);
      }
      for (final index in [1, 2, 3, 0]) {
        final tab = find.byKey(Key('desktopNavDestination_$index'));
        await tester.tap(tab);
        await pumpFrames(tester);
        expect(
          tester.getRect(marker).center.dx,
          closeTo(tester.getCenter(tab).dx, .05),
        );
        expect(tester.getRect(brand).center.dx, tester.getRect(bar).center.dx);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'Desktop top bar keeps >= 4.5:1 label contrast across OceanCoral, '
    'ClassicBlueGray Option 1b, and Seasonal themes',
    (tester) async {
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);

      final router = Routes().router(
        settingsContoller: settingsController,
        appCubit: appCubit,
      );
      addTearDown(router.dispose);

      // Compare the rendered label, SVG tint and the underline to every
      // gradient stop. The phone's selected icon pill has a separate test.
      for (final theme in [
        mainThemeDark,
        mainThemeLight,
        springThemeDark,
        springTheme,
        summerTheme,
        summerThemeDark,
        autumnThemeDark,
        halloweenTheme,
      ]) {
        await tester.pumpWidget(buildApp(router, theme: theme));
        await pumpFrames(tester);
        final bar = tester.widget<DesktopTopNavigationBar>(
          find.byType(DesktopTopNavigationBar),
        );
        final selected = tester.widget<Text>(
          find.descendant(
            of: find.byKey(const Key('desktopNavDestination_0')),
            matching: find.byType(Text),
          ),
        );
        final label = selected.style!.color!;
        final inactive = tester
            .widget<Text>(
              find.descendant(
                of: find.byKey(const Key('desktopNavDestination_2')),
                matching: find.byType(Text),
              ),
            )
            .style!
            .color!;
        final activeIcon = tester.widget<NavSvgIcon>(
          find.descendant(
            of: find.byKey(const Key('desktopNavDestination_0')),
            matching: find.byType(NavSvgIcon),
          ),
        );
        final indicator = tester.widget<Container>(
          find.byKey(const Key('desktopTabIndicator')),
        );
        expect(activeIcon.color, label);
        expect((indicator.decoration! as BoxDecoration).color, label);
        for (final stop
            in (bar.style.topBarGradient! as LinearGradient).colors) {
          expect(_contrastRatio(label, stop), greaterThanOrEqualTo(4.5));
          expect(_contrastRatio(inactive, stop), greaterThanOrEqualTo(4.5));
        }
      }
    },
  );

  testWidgets(
    'Desktop Resources shares a header without duplicate wordmark, '
    'preserves Search query across 900px resize, supports Escape & keyboard '
    'nav, and keeps standalone ResourcesView unchanged',
    (tester) async {
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);

      final res = Resource(
        id: 'balanced-halt',
        name: 'Balanced Halt Transitions',
        description: 'Build clear, soft downward transitions.',
        type: ResourceType.article,
        lastEditBy: 'Alex',
        lastEditDate: DateTime.utc(2026, 12, 10),
      );
      when(resourcesRepo.getResources).thenAnswer((_) => Stream.value([res]));
      appCubit.emit(
        appCubit.state.copyWith(
          resources: [res],
          hasResourceCatalogue: true,
        ),
      );

      final router = Routes().router(
        settingsContoller: settingsController,
        appCubit: appCubit,
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(buildApp(router));
      await pumpFrames(tester);

      // Keyboard Tab traversal across top bar + Enter opens Resources cleanly.
      final dest0Node = Focus.of(
        tester.element(
          find.descendant(
            of: find.byKey(const Key('desktopNavDestination_0')),
            matching: find.byType(Text),
          ),
        ),
      )..requestFocus();
      await tester.pump();
      expect(dest0Node.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final dest2Node = Focus.of(
        tester.element(
          find.descendant(
            of: find.byKey(const Key('desktopNavDestination_2')),
            matching: find.byType(Text),
          ),
        ),
      );
      expect(dest2Node.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await pumpFrames(tester);
      expect(
        router.routeInformationProvider.value.uri.path,
        ResourcesPage.path,
      );

      // One unified branded header (DesktopTopNavigationBar): no ThemedAppBar,
      // no second ShellPageToolbar band, and no redundant "Resources" title.
      expect(find.byType(DesktopTopNavigationBar), findsOneWidget);
      expect(find.byType(ThemedAppBar), findsNothing);
      expect(find.byType(ShellPageToolbar), findsNothing);
      expect(find.byKey(const Key('desktopTopNavWordmark')), findsOneWidget);
      expect(find.byKey(const Key('ResourcesTitle')), findsNothing);
      expect(
        find.descendant(
          of: find.byType(DesktopTopNavigationBar),
          matching: find.byKey(const Key('appBarSearchButton')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(DesktopTopNavigationBar),
          matching: find.byKey(const Key('resourcesSortControl')),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(DesktopTopNavigationBar),
          matching: find.byKey(const Key('resourcesOverflowMenu')),
        ),
        findsOneWidget,
      );
      expect(find.byKey(GuestSpotlightTour.resourcesHeaderKey), findsOneWidget);

      // Open Search, type query, resize below 900 and back above 900 -> stays.
      await tester.tap(find.byKey(const Key('appBarSearchButton')));
      await pumpFrames(tester);
      expect(find.byKey(const Key('resourcesSearchTitle')), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Balanced');
      await tester.pump();
      expect(appCubit.state.resourceSearchQuery, 'Balanced');

      tester.view.physicalSize = const Size(820, 800);
      await pumpFrames(tester);
      expect(find.byType(BottomNavigationBar), findsOneWidget);
      expect(find.byType(ThemedAppBar), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
        'Balanced',
      );

      tester.view.physicalSize = const Size(1280, 800);
      await pumpFrames(tester);
      expect(find.byType(DesktopTopNavigationBar), findsOneWidget);
      expect(find.byType(ShellPageToolbar), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
        'Balanced',
      );

      // Escape closes search cleanly.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await pumpFrames(tester);
      expect(appCubit.state.isSearch, isFalse);

      // Toolbar Back returns directly to Profile/Home.
      await tester.tap(find.byKey(const Key('desktopTopNavBackButton')));
      await pumpFrames(tester);
      expect(router.routeInformationProvider.value.uri.path, ProfilePage.path);

      // Standalone ResourcesView outside shell retains ThemedAppBar at 1280px.
      await tester.pumpWidget(
        SettingsControllerScope(
          controller: settingsController,
          child: MultiRepositoryProvider(
            providers: [
              RepositoryProvider<ResourcesRepository>.value(
                value: resourcesRepo,
              ),
              RepositoryProvider<SkillTreeV2Repository>.value(value: v2Repo),
            ],
            child: BlocProvider<AppCubit>.value(
              value: appCubit,
              child: MaterialApp(
                theme: mainThemeDark,
                home: const ResourcesView(),
              ),
            ),
          ),
        ),
      );
      await pumpFrames(tester);
      expect(find.byType(ThemedAppBar), findsOneWidget);
      expect(find.byType(ShellPageToolbar), findsNothing);
    },
  );

  testWidgets(
    'Desktop & responsive navigation visual verification across viewports, '
    'themes, Horse mode, active Resources search, and 2.0x text scaling',
    (tester) async {
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      tester.view.devicePixelRatio = 1;

      final res1 = Resource(
        id: 'balanced-halt',
        name: 'Balanced Halt & Soft Transitions',
        description:
            'Build clear, calm downward transitions before adding collection.',
        type: ResourceType.article,
        lastEditBy: 'Alex',
        lastEditDate: DateTime.utc(2026, 12, 10),
      );
      final res2 = Resource(
        id: 'ground-tying',
        name: 'Everyday Leading & Personal Space Boundaries',
        description:
            'Consistent groundwork cues for haltering, leading, and gates.',
        type: ResourceType.video,
        lastEditBy: 'Jordan',
        lastEditDate: DateTime.utc(2026, 12, 8),
      );
      when(
        resourcesRepo.getResources,
      ).thenAnswer((_) => Stream.value([res1, res2]));
      appCubit.emit(
        appCubit.state.copyWith(
          resources: [res1, res2],
          hasResourceCatalogue: true,
        ),
      );

      final router = Routes().router(
        settingsContoller: settingsController,
        appCubit: appCubit,
      );
      addTearDown(router.dispose);

      Future<void> precacheNavAssets() async {
        await tester.runAsync(() async {
          final ctx = tester.element(find.byType(NavigationView));
          await precacheImage(const AssetImage('assets/horse_text.png'), ctx);
          await precacheImage(const AssetImage('assets/horse_logo.png'), ctx);
        });
        await tester.pump();
      }

      // 1. 1440x900 OceanCoral dark — Resources resting toolbar.
      tester.view.physicalSize = const Size(1440, 900);
      await tester.pumpWidget(buildApp(router, theme: mainThemeDark));
      await pumpFrames(tester);
      await precacheNavAssets();
      router.go(ResourcesPage.path);
      await pumpFrames(tester);
      expect(tester.takeException(), isNull);
      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('fourNavShot')),
        'widget_1440x900_dark_resources.png',
      );

      // 2. 1280x800 ClassicBlueGray Option 1b light — Resources Search open.
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpWidget(buildApp(router, theme: mainThemeLight));
      await pumpFrames(tester);
      await precacheNavAssets();
      await tester.tap(find.byKey(const Key('appBarSearchButton')));
      await pumpFrames(tester);
      await tester.enterText(find.byType(TextField), 'Balanced');
      await pumpFrames(tester);
      expect(tester.takeException(), isNull);
      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('fourNavShot')),
        'widget_1280x800_light_resources_search.png',
      );

      // Close search before remaining captures.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await pumpFrames(tester);

      // 3. 1280x800 @ 2.0x system text on Dark OceanCoral Resources.
      await tester.pumpWidget(
        buildApp(router, theme: mainThemeDark, textScale: 2),
      );
      await pumpFrames(tester);
      await precacheNavAssets();
      expect(tester.takeException(), isNull);
      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('fourNavShot')),
        'widget_1280x800_2x_dark_resources.png',
      );

      // 4. 900x800 @ 1.0x (exact breakpoint with full wordmark) and @ 2.0x
      //    (centered brand + navigation tabs).
      tester.view.physicalSize = const Size(900, 800);
      await tester.pumpWidget(buildApp(router, theme: mainThemeDark));
      await pumpFrames(tester);
      await precacheNavAssets();
      expect(tester.takeException(), isNull);
      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('fourNavShot')),
        'widget_900x800_dark_wordmark.png',
      );

      await tester.pumpWidget(
        buildApp(router, theme: mainThemeDark, textScale: 2),
      );
      await pumpFrames(tester);
      await precacheNavAssets();
      expect(tester.takeException(), isNull);
      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('fourNavShot')),
        'widget_900x800_2x_full_brand.png',
      );

      // 5. 1024x768 Horse mode — Skill Tree selected.
      final horse = HorseProfile(id: 'atlas', name: 'Atlas');
      appCubit.emit(
        appCubit.state.copyWith(
          isForRider: false,
          horseId: 'atlas',
          horseProfile: horse,
        ),
      );
      tester.view.physicalSize = const Size(1024, 768);
      await tester.pumpWidget(buildApp(router, theme: mainThemeDark));
      await pumpFrames(tester);
      await precacheNavAssets();
      router.go(SkillTreePage.path);
      await pumpFrames(tester);
      expect(tester.takeException(), isNull);
      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('fourNavShot')),
        'widget_1024x768_dark_horse_skill_tree.png',
      );

      // 6. 899x800 (immediately below breakpoint -> bottom nav) & 768x1024
      //    tablet (Light Option 1b, Dictionary selected).
      router.go(DictionaryPage.path);
      await pumpFrames(tester);
      tester.view.physicalSize = const Size(899, 800);
      await pumpFrames(tester);
      expect(tester.takeException(), isNull);
      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('fourNavShot')),
        'widget_899x800_dark_bottom_nav.png',
      );

      tester.view.physicalSize = const Size(768, 1024);
      await tester.pumpWidget(buildApp(router, theme: mainThemeLight));
      await pumpFrames(tester);
      expect(tester.takeException(), isNull);
      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('fourNavShot')),
        'widget_768x1024_light_dictionary.png',
      );

      // 7. 390x844 @ 2.0x Seasonal Spring Dark (Resources).
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpWidget(
        buildApp(router, theme: springThemeDark, textScale: 2),
      );
      await pumpFrames(tester);
      router.go(ResourcesPage.path);
      await pumpFrames(tester);
      expect(tester.takeException(), isNull);
      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('fourNavShot')),
        'widget_390x844_2x_seasonal_spring.png',
      );
    },
  );

  testWidgets(
    'Option 1 leading Back stays stationary beside B1 full brand, exposes '
    'Search semantics, pins desktop Resources toolbar, retains Autocomplete '
    'across 900px resize, and holds focus/hover & bottom-nav >= 4.5:1 contrast',
    (tester) async {
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);

      final items = List.generate(
        24,
        (i) => Resource(
          id: 'res-$i',
          name: i < 4 ? 'Balanced Halt $i' : 'Groundwork Guide $i',
          description: 'Build clear, calm transitions.',
          type: ResourceType.article,
          lastEditBy: 'Coach',
          lastEditDate: DateTime.utc(2026, 12, 10),
        ),
      );
      when(resourcesRepo.getResources).thenAnswer((_) => Stream.value(items));
      appCubit.emit(
        appCubit.state.copyWith(resources: items, hasResourceCatalogue: true),
      );

      final router = Routes().router(
        settingsContoller: settingsController,
        appCubit: appCubit,
      );
      addTearDown(router.dispose);

      // 1. Option 1 stationary full brand & Back placement across branches.
      await tester.pumpWidget(buildApp(router, theme: mainThemeDark));
      await pumpFrames(tester);
      expect(find.byKey(const Key('desktopTopNavBackButton')), findsNothing);
      final homeLogoLeft = tester
          .getRect(find.byKey(const Key('desktopTopNavLogo')))
          .left;

      router.goNamed(SettingsView.name);
      await pumpFrames(tester);
      expect(router.routeInformationProvider.value.uri.path, '/Settings');
      expect(find.byKey(const Key('desktopTopNavBackButton')), findsOneWidget);
      expect(
        tester.getRect(find.byKey(const Key('desktopTopNavLogo'))).left,
        closeTo(homeLogoLeft, 0.1),
      );

      router.go(ResourcesPage.path);
      await pumpFrames(tester);
      final backBtn = find.byKey(const Key('desktopTopNavBackButton'));
      expect(backBtn, findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ShellPageToolbar),
          matching: find.byType(BackButton),
        ),
        findsNothing,
      );
      expect(
        tester.getRect(find.byKey(const Key('desktopTopNavLogo'))).left,
        closeTo(homeLogoLeft, 0.1),
      );

      // F1: Search Resources exposes SemanticsAction.tap.
      final searchSemantics = tester.getSemantics(
        find.bySemanticsLabel('Search Resources'),
      );
      expect(
        searchSemantics.getSemanticsData().hasAction(ui.SemanticsAction.tap),
        isTrue,
      );

      // F4: The menu has >= 48px height, toolbar stays pinned on scroll, and
      // scroll offset survives crossing the 900px resize breakpoint.
      expect(
        tester.getRect(find.byKey(const Key('resourcesOverflowMenu'))).height,
        greaterThanOrEqualTo(48),
      );
      final scrollFinder = find.descendant(
        of: find.byKey(const Key('resourcesListScrollView')),
        matching: find.byType(Scrollable),
      );
      tester.state<ScrollableState>(scrollFinder.first).position.jumpTo(450);
      await pumpFrames(tester);
      expect(backBtn.hitTestable(), findsOneWidget);
      expect(
        find.byKey(const Key('appBarSearchButton')).hitTestable(),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('resourcesOverflowMenu')).hitTestable(),
        findsOneWidget,
      );

      tester.view.physicalSize = const Size(860, 800);
      await pumpFrames(tester);
      expect(
        tester.state<ScrollableState>(scrollFinder.first).position.pixels,
        closeTo(450, 1),
      );
      tester.view.physicalSize = const Size(1280, 800);
      await pumpFrames(tester);
      expect(
        tester.state<ScrollableState>(scrollFinder.first).position.pixels,
        closeTo(450, 1),
      );

      // F5: Autocomplete suggestions stay visible across 900 <-> 899 resize,
      // and Escape clears query + closes search + focuses the Search button.
      tester.state<ScrollableState>(scrollFinder.first).position.jumpTo(0);
      await pumpFrames(tester);
      await tester.tap(find.byKey(const Key('appBarSearchButton')));
      await pumpFrames(tester);
      await tester.enterText(find.byType(TextField), 'Ba');
      await pumpFrames(tester);
      await tester.enterText(find.byType(TextField), 'Bal');
      await pumpFrames(tester);
      expect(find.text('Balanced Halt 0').evaluate().length, 2);

      tester.view.physicalSize = const Size(899, 800);
      await pumpFrames(tester);
      expect(find.text('Balanced Halt 0').evaluate().length, 2);

      tester.view.physicalSize = const Size(900, 800);
      await pumpFrames(tester);
      expect(find.text('Balanced Halt 0').evaluate().length, 2);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await pumpFrames(tester);
      expect(appCubit.state.isSearch, isFalse);
      expect(appCubit.state.resourceSearchQuery, isEmpty);
      final searchOpener = find.byKey(const Key('appBarSearchButton'));
      expect(searchOpener, findsOneWidget);
      final openerIcon = find.descendant(
        of: searchOpener,
        matching: find.byIcon(Icons.search),
      );
      expect(Focus.of(tester.element(openerIcon)).hasFocus, isTrue);

      // Root Back in top bar jumps straight to Profile/Home root (not /Settings).
      await tester.tap(backBtn);
      await pumpFrames(tester);
      expect(router.routeInformationProvider.value.uri.path, ProfilePage.path);

      // F2: Phone bottom navigation uses white selected label on seasonal
      // dark & light themes rather than low-contrast pastel tint.
      tester.view.physicalSize = const Size(768, 1024);
      for (final seasonal in [summerThemeDark, halloweenTheme]) {
        await tester.pumpWidget(buildApp(router, theme: seasonal));
        await pumpFrames(tester);
        final bottom = tester.widget<BottomNavigationBar>(
          find.byType(BottomNavigationBar),
        );
        expect(bottom.selectedItemColor, Colors.white);
      }

      // F3: Desktop wordmark transitions cleanly without overflow up to 2.0x.
      for (final width in [900.0, 937.0, 984.0, 1024.0]) {
        tester.view.physicalSize = Size(width, 800);
        await tester.pumpWidget(
          buildApp(router, theme: mainThemeDark, textScale: 2),
        );
        await pumpFrames(tester);
        expect(tester.takeException(), isNull);
        expect(find.byType(DesktopTopNavigationBar), findsOneWidget);
      }
    },
  );

  testWidgets(
    'Increment 1: settled Back clears after Settings->Resources->Back and go(/), '
    'stays consistent on Horse Profile, and scopes ShellTopBarController',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 860);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      when(() => horseRepo.getHorseProfileById(id: 'atlas')).thenAnswer(
        (_) => Stream.value(HorseProfile(id: 'atlas', name: 'Atlas')),
      );

      final router = Routes().router(
        settingsContoller: settingsController,
        appCubit: appCubit,
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(buildApp(router, theme: mainThemeDark));
      await pumpFrames(tester);

      final backBtn = find.byKey(const Key('desktopTopNavBackButton'));

      // 1. Settings -> Resources -> top Back -> Home leaves no stale Back.
      router.goNamed(SettingsView.name);
      await pumpFrames(tester);
      expect(backBtn.hitTestable(), findsOneWidget);

      await tester.tap(find.byKey(const Key('desktopNavDestination_2')));
      await pumpFrames(tester);
      expect(backBtn.hitTestable(), findsOneWidget);

      await tester.tap(backBtn);
      await pumpFrames(tester);
      expect(router.routeInformationProvider.value.uri.path, ProfilePage.path);
      expect(backBtn.hitTestable(), findsNothing);

      // 2. Settings -> direct router.go('/') clears leading Back.
      router.goNamed(SettingsView.name);
      await pumpFrames(tester);
      expect(backBtn.hitTestable(), findsOneWidget);
      router.go(ProfilePage.path);
      await pumpFrames(tester);
      expect(router.canPop(), isFalse);
      expect(backBtn.hitTestable(), findsNothing);

      // 3. Active Horse Profile preselected before round trip matches after.
      appCubit.emit(
        appCubit.state.copyWith(
          isForRider: false,
          horseId: 'atlas',
          horseProfile: HorseProfile(id: 'atlas', name: 'Atlas'),
        ),
      );
      router.go('/Horse_Profile/atlas');
      await pumpFrames(tester);
      final beforeBackVisible = backBtn.evaluate().isNotEmpty;
      final beforeCanPop = router.canPop();
      expect(beforeBackVisible, isTrue);

      await tester.tap(find.byKey(const Key('desktopNavDestination_2')));
      await pumpFrames(tester);
      await tester.tap(backBtn);
      await pumpFrames(tester);
      expect(
        router.routeInformationProvider.value.uri.path,
        '/Horse_Profile/atlas',
      );
      expect(appCubit.state.isForRider, isFalse);
      expect(router.canPop(), beforeCanPop);
      expect(backBtn.evaluate().isNotEmpty, beforeBackVisible);

      // Reset back to Rider Home.
      await tester.tap(backBtn);
      await pumpFrames(tester);
      expect(router.routeInformationProvider.value.uri.path, ProfilePage.path);

      // 4. ShellTopBarController isolates retained offstage branches,
      // disposed widgets, switched accounts, and snapshot mutations.
      router.go(SkillTreePage.path);
      await pumpFrames(tester);
      final skillElement = tester.element(find.byType(SkillTreeV2View));
      final skillController = NavigationShellScope.controllerOf(skillElement)!;
      var offstageCalls = 0;
      final offstageToken = Object();
      skillController.registerBackHandler(offstageToken, () {
        offstageCalls++;
        return true;
      });

      await tester.tap(find.byKey(const Key('desktopNavDestination_2')));
      await pumpFrames(tester);
      expect(skillElement.mounted, isTrue);
      await tester.tap(backBtn);
      await pumpFrames(tester);
      skillController.unregisterBackHandler(offstageToken);
      expect(offstageCalls, 0);
      expect(router.routeInformationProvider.value.uri.path, ProfilePage.path);

      // Unit-level scoping checks: account invalidation, dead widgets,
      // self-unregistering snapshot safety.
      final unitController = ShellTopBarController()
        ..setActiveContext(
          branchIndex: 1,
          routeToken: 'route-a',
          accountKey: 'acct-a',
        );
      addTearDown(unitController.dispose);
      var alive = true;
      final tDead = Object();
      var deadCalls = 0;
      unitController.registerBackHandler(
        tDead,
        () {
          deadCalls++;
          return true;
        },
        branchIndex: 1,
        routeToken: 'route-a',
        accountKey: 'acct-a',
        isAlive: () => alive,
      );
      alive = false;
      expect(await unitController.handleBack(), isFalse);
      expect(deadCalls, 0);

      final tAcct = Object();
      var acctCalls = 0;
      unitController
        ..registerBackHandler(
          tAcct,
          () {
            acctCalls++;
            return true;
          },
          branchIndex: 1,
          routeToken: 'route-a',
          accountKey: 'acct-a',
        )
        ..setActiveContext(
          branchIndex: 1,
          routeToken: 'route-a',
          accountKey: 'acct-b',
        );
      expect(await unitController.handleBack(), isFalse);
      unitController.setActiveContext(
        branchIndex: 1,
        routeToken: 'route-a',
        accountKey: 'acct-a',
      );
      // Switching back to acct-a keeps the invalidated old handler inactive.
      expect(await unitController.handleBack(), isFalse);
      expect(acctCalls, 0);

      final tSelf = Object();
      var selfCalls = 0;
      unitController.registerBackHandler(
        tSelf,
        () {
          selfCalls++;
          unitController.unregisterBackHandler(tSelf);
          return false;
        },
        branchIndex: 1,
        routeToken: 'route-a',
        accountKey: 'acct-a',
      );
      expect(await unitController.handleBack(), isFalse);
      expect(selfCalls, 1);
    },
  );

  testWidgets(
    'Increment 1: Search Resources exposes single focusable node, Sort '
    'avoids duplicate label, overflow >= 48px, and narrow Escape returns focus',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final items = List.generate(
        6,
        (i) => Resource(
          id: 'res-$i',
          name: i == 0 ? 'Balanced Halt Transitions' : 'Other $i',
          description: 'Walk calmly into a balanced halt.',
          type: ResourceType.article,
          lastEditBy: 'Alex',
          lastEditDate: DateTime.utc(2026, 12, 10),
        ),
      );
      when(resourcesRepo.getResources).thenAnswer((_) => Stream.value(items));
      appCubit.emit(
        appCubit.state.copyWith(resources: items, hasResourceCatalogue: true),
      );

      final router = Routes().router(
        settingsContoller: settingsController,
        appCubit: appCubit,
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(buildApp(router, theme: mainThemeDark));
      await pumpFrames(tester);
      router.go(ResourcesPage.path);
      await pumpFrames(tester);

      // Single Search semantics node with tap action & >=48 overflow box.
      final searchSemantics = tester.getSemantics(
        find.bySemanticsLabel('Search Resources'),
      );
      final searchData = searchSemantics.getSemanticsData();
      expect(searchData.hasAction(ui.SemanticsAction.tap), isTrue);
      expect(
        searchData.flagsCollection.isFocused != ui.Tristate.none,
        isTrue,
      );
      final overflowSize = tester.getSize(
        find.byKey(const Key('resourcesOverflowMenu')),
      );
      expect(overflowSize.width, greaterThanOrEqualTo(48));
      expect(overflowSize.height, greaterThanOrEqualTo(48));

      // A single overflow target names the active ordering.
      expect(
        find.byTooltip('Resources menu, sort and filter: Most Recent'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('resourcesSortControl')), findsNothing);

      // Narrow viewports (390 & 899 @ 2.0x) restore focus on Escape.
      for (final width in [390.0, 899.0]) {
        tester.view.physicalSize = Size(width, 844);
        await tester.pumpWidget(
          buildApp(router, theme: mainThemeDark, textScale: 2),
        );
        await pumpFrames(tester);
        final phoneSearch = tester.getSemantics(
          find.bySemanticsLabel('Search Resources'),
        ).getSemanticsData();
        expect(phoneSearch.hasAction(ui.SemanticsAction.tap), isTrue);
        await tester.tap(find.byKey(const Key('appBarSearchButton')));
        await pumpFrames(tester);
        await tester.enterText(find.byType(TextField), 'Bal');
        await pumpFrames(tester);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await pumpFrames(tester);
        expect(appCubit.state.isSearch, isFalse);
        expect(appCubit.state.resourceSearchQuery, isEmpty);
        final iconNode = Focus.of(
          tester.element(
            find
                .descendant(
                  of: find.byKey(const Key('appBarSearchButton')),
                  matching: find.byType(Icon),
                )
                .first,
          ),
        );
        expect(iconNode.hasFocus, isTrue);
      }
    },
  );

  testWidgets(
    'Increment 1: Skill Tree desktop Back handles My Skills, Matrix, '
    'Horse browse, difficulty selection, and linked-skill origin cleanly',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 860);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      v2Repo = SkillTreeV2Repository(
        store: InMemorySkillTreeV2Store(
          families: const [
            SkillFamily(
              id: 'rider.in_hand.haltering_leading',
              subject: SkillSubject.rider,
              realm: SkillCategory.In_Hand,
              name: 'Haltering & Leading',
              description: 'Safe haltering and leading.',
            ),
            SkillFamily(
              id: 'horse.in_hand.leading',
              subject: SkillSubject.horse,
              realm: SkillCategory.In_Hand,
              name: 'Leading Horse',
              description: 'Calm leading in hand.',
            ),
          ],
          skills: const [
            CurriculumSkill(
              id: 'rider.in_hand.leading',
              subject: SkillSubject.rider,
              realm: SkillCategory.In_Hand,
              familyId: 'rider.in_hand.haltering_leading',
              name: 'Rider Leading',
              summary: 'Lead calmly.',
              purpose: 'Safety.',
              availableLevels: [
                DifficultyState.Introductory,
                DifficultyState.Intermediate,
              ],
              levels: {
                DifficultyState.Introductory: SkillLevelDefinition(
                  overview: 'Intro overview',
                  learning: 'Intro learning',
                  proficient: 'Intro proficient',
                ),
                DifficultyState.Intermediate: SkillLevelDefinition(
                  overview: 'Inter overview',
                  learning: 'Inter learning',
                  proficient: 'Inter proficient',
                ),
              },
            ),
            CurriculumSkill(
              id: 'horse.in_hand.leading',
              subject: SkillSubject.horse,
              realm: SkillCategory.In_Hand,
              familyId: 'horse.in_hand.leading',
              name: 'Horse Leading',
              summary: 'Follows handler cues.',
              purpose: 'Safety.',
              availableLevels: [DifficultyState.Introductory],
              levels: {
                DifficultyState.Introductory: SkillLevelDefinition(
                  overview: 'Horse intro',
                  learning: 'Horse learning',
                  proficient: 'Horse proficient',
                ),
              },
            ),
          ],
        ),
      );

      final router = Routes().router(
        settingsContoller: settingsController,
        appCubit: appCubit,
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(buildApp(router, theme: mainThemeDark));
      await pumpFrames(tester);

      final backBtn = find.byKey(const Key('desktopTopNavBackButton'));

      // 1. Linked-skill origin opens selected skill & difficulty, and Back
      // goes cleanly back to Home.
      SkillTreePage.openSkill(
        router,
        'rider.in_hand.leading',
        level: DifficultyState.Intermediate,
      );
      await pumpFrames(tester);
      expect(find.text('Inter overview'), findsOneWidget);
      await tester.tap(backBtn);
      await pumpFrames(tester);
      expect(router.routeInformationProvider.value.uri.path, ProfilePage.path);

      // 2. Explore -> My Skills -> top Back -> Explore -> top Back -> Home.
      router.go(SkillTreePage.path);
      await pumpFrames(tester);
      await tester.tap(find.text('My Skills'));
      await pumpFrames(tester);
      expect(find.text('My Skills'), findsNWidgets(2));
      await tester.tap(backBtn);
      await pumpFrames(tester);
      expect(
        router.routeInformationProvider.value.uri.path,
        SkillTreePage.path,
      );
      expect(find.text('My Skills'), findsOneWidget);
      await tester.tap(backBtn);
      await pumpFrames(tester);
      expect(router.routeInformationProvider.value.uri.path, ProfilePage.path);

      // 3. Linked Horse browse from Rider mode opens Horse browse notice +
      // level and installs local history; Back returns to Rider, then Home.
      router.go(SkillTreePage.path);
      await pumpFrames(tester);
      SkillTreePage.openSkill(router, 'horse.in_hand.leading');
      await pumpFrames(tester);
      expect(
        find.byKey(const Key('skillTreeV2HorseBrowseNotice')),
        findsOneWidget,
      );
      expect(find.text('Horse intro'), findsOneWidget);
      await tester.tap(backBtn);
      await pumpFrames(tester);
      expect(
        router.routeInformationProvider.value.uri.path,
        SkillTreePage.path,
      );
      expect(
        find.byKey(const Key('skillTreeV2HorseBrowseNotice')),
        findsNothing,
      );
      await tester.tap(backBtn);
      await pumpFrames(tester);
      expect(router.routeInformationProvider.value.uri.path, ProfilePage.path);
    },
  );

  testWidgets(
    'Two-row desktop header integrates Resources Search '
    'inline, suggestions, Sort, '
    'Overflow, and refined full-screen Resources layout',
    (tester) async {
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);

      final freshResource = Resource(
        id: 'fresh-res',
        name: 'Supple Shoulder-In Prep',
        description:
            'Short gymnastic preparation along the arena wall with quiet '
            'rein contact.',
        type: ResourceType.article,
        lastEditBy: 'Morgan',
        lastEditDate: DateTime.now().toUtc().subtract(const Duration(hours: 3)),
      );
      final olderResource = Resource(
        id: 'older-res',
        name: 'Relaxed Arena Walk',
        description: 'Build steady four-beat walk rhythm before work.',
        type: ResourceType.video,
        lastEditBy: 'Taylor',
        lastEditDate: DateTime.utc(2026, 11, 2),
      );
      when(
        resourcesRepo.getResources,
      ).thenAnswer((_) => Stream.value([freshResource, olderResource]));
      appCubit.emit(
        appCubit.state.copyWith(
          isGuest: false,
          user: const auth.User(
            id: 'rider-1',
            name: 'Alex',
            email: 'alex@example.com',
          ),
          usersProfile: RiderProfile(
            id: 'rider-1',
            name: 'Alex',
            email: 'alex@example.com',
          ),
          resources: [freshResource, olderResource],
          hasResourceCatalogue: true,
        ),
      );

      final router = Routes().router(
        settingsContoller: settingsController,
        appCubit: appCubit,
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(buildApp(router, theme: mainThemeDark));
      await pumpFrames(tester);
      router.go(ResourcesPage.path);
      await pumpFrames(tester);

      // 1. One two-row header, no ThemedAppBar or ShellPageToolbar.
      final barRect = tester.getRect(find.byType(DesktopTopNavigationBar));
      expect(barRect.height, inInclusiveRange(126.0, 138.0));
      expect(find.byType(ThemedAppBar), findsNothing);
      expect(find.byType(ShellPageToolbar), findsNothing);
      expect(
        find.descendant(
          of: find.byType(DesktopTopNavigationBar),
          matching: find.byKey(const Key('appBarSearchButton')),
        ),
        findsOneWidget,
      );

      // Tools sit to the right of branding. Destinations sit below both.
      final brandRect = tester.getRect(
        find.byKey(const Key('desktopTopNavWordmark')),
      );
      final toolsRect = tester.getRect(
        find.byKey(GuestSpotlightTour.resourcesHeaderKey),
      );
      final nav0Rect = tester.getRect(
        find.byKey(const Key('desktopNavDestination_0')),
      );
      expect(toolsRect.left, greaterThanOrEqualTo(brandRect.right));
      expect(toolsRect.bottom, lessThanOrEqualTo(nav0Rect.top));
      expect(brandRect.bottom, lessThan(nav0Rect.top));
      expect(toolsRect.right, closeTo(barRect.right - 12, 0.1));

      // 2. Full-screen Resources refinements at 1440px & 1920px:
      // Inline New pill beside title, no viewport-edge CornerBanner, Details
      // directly beneath description inside text column, and aligned FAB.
      expect(find.text('New'), findsOneWidget);
      final newBadgeRect = tester.getRect(
        find.byKey(const Key('resourceNewBadge_fresh-res')),
      );
      final titleRect = tester.getRect(find.text('Supple Shoulder-In Prep'));
      expect(newBadgeRect.left, greaterThan(titleRect.right - 2));
      expect(find.byType(CornerBanner), findsNothing);
      expect(newBadgeRect.left, lessThan(800));

      final descRect = tester.getRect(
        find.text(
          'Short gymnastic preparation along the arena wall with quiet rein '
          'contact.',
        ),
      );
      final detailsRect = tester.getRect(
        find.byKey(const Key('resourceDetailsToggle_fresh-res')),
      );
      expect(detailsRect.top, greaterThanOrEqualTo(descRect.bottom - 1));
      expect((detailsRect.left - descRect.left).abs(), lessThanOrEqualTo(24));

      // Signed-in FAB on 1920px stays aligned within 1600px workspace band.
      tester.view.physicalSize = const Size(1920, 1080);
      await pumpFrames(tester);
      final fabRect = tester.getRect(find.byType(FloatingActionButton));
      const contentRightEdge = (1920.0 + 1600.0) / 2.0; // 1760.0
      expect(fabRect.right, lessThanOrEqualTo(contentRightEdge));
      expect(fabRect.right, greaterThan(1680));

      // 3. Search takes the brand slot without introducing a third row.
      tester.view.physicalSize = const Size(1280, 800);
      await pumpFrames(tester);
      await tester.tap(find.byKey(const Key('appBarSearchButton')));
      await pumpFrames(tester);
      final expanded1280Bar = tester.getRect(
        find.byType(DesktopTopNavigationBar),
      );
      expect(expanded1280Bar.height, inInclusiveRange(126.0, 138.0));
      expect(
        find.descendant(
          of: find.byType(DesktopTopNavigationBar),
          matching: find.byKey(const Key('resourcesSearchTitle')),
        ),
        findsOneWidget,
      );

      // Search stays within Resources. Dictionary is a main destination.
      await tester.enterText(find.byType(TextField), 'Supple');
      await pumpFrames(tester);
      expect(find.text('Supple Shoulder-In Prep'), findsWidgets);

      final search = find.byKey(const Key('resourcesSearchTitle'));
      final beforeResize = tester.element(search);
      expect(find.byKey(const Key('desktopBrand')), findsNothing);
      expect(tester.getRect(search).center.dx, closeTo(640, 0.1));
      // Keep the same focused input across the inset and full-width layouts.
      tester.view.physicalSize = const Size(900, 800);
      await pumpFrames(tester);
      final fullWidthBar = tester.getRect(find.byType(DesktopTopNavigationBar));
      expect(fullWidthBar.height, inInclusiveRange(126.0, 138.0));
      expect(tester.element(search), same(beforeResize));
      expect(tester.getRect(search).center.dx, closeTo(450, 0.1));
      final input = tester.widget<TextField>(find.byType(TextField));
      expect(input.focusNode!.hasFocus, isTrue);
      expect(find.byKey(const Key('resourcesSearchTitle')), findsOneWidget);
      final option = find.byKey(const Key('resourceSearchOption_fresh-res'));
      expect(
        tester.getRect(option).top,
        greaterThanOrEqualTo(fullWidthBar.bottom),
      );
      expect(tester.getRect(option).center.dx, closeTo(450, 0.1));
      expect(
        find.byKey(const Key('desktopNavDestination_2')).hitTestable(),
        findsOneWidget,
      );

      expect(find.byTooltip('Search Dictionary'), findsNothing);
      expect(find.byKey(const Key('desktopNavDestination_3')), findsOneWidget);
      expect(appCubit.state.resourceSearchQuery, 'Supple');

      // Clear search via Escape returns focus to opener cleanly.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await pumpFrames(tester);
      expect(appCubit.state.isSearch, isFalse);

      // One menu groups the complete library options and writing actions.
      expect(find.byKey(const Key('desktopBrand')), findsOneWidget);
      await tester.tap(find.byKey(const Key('resourcesOverflowMenu')));
      await pumpFrames(tester);
      for (final status in ResourcesSortStatus.values) {
        final item = tester.widget<CheckedPopupMenuItem<Object>>(
          find.byKey(ValueKey('resourcesSort_${status.name}')),
        );
        expect(item.checked, status == ResourcesSortStatus.recent);
      }
      expect(
        find.byKey(const Key('resourcesMenuAddResource')),
        findsOneWidget,
      );
      await tester.tapAt(const Offset(10, 400));
      await pumpFrames(tester);

      // Light ClassicBlueGray theme & 2.0x text render cleanly without errors.
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpWidget(
        buildApp(router, theme: mainThemeLight, textScale: 2),
      );
      await pumpFrames(tester);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Increment 2: unified desktop header integrates Guest Home actions, '
    'measures 2.0x wordmark threshold, preserves needsProfile & <900px '
    'chrome, and keeps branch actions scoped',
    (tester) async {
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      tester.view.devicePixelRatio = 1;

      final router = Routes().router(
        settingsContoller: settingsController,
        appCubit: appCubit,
      );
      addTearDown(router.dispose);

      // 1. 1280x800 Guest Home: one two-row header, no duplicate AppTitle,
      // updated welcome copy, Search profiles and Take a tour.
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpWidget(buildApp(router, theme: mainThemeDark));
      await pumpFrames(tester);
      expect(find.byType(GuestProfile), findsOneWidget);
      expect(
        tester.getRect(find.byType(DesktopTopNavigationBar)).height,
        inInclusiveRange(126.0, 138.0),
      );
      expect(find.byType(ThemedAppBar), findsNothing);
      expect(find.byKey(const Key('guestAppBarWordmark')), findsNothing);
      expect(find.byType(AppTitle), findsNothing);
      expect(
        find.text('Build practical skills with your horse.'),
        findsOneWidget,
      );
      expect(find.text('Search profiles'), findsOneWidget);
      expect(find.text('Take a tour'), findsOneWidget);

      // At 1.2x nav text the brand stays centered as the tools adapt.
      tester.view.physicalSize = const Size(1024, 800);
      await tester.pumpWidget(
        buildApp(router, theme: mainThemeDark, textScale: 2),
      );
      await pumpFrames(tester);
      expect(find.byKey(const Key('desktopTopNavLogo')), findsOneWidget);
      tester.view.physicalSize = const Size(1100, 800);
      await pumpFrames(tester);
      expect(find.byKey(const Key('desktopTopNavWordmark')), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Below 900px restores phone AppBar wordmark + BottomNavigationBar.
      tester.view.physicalSize = const Size(820, 800);
      await tester.pumpWidget(buildApp(router, theme: mainThemeDark));
      await pumpFrames(tester);
      expect(find.byType(BottomNavigationBar), findsOneWidget);
      expect(find.byKey(const Key('guestAppBarWordmark')), findsOneWidget);

      // 2. Each wide branch owns its tools. Nested Settings inherits none.
      tester.view.physicalSize = const Size(1280, 800);
      await pumpFrames(tester);
      router.go(SkillTreePage.path);
      await pumpFrames(tester);
      expect(find.byKey(const Key('GuestSearchButton')), findsNothing);
      expect(find.byKey(const Key('appBarSearchButton')), findsNothing);
      final skillMenu = find.byKey(const Key('skillTreeV2AppBarOverflowMenu'));
      final dictionaryActions = find.byKey(
        const Key('dictionaryHeaderActions'),
      );
      final topBack = find.byKey(const Key('desktopTopNavBackButton'));
      expect(find.byType(ThemedAppBar), findsNothing);
      expect(topBack, findsOneWidget);
      expect(skillMenu, findsOneWidget);
      expect(dictionaryActions, findsNothing);
      router.go(DictionaryPage.path);
      await pumpFrames(tester);
      expect(find.byKey(const Key('GuestSearchButton')), findsNothing);
      expect(find.byKey(const Key('appBarSearchButton')), findsNothing);
      expect(find.byType(ThemedAppBar), findsNothing);
      expect(topBack, findsOneWidget);
      expect(skillMenu, findsNothing);
      expect(dictionaryActions, findsOneWidget);
      unawaited(router.push('/Settings'));
      await pumpFrames(tester);
      expect(find.byKey(const Key('GuestSearchButton')), findsNothing);
      expect(find.byKey(const Key('appBarSearchButton')), findsNothing);

      expect(skillMenu, findsNothing);
      expect(dictionaryActions, findsNothing);

      // 3. needsProfile signed-in state keeps its onboarding prompt cleanly.
      router.go(ProfilePage.path);
      await pumpFrames(tester);
      appCubit.emit(
        appCubit.state.copyWith(
          isGuest: false,
          user: const auth.User(
            id: 'new-rider',
            name: 'Sam',
            email: 'sam@example.com',
          ),
        ),
      );
      await pumpFrames(tester);
      expect(find.text('Set up your rider profile'), findsOneWidget);
      expect(find.byType(ThemedAppBar), findsNothing);
      expect(find.text('Search profiles'), findsOneWidget);
    },
  );

  testWidgets(
    'Unified header closure: Resource Search workflows, single AX labels, '
    'popup/modal preservation, async Back guard, FAB safe insets, and Guest copy',
    (tester) async {
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 860);

      final semanticsHandle = tester.ensureSemantics();
      try {

      final dupA = Resource(
        id: 'dup-a',
        name: 'Balanced Halt',
        description: 'Early ground lesson with quiet contact.',
        type: ResourceType.article,
        contentFormat: 'quill_delta_v1',
        content: r'[{"insert":"Ground lesson body\n"}]',
        lastEditBy: 'Morgan',
        lastEditDate: DateTime.utc(2026, 12, 2),
      );
      final dupB = Resource(
        id: 'dup-b',
        name: 'Balanced Halt',
        description: 'Follow-up saddle transition notes.',
        type: ResourceType.article,
        contentFormat: 'quill_delta_v1',
        content: r'[{"insert":"Mounted lesson body\n"}]',
        lastEditBy: 'Alex',
        lastEditDate: DateTime.utc(2026, 12),
      );
      final extra = [
        for (var i = 0; i < 12; i++)
          Resource(
            id: 'extra-$i',
            name: 'Trail Transition $i',
            description: 'Everyday barn practice $i.',
            type: ResourceType.article,
            lastEditBy: 'Rider $i',
            lastEditDate: DateTime.utc(2026, 11, 20 - i),
          ),
      ];
      final all = [dupA, dupB, ...extra];
      when(resourcesRepo.getResources).thenAnswer((_) => Stream.value(all));
      when(
        () => resourcesRepo.getResourceById('dup-b'),
      ).thenAnswer((_) async => dupB);
      when(
        () => resourcesRepo.getResourceById('dup-a'),
      ).thenAnswer((_) async => dupA);
      appCubit.emit(
        appCubit.state.copyWith(
          isGuest: true,
          resources: all,
          hasResourceCatalogue: true,
        ),
      );

      final router = Routes().router(
        settingsContoller: settingsController,
        appCubit: appCubit,
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(buildApp(router, theme: mainThemeDark));
      await pumpFrames(tester);

      // 1. Guest Home copy trimmed and single AX labels without tooltip dupes.
      expect(
        find.text('Build practical skills with your horse.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Horsemanship for daily care'),
        findsOneWidget,
      );
      expect(
        tester.getSemantics(find.byKey(const Key('GuestSearchButton'))).label,
        'Search profiles',
      );
      expect(
        tester.getSemantics(find.byKey(const Key('GuestTutorialButton'))).label,
        'Take a tour',
      );

      // Opening ProfileSearchDialog keeps Guest Home free of Back button.
      await tester.tap(find.byKey(const Key('GuestSearchButton')));
      await pumpFrames(tester);
      expect(find.byKey(const Key('ProfileSearchDialog')), findsOneWidget);
      expect(find.byKey(const Key('desktopTopNavBackButton')), findsNothing);
      await tester.tapAt(const Offset(10, 10));
      await pumpFrames(tester);

      // 2. Navigate to Resources; verify single AX labels and scroll + Clear.
      router.go(ResourcesPage.path);
      await pumpFrames(tester);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Search Resources')).label,
        'Search Resources',
      );
      expect(
        find.byTooltip('Resources menu, sort and filter: Most Recent'),
        findsOneWidget,
      );

      // Opening ResourcesOverflowMenu popup keeps header Search & Sort intact.
      await tester.tap(find.byKey(const Key('resourcesOverflowMenu')));
      await pumpFrames(tester);
      expect(find.byKey(const Key('appBarSearchButton')), findsOneWidget);
      expect(find.byKey(const Key('resourcesSort_recent')), findsOneWidget);
      await tester.tapAt(const Offset(10, 500));
      await pumpFrames(tester);

      // Scroll down before searching to verify Clear restores scroll position.
      await tester.drag(
        find.byKey(const Key('resourcesListScrollView')),
        const Offset(0, -320),
      );
      await pumpFrames(tester);
      final scrollView = tester.widget<CustomScrollView>(
        find.byKey(const Key('resourcesListScrollView')),
      );
      final savedOffset = scrollView.controller!.offset;
      expect(savedOffset, greaterThan(100));

      // Open Search, submit free text -> active search banner + Clear restores.
      await tester.tap(find.byKey(const Key('appBarSearchButton')));
      await pumpFrames(tester);
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('resourcesSearchTitle')),
          matching: find.byType(TextField),
        ),
        'Trail Transition 9',
      );
      await pumpFrames(tester);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await pumpFrames(tester);
      expect(
        find.byKey(const Key('resourcesSearchResultsBanner')),
        findsOneWidget,
      );
      expect(find.text('Trail Transition 9'), findsOneWidget);
      await tester.tap(find.byKey(const Key('resourcesClearSearchButton')));
      await pumpFrames(tester);
      expect(
        find.byKey(const Key('resourcesSearchResultsBanner')),
        findsNothing,
      );
      expect(scrollView.controller!.offset, closeTo(savedOffset, 2.0));

      // Selecting duplicate-title second option opens exact ID dup-b.
      await tester.tap(find.byKey(const Key('appBarSearchButton')));
      await pumpFrames(tester);
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('resourcesSearchTitle')),
          matching: find.byType(TextField),
        ),
        'Balanced Halt',
      );
      await pumpFrames(tester);
      await tester.tap(find.byKey(const Key('resourceSearchOption_dup-b')));
      await pumpFrames(tester);
      expect(
        router.routeInformationProvider.value.uri.path,
        '/Resources/Article/dup-b',
      );
      await tester.tap(find.byKey(const Key('desktopTopNavBackButton')));
      await pumpFrames(tester);
      expect(
        router.routeInformationProvider.value.uri.path,
        ResourcesPage.path,
      );

      // No-match state keeps Clear available without a separate lookup.
      await tester.tap(find.byKey(const Key('appBarSearchButton')));
      await pumpFrames(tester);
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('resourcesSearchTitle')),
          matching: find.byType(TextField),
        ),
        'xyznotfound',
      );
      await pumpFrames(tester);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await pumpFrames(tester);
      expect(
        find.byKey(const Key('resourcesSearchEmptyState')),
        findsOneWidget,
      );
      expect(find.text('Search Dictionary'), findsNothing);
      expect(find.text('Clear search'), findsOneWidget);
      await tester.tap(find.byKey(const Key('resourcesClearSearchButton')));
      await pumpFrames(tester);

      // 3. FAB right safe-area inset clamped at wide widths (LTR & RTL).
      appCubit.emit(
        appCubit.state.copyWith(
          isGuest: false,
          user: const auth.User(
            id: 'rider-1',
            name: 'Alex',
            email: 'alex@example.com',
          ),
          usersProfile: RiderProfile(
            id: 'rider-1',
            name: 'Alex',
            email: 'alex@example.com',
          ),
        ),
      );
      await tester.pumpWidget(
        buildApp(
          router,
          theme: mainThemeDark,
          viewPadding: const EdgeInsets.only(right: 80, bottom: 24),
        ),
      );
      await pumpFrames(tester);
      for (final width in [1200.0, 1216.0, 1280.0, 1920.0]) {
        tester.view.physicalSize = Size(width, 860);
        await pumpFrames(tester);
        final fabRect = tester.getRect(
          find.byKey(const Key('resourcesFloatingActionButton')),
        );
        expect(fabRect.right, lessThanOrEqualTo(width - 80.0));
      }

      // 4. Async declined Back handler aborts safely if branch switches.
      final completer = Completer<bool>();
      final token = Object();
      final controller = NavigationShellScope.controllerOf(
        tester.element(find.byType(ResourcesView)),
      )!..registerBackHandler(token, () => completer.future);
      addTearDown(() => controller.unregisterBackHandler(token));
      await tester.tap(find.byKey(const Key('desktopTopNavBackButton')));
      await tester.tap(find.byKey(const Key('desktopNavDestination_3')));
      await pumpFrames(tester);
      completer.complete(false);
      await pumpFrames(tester);
      expect(
        router.routeInformationProvider.value.uri.path,
        DictionaryPage.path,
      );
      } finally {
        semanticsHandle.dispose();
      }
    },
  );

  testWidgets(
    'Search & popup closure: live option sync, keyboard reveal, item menu '
    'cleanup, scroll refine, and same-page Back replacement',
    (tester) async {
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 860);

      final items = [
        for (var i = 1; i <= 15; i++)
          Resource(
            id: 'g-$i',
            name: 'Groundwork $i',
            description: 'Calm step-by-step barn exercise $i.',
            type: ResourceType.article,
            contentFormat: 'quill_delta_v1',
            content: '[{"insert":"Lesson $i\\n"}]',
            lastEditBy: 'Coach',
            lastEditDate: DateTime.utc(2026, 12, 16).subtract(
              Duration(days: i),
            ),
          ),
      ];
      when(resourcesRepo.getResources).thenAnswer((_) => Stream.value(items));
      for (final item in items) {
        when(
          () => resourcesRepo.getResourceById(item.id!),
        ).thenAnswer((_) async => item);
      }
      appCubit.emit(
        appCubit.state.copyWith(
          isGuest: false,
          user: const auth.User(
            id: 'rider-1',
            name: 'Alex',
            email: 'alex@example.com',
          ),
          usersProfile: RiderProfile(
            id: 'rider-1',
            name: 'Alex',
            email: 'alex@example.com',
            savedResourcesList: const ['g-2'],
          ),
          resources: items,
          hasResourceCatalogue: true,
        ),
      );

      final router = Routes().router(
        settingsContoller: settingsController,
        appCubit: appCubit,
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(buildApp(router, theme: mainThemeDark));
      await pumpFrames(tester);
      router.go(ResourcesPage.path);
      await pumpFrames(tester);

      final searchField = find.descendant(
        of: find.byKey(const Key('resourcesSearchTitle')),
        matching: find.byType(TextField),
      );

      // 1. Scroll down, search, scroll results, refine -> jumps to 0;
      // Clear restores original offset.
      final scrollView = tester.widget<CustomScrollView>(
        find.byKey(const Key('resourcesListScrollView')),
      );
      scrollView.controller!.jumpTo(400);
      await pumpFrames(tester);
      await tester.tap(find.byKey(const Key('appBarSearchButton')));
      await pumpFrames(tester);
      await tester.enterText(searchField, 'Groundwork');
      await pumpFrames(tester);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await pumpFrames(tester);
      scrollView.controller!.jumpTo(600);
      await pumpFrames(tester);
      await tester.tap(find.byKey(const Key('appBarSearchButton')));
      await pumpFrames(tester);
      await tester.enterText(searchField, 'Groundwork 1');
      await pumpFrames(tester);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await pumpFrames(tester);
      expect(scrollView.controller!.offset, 0);
      await tester.tap(find.byKey(const Key('resourcesClearSearchButton')));
      await pumpFrames(tester);
      expect(scrollView.controller!.offset, closeTo(400, 1));

      // 2. Switching Sort -> Saved updates dropdown dynamically on refocus;
      // live removal drops stale option.
      await tester.tap(find.byKey(const Key('appBarSearchButton')));
      await pumpFrames(tester);
      await tester.enterText(searchField, 'Groundwork');
      await pumpFrames(tester);
      expect(find.byKey(const Key('resourceSearchOption_g-1')), findsOneWidget);
      await tester.tap(find.byKey(const Key('resourcesOverflowMenu')));
      await pumpFrames(tester);
      await tester.tap(find.byKey(const Key('resourcesSort_saved')));
      await pumpFrames(tester);
      await tester.tap(searchField);
      await pumpFrames(tester);
      expect(find.byKey(const Key('resourceSearchOption_g-1')), findsNothing);
      expect(find.byKey(const Key('resourceSearchOption_g-2')), findsOneWidget);

      appCubit.emit(
        appCubit.state.copyWith(
          resourcesSortStatus: ResourcesSortStatus.recent,
        ),
      );
      await pumpFrames(tester);
      await tester.tap(searchField);
      await pumpFrames(tester);

      // Removing the highlighted result must not open its former neighbor.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await pumpFrames(tester);
      appCubit.emit(
        appCubit.state.copyWith(
          resources: items.where((item) => item.id != 'g-2').toList(),
        ),
      );
      await pumpFrames(tester);
      expect(find.byKey(const Key('resourceSearchOption_g-2')), findsNothing);
      expect(find.byKey(const Key('resourceSearchOption_g-3')), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await pumpFrames(tester);
      expect(
        router.routeInformationProvider.value.uri.path,
        ResourcesPage.path,
      );
      expect(appCubit.state.resourceSearchQuery, 'Groundwork');
      appCubit.emit(appCubit.state.copyWith(resources: items));
      await pumpFrames(tester);
      await tester.tap(find.byKey(const Key('appBarSearchButton')));
      await pumpFrames(tester);

      // 3. Nine Down presses reveal g-10 before refining the query.
      for (var i = 0; i < 9; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump(const Duration(milliseconds: 50));
      }
      await pumpFrames(tester);
      expect(
        find.byKey(const Key('resourceSearchOption_g-10')).hitTestable(),
        findsOneWidget,
      );
      // Refining a scrolled dropdown resets its own scroll position.
      await tester.enterText(searchField, 'Groundw');
      await pumpFrames(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await pumpFrames(tester);
      expect(
        find.byKey(const Key('resourceSearchOption_g-2')).hitTestable(),
        findsOneWidget,
      );
      // Removing an earlier row moves the highlight with its resource ID.
      appCubit.emit(appCubit.state.copyWith(resources: items.skip(1).toList()));
      await pumpFrames(tester);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await pumpFrames(tester);
      expect(
        router.routeInformationProvider.value.uri.path,
        '/Resources/Article/g-2',
      );
      appCubit.emit(appCubit.state.copyWith(resources: items));
      await tester.tap(find.byKey(const Key('desktopTopNavBackButton')));
      await pumpFrames(tester);
      await tester.tap(find.byKey(const Key('resourcesClearSearchButton')));
      await pumpFrames(tester);
      scrollView.controller!.jumpTo(0);
      await pumpFrames(tester);

      // 4. Open item overflow menu -> header Back dismisses popup first;
      // tab switch never leaves menu open on return.
      await tester.tap(find.byKey(const Key('resourceActions_g-1')));
      await pumpFrames(tester);
      expect(find.text('Report'), findsOneWidget);
      await tester.tapAt(
        tester.getCenter(find.byKey(const Key('desktopTopNavBackButton'))),
      );
      await pumpFrames(tester);
      expect(find.text('Report'), findsNothing);
      expect(
        router.routeInformationProvider.value.uri.path,
        ResourcesPage.path,
      );

      await tester.tap(find.byKey(const Key('resourceActions_g-1')));
      await pumpFrames(tester);
      final skillTreeBtn = find.byKey(const Key('desktopNavDestination_1'));
      await tester.tapAt(tester.getCenter(skillTreeBtn));
      await pumpFrames(tester);
      if (router.routeInformationProvider.value.uri.path ==
          ResourcesPage.path) {
        await tester.tap(skillTreeBtn);
        await pumpFrames(tester);
      }
      expect(
        router.routeInformationProvider.value.uri.path,
        SkillTreePage.path,
      );
      await tester.tap(find.byKey(const Key('desktopNavDestination_2')));
      await pumpFrames(tester);
      expect(find.text('Report'), findsNothing);

      // 5. Same-page handler replacement cancels stale delayed false result.
      final pending = Completer<bool>();
      final token = Object();
      final controller = NavigationShellScope.controllerOf(
        tester.element(find.byType(ResourcesView)),
      )!..registerBackHandler(token, () => pending.future);
      addTearDown(() => controller.unregisterBackHandler(token));
      await tester.tap(find.byKey(const Key('desktopTopNavBackButton')));
      controller
        ..unregisterBackHandler(token)
        ..registerBackHandler(token, () => true);
      pending.complete(false);
      await pumpFrames(tester);
      expect(
        router.routeInformationProvider.value.uri.path,
        ResourcesPage.path,
      );
    },
  );

  testWidgets(
    'Desktop ArticleReaderPage and ResourceCommentPage omit duplicate AppBar, '
    'use shell Back, and keep seamless AppScaffoldBackdrop across themes',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final sampleArticle = Resource(
        id: 'art-reader-1',
        type: ResourceType.article,
        name: 'Desktop Reader Guide',
        description: 'Plain Horsemanship Reading.',
        content: r'[{"insert":"Readable body text\n"}]',
        contentFormat: 'quill_delta_v1',
        lastEditBy: 'morgan@example.com',
        lastEditDate: DateTime(2026),
      );
      when(
        () => resourcesRepo.getResources(),
      ).thenAnswer((_) => Stream.value(<Resource>[sampleArticle]));
      appCubit.emit(
        appCubit.state.copyWith(
          resources: <Resource>[sampleArticle],
          resource: sampleArticle,
          hasResourceCatalogue: true,
        ),
      );

      for (final theme in <ThemeData>[
        mainThemeDark,
        mainThemeLight,
        springThemeDark,
      ]) {
        final router = Routes().router(
          settingsContoller: settingsController,
          appCubit: appCubit,
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(buildApp(router, theme: theme));
        await pumpFrames(tester);

        // AppScaffoldBackdrop wraps the NavigationView shell seamlessly.
        expect(
          find.ancestor(
            of: find.byType(DesktopTopNavigationBar),
            matching: find.byType(AppScaffoldBackdrop),
          ),
          findsWidgets,
        );

        router.go('/Resources/Article/art-reader-1');
        await pumpFrames(tester);
        expect(find.byType(ArticleReaderPage), findsOneWidget);
        expect(find.byType(DesktopTopNavigationBar), findsOneWidget);
        expect(find.byType(ThemedAppBar), findsNothing);
        expect(find.text('Article'), findsOneWidget);

        await tester.tap(find.byKey(const Key('desktopTopNavBackButton')));
        await pumpFrames(tester);
        expect(
          router.routeInformationProvider.value.uri.path,
          ResourcesPage.path,
        );
      }

      // Phone layout preserves ThemedAppBar on ResourceCommentPage.
      tester.view.physicalSize = const Size(390, 844);
      final phoneRouter = Routes().router(
        settingsContoller: settingsController,
        appCubit: appCubit,
      );
      addTearDown(phoneRouter.dispose);
      await tester.pumpWidget(buildApp(phoneRouter, theme: mainThemeDark));
      await pumpFrames(tester);
      phoneRouter.go('/Resources/Comments/art-reader-1');
      await pumpFrames(tester);
      expect(find.byType(ThemedAppBar), findsOneWidget);
      expect(find.byType(DesktopTopNavigationBar), findsNothing);
    },
  );
}
