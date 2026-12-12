import 'dart:async';

import 'package:authentication_repository/authentication_repository.dart'
    as auth;
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/App/Routes/routes.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_page.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/HorseProfile/horse_profile_page.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/RiderProfile/profile_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_reader_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_comment_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resources_page.dart';
import 'package:horseandriderscompanion/MainPages/SkillTree/skill_tree_page.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_view.dart';
import 'package:horseandriderscompanion/Settings/settings_controller.dart';
import 'package:horseandriderscompanion/Settings/settings_controller_scope.dart';
import 'package:horseandriderscompanion/Settings/settings_service.dart';
import 'package:horseandriderscompanion/Settings/settings_view.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';
import 'package:horseandriderscompanion/Utilities/SharedPreferences/shared_prefs.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/visual_test_helpers.dart';

class _MockAuthRepo extends Mock implements auth.AuthenticationRepository {}

class _MockMessagesRepo extends Mock implements MessagesRepository {}

class _MockSkillRepo extends Mock implements SkillTreeRepository {}

class _MockResourcesRepo extends Mock implements ResourcesRepository {}

class _MockRiderRepo extends Mock implements RiderProfileRepository {}

class _MockHorseRepo extends Mock implements HorseProfileRepository {}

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
                  child: child,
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
    'safe-area insets and 2.0x system text (clamped to 1.5x in bar), and '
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
      expect(
        bar.items.map((item) => item.label).toList(),
        ['Profile', 'Skill Tree', 'Resources', 'Dictionary'],
      );
      expect(bar.currentIndex, 0);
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

      // Switch to Resources tab for populated visual captures.
      await tester.tap(find.text('Resources'));
      await pumpFrames(tester);
      expect(appCubit.state.index, 2);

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
      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('fourNavShot')),
        'phone_nav_horse_dark_1x_390x844.png',
      );

      // Reset to Rider mode and verify Light theme at 1.0x.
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
      await captureBoundaryArtifact(
        tester,
        find.byKey(const ValueKey('fourNavShot')),
        'phone_nav_light_1x_390x844.png',
      );

      // Verify true 2.0x system text scaling clamps bottom nav to 1.5x with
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
      expect(bar2x.selectedFontSize, closeTo(18, 0.1));
      expect(bar2x.unselectedFontSize, closeTo(18, 0.1));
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
    'desktop rail includes Dictionary, and Horse mode preserves active Horse '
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

      // Desktop rail keeps all 4 destinations functional.
      await tester.pumpWidget(buildApp(router));
      await pumpFrames(tester);
      router.go(DictionaryPage.path);
      await pumpFrames(tester);
      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.destinations.length, 4);
      expect(rail.selectedIndex, 3);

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
      router.go(ResourcesPage.path);
      await pumpFrames(tester);
      await tester.tap(find.byType(BackButton).first);
      await pumpFrames(tester);
      expect(
        router.routeInformationProvider.value.uri.path,
        '/Horse_Profile/atlas',
      );
      expect(appCubit.state.isForRider, isFalse);
      expect(appCubit.state.horseProfile?.id, 'atlas');
    },
  );
}
