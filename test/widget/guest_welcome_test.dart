import 'package:authentication_repository/authentication_repository.dart';
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/App/Routes/routes.dart';
import 'package:horseandriderscompanion/CommonWidgets/appbar_title.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_page.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/Guest/guest_profile.dart';
import 'package:horseandriderscompanion/MainPages/Profiles/RiderProfile/profile_page.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resources_page.dart';
import 'package:horseandriderscompanion/MainPages/SkillTree/skill_tree_page.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/Settings/settings_controller.dart';
import 'package:horseandriderscompanion/Settings/settings_controller_scope.dart';
import 'package:horseandriderscompanion/Settings/settings_service.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';
import 'package:horseandriderscompanion/Utilities/SharedPreferences/shared_prefs.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/app_test_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SkillTreeV2Repository v2Repo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefs().init();
    final v2Store = await const AssetCurriculumV2Loader().loadInMemoryStore();
    v2Repo = SkillTreeV2Repository(store: v2Store);
  });

  testWidgets(
    'GuestProfile renders Direction B 4-card 2x2 grid on desktop, stacks on '
    'mobile, and routes each starting door accurately',
    (tester) async {
      final harness = await AppTestHarness.create();
      addTearDown(harness.close);
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      harness.cubit.emit(
        harness.cubit.state.copyWith(
          isGuest: true,
          pageStatus: AppPageStatus.loaded,
        ),
      );
      when(
        harness.resources.getResources,
      ).thenAnswer((_) => const Stream.empty());
      when(
        () => harness.resources.getResourcesForSkill(
          skillId: any(named: 'skillId'),
        ),
      ).thenAnswer((_) => const Stream.empty());

      final settings = SettingsController(SettingsService());
      await settings.loadSettings();
      addTearDown(settings.dispose);

      final router = Routes().router(
        settingsContoller: settings,
        appCubit: harness.cubit,
      );
      addTearDown(router.dispose);

      // 1. Desktop layout: 2x2 grid of 4 equal starting doors.
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 920);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        SettingsControllerScope(
          controller: settings,
          child: MultiRepositoryProvider(
            providers: [
              RepositoryProvider<ResourcesRepository>.value(
                value: harness.resources,
              ),
              RepositoryProvider<SkillTreeV2Repository>.value(value: v2Repo),
            ],
            child: BlocProvider<AppCubit>.value(
              value: harness.cubit,
              child: MaterialApp.router(
                theme: mainThemeDark,
                routerConfig: router,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // On desktop (>= 900), branding lives once in DesktopTopNavigationBar
      // while Guest Search & Tutorial pills share the unified center slot.
      expect(find.byType(GuestProfile), findsOneWidget);
      expect(find.byKey(const Key('guestAppBarWordmark')), findsNothing);
      expect(find.byType(AppTitle), findsNothing);
      expect(find.text('Welcome'), findsNothing);
      expect(find.byKey(const Key('GuestSearchButton')), findsOneWidget);
      expect(find.byKey(const Key('GuestTutorialButton')), findsOneWidget);
      expect(find.byKey(const Key('guestWelcomeCard')), findsOneWidget);
      final welcomeTitle = find.text('Build practical skills with your horse.');
      expect(welcomeTitle, findsOneWidget);
      expect(find.byKey(const Key('guestCreateAccount')), findsOneWidget);
      expect(find.byKey(const Key('guestSignIn')), findsOneWidget);
      expect(
        tester.getTopLeft(find.byKey(const Key('guestCreateAccount'))).dy,
        greaterThan(tester.getBottomLeft(welcomeTitle).dy),
      );
      expect(find.text('Where would you like to start?'), findsOneWidget);

      final basicsCard = find.byKey(const Key('guestStartBasicsCard'));
      final skillsCard = find.byKey(const Key('guestExploreSkillTreeCard'));
      final dictionaryCard = find.byKey(const Key('guestExploreDictionary'));
      final resourcesCard = find.byKey(const Key('guestExploreResourcesCard'));
      expect(basicsCard, findsOneWidget);
      expect(skillsCard, findsOneWidget);
      expect(dictionaryCard, findsOneWidget);
      expect(resourcesCard, findsOneWidget);

      // 2x2 grid on desktop: Basics & Skill Tree on top row; Dictionary &
      // Resources on bottom row.
      expect(
        tester.getTopLeft(basicsCard).dy,
        tester.getTopLeft(skillsCard).dy,
      );
      expect(
        tester.getTopLeft(skillsCard).dx,
        greaterThan(tester.getTopLeft(basicsCard).dx),
      );
      expect(
        tester.getTopLeft(dictionaryCard).dy,
        greaterThan(tester.getBottomLeft(basicsCard).dy),
      );
      expect(
        tester.getTopLeft(dictionaryCard).dy,
        tester.getTopLeft(resourcesCard).dy,
      );
      expect(
        tester.getTopLeft(resourcesCard).dx,
        greaterThan(tester.getTopLeft(dictionaryCard).dx),
      );

      // Card 1: Start with the basics -> Health Monitoring (Introductory).
      await tester.tap(basicsCard);
      await tester.pumpAndSettle();
      final basicsUri = router.routeInformationProvider.value.uri;
      expect(basicsUri.path, SkillTreePage.path);
      expect(
        basicsUri.queryParameters[SkillTreePage.skillPathParam],
        'rider.husbandry.health_monitoring',
      );
      expect(basicsUri.queryParameters['level'], 'Introductory');
      expect(find.text('Health Monitoring'), findsWidgets);

      // Card 2: Sharpen your horsemanship -> /SkillTree?start=discover with
      // Already experienced pre-selected.
      router.goNamed(ProfilePage.name);
      await tester.pumpAndSettle();
      await tester.ensureVisible(skillsCard);
      await tester.tap(skillsCard);
      await tester.pumpAndSettle();
      final discoverUri = router.routeInformationProvider.value.uri;
      expect(discoverUri.path, SkillTreePage.path);
      expect(
        discoverUri.queryParameters[SkillTreePage.startQueryParam],
        SkillTreePage.startDiscoverValue,
      );
      final experiencedChip = tester.widget<ChoiceChip>(
        find.byKey(const Key('skillTreeV2LandingExperienced')),
      );
      expect(experiencedChip.selected, isTrue);
      expect(
        find.byKey(const Key('skillTreeV2LandingShowAnother')),
        findsOneWidget,
      );

      // Return to GuestProfile on mobile layout: 1-column vertical stack
      // with its mobile ThemedAppBar & wordmark restored.
      tester.view.physicalSize = const Size(420, 840);
      router.goNamed(ProfilePage.name);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('guestAppBarWordmark')), findsOneWidget);
      expect(find.byType(AppTitle), findsOneWidget);

      expect(
        tester.getTopLeft(skillsCard).dy,
        greaterThan(tester.getBottomLeft(basicsCard).dy),
      );
      expect(
        tester.getTopLeft(dictionaryCard).dy,
        greaterThan(tester.getBottomLeft(skillsCard).dy),
      );
      expect(
        tester.getTopLeft(resourcesCard).dy,
        greaterThan(tester.getBottomLeft(dictionaryCard).dy),
      );

      // Card 3: Look up a horse term -> /Dictionary.
      await tester.ensureVisible(dictionaryCard);
      await tester.tap(dictionaryCard);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 280));
      expect(
        router.routeInformationProvider.value.uri.path,
        DictionaryPage.path,
      );

      // Card 4: Watch & read guides -> /Resources.
      router.goNamed(ProfilePage.name);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 280));
      await tester.ensureVisible(resourcesCard);
      await tester.tap(resourcesCard);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 280));
      expect(
        router.routeInformationProvider.value.uri.path,
        ResourcesPage.path,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'GuestProfile light theme & needsProfile state preserve setup prompt',
    (tester) async {
      final harness = await AppTestHarness.create();
      addTearDown(harness.close);
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      harness.cubit.emit(
        harness.cubit.state.copyWith(
          isGuest: false,
          user: const User(
            id: 'u-new',
            name: 'New Rider',
            email: 'new@example.com',
          ),
          pageStatus: AppPageStatus.loaded,
        ),
      );

      await tester.pumpWidget(
        BlocProvider<AppCubit>.value(
          value: harness.cubit,
          child: MaterialApp(theme: mainThemeLight, home: const GuestProfile()),
        ),
      );
      await tester.pump();

      expect(find.text('Set up your rider profile'), findsOneWidget);
      expect(find.text('Set up profile'), findsOneWidget);
      expect(find.byKey(const Key('guestCreateAccount')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
