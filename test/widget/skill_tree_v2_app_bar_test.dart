import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/App/Routes/routes.dart';
import 'package:horseandriderscompanion/CommonWidgets/appbar_title.dart';
import 'package:horseandriderscompanion/CommonWidgets/themed_app_bar.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_view.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/skill_tree_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_view.dart';
import 'package:horseandriderscompanion/Settings/settings_controller.dart';
import 'package:horseandriderscompanion/Settings/settings_controller_scope.dart';
import 'package:horseandriderscompanion/Settings/settings_service.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';

import '../support/app_test_harness.dart';
import '../support/visual_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<SkillFamily> curriculumFamilies;
  late List<CurriculumSkill> curriculumSkills;
  setUpAll(() async {
    await loadPortableTestFonts();
    const loader = AssetCurriculumV2Loader();
    curriculumFamilies = await loader.loadFamilies();
    curriculumSkills = await loader.loadSkills();
  });

  testWidgets('The shell owns one Skill Tree menu and Back across resizes', (
    tester,
  ) async {
    final harness = await AppTestHarness.create();
    addTearDown(harness.close);
    harness.cubit.emit(
      harness.cubit.state.copyWith(isGuest: true, hasResourceCatalogue: true),
    );
    final settings = SettingsController(SettingsService());
    await settings.loadSettings();
    addTearDown(settings.dispose);
    final router = Routes().router(
      settingsContoller: settings,
      appCubit: harness.cubit,
    )..go('/SkillTree');
    addTearDown(router.dispose);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    await tester.pumpWidget(
      SettingsControllerScope(
        controller: settings,
        child: BlocProvider<AppCubit>.value(
          value: harness.cubit,
          child: RepositoryProvider<SkillTreeV2Repository>.value(
            value: SkillTreeV2Repository(store: InMemorySkillTreeV2Store()),
            child: MaterialApp.router(
              theme: mainThemeLight,
              routerConfig: router,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final menu = find.byKey(const Key('skillTreeV2AppBarOverflowMenu'));
    final pageBack = find.byKey(const Key('skillTreeV2AppBarBackButton'));
    final desktopBack = find.byKey(const Key('desktopTopNavBackButton'));
    expect(find.byType(ThemedAppBar), findsNothing);
    expect(pageBack, findsNothing);
    expect(desktopBack, findsOneWidget);
    expect(
      find.descendant(of: find.byType(DesktopTopNavigationBar), matching: menu),
      findsOneWidget,
    );
    expect(tester.getSize(menu).shortestSide, greaterThanOrEqualTo(48));
    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('skillTreeV2MenuSuggestImprovement')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('skillTreeV2MenuAdminEditDraft')),
      findsNothing,
    );
    expect(find.byKey(const Key('skillTreeV2MenuMySuggestions')), findsNothing);
    await tester.tapAt(const Offset(4, 400));
    await tester.pumpAndSettle();

    SkillTreeSpotlightTour.isTourActive.value = true;
    addTearDown(() => SkillTreeSpotlightTour.isTourActive.value = false);
    for (final width in [899.0, 900.0, 1280.0]) {
      tester.view.physicalSize = Size(width, 900);
      await tester.pumpAndSettle();
      expect(menu, findsOneWidget);
      expect(
        find.byKey(SkillTreeSpotlightTour.overflowMenuKey),
        findsOneWidget,
      );
      expect(pageBack, width < 900 ? findsOneWidget : findsNothing);
      expect(desktopBack, width < 900 ? findsNothing : findsOneWidget);
    }
    SkillTreeSpotlightTour.isTourActive.value = false;
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'SkillTreeV2View app bar shows AppTitle wordmark on wide screens and '
    'compact logo on narrow screens while preserving navigation and actions',
    (tester) async {
      final harness = await AppTestHarness.create();
      addTearDown(harness.close);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.devicePixelRatio = 1;

      Widget buildApp() => BlocProvider<AppCubit>.value(
        value: harness.cubit,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: mainThemeDark,
          home: const SkillTreeV2View(),
        ),
      );

      // Wide viewport -> full AppTitle wordmark.
      tester.view.physicalSize = const Size(1024, 900);
      await tester.pumpWidget(buildApp());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byType(AppTitle), findsOneWidget);
      expect(
        find.byKey(const Key('skillTreeV2AppBarWordmark')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('skillTreeV2AppBarCompactLogo')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('skillTreeV2AppBarBackButton')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('skillTreeV2AppBarOverflowMenu')),
        findsOneWidget,
      );
      // Redundant 'Skill Tree' text should not appear inside the AppBar.
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Skill Tree'),
        ),
        findsNothing,
      );

      // Narrow viewport -> compact horse-shield logo.
      tester.view.physicalSize = const Size(360, 900);
      await tester.pumpWidget(buildApp());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(
        find.byKey(const Key('skillTreeV2AppBarCompactLogo')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('skillTreeV2AppBarWordmark')), findsNothing);
      expect(
        find.byKey(const Key('skillTreeV2AppBarBackButton')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('skillTreeV2AppBarOverflowMenu')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Verified Admin retains overflow menu including Edit Curriculum Draft and '
    'My Suggestions on an open skill reader',
    (tester) async {
      final harness = await AppTestHarness.create();
      addTearDown(harness.close);
      harness.cubit.emit(
        harness.cubit.state.copyWith(
          isGuest: false,
          hasResourceCatalogue: true,
          user: harness.cubit.state.user.copyWith(
            isGuest: false,
            email: 'admin@example.com',
            emailVerified: true,
            isAdmin: true,
          ),
        ),
      );
      final settings = SettingsController(SettingsService());
      await settings.loadSettings();
      addTearDown(settings.dispose);
      final router = Routes().router(
        settingsContoller: settings,
        appCubit: harness.cubit,
      )..go('/SkillTree?skillId=rider.mounted.walk');
      addTearDown(router.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);

      await tester.pumpWidget(
        SettingsControllerScope(
          controller: settings,
          child: BlocProvider<AppCubit>.value(
            value: harness.cubit,
            child: RepositoryProvider<SkillTreeV2Repository>.value(
              value: SkillTreeV2Repository(
                store: InMemorySkillTreeV2Store(
                  families: curriculumFamilies,
                  skills: curriculumSkills,
                ),
              ),
              child: MaterialApp.router(
                theme: mainThemeDark,
                routerConfig: router,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final overflowMenu = find.byKey(
        const Key('skillTreeV2AppBarOverflowMenu'),
      );
      expect(overflowMenu, findsOneWidget);
      expect(find.byKey(const Key('skillTreeV2ShareSkill')), findsNothing);

      await tester.tap(overflowMenu);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('skillTreeV2MenuAdminEditDraft')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('skillTreeV2MenuMySuggestions')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('skillTreeV2MenuShareSkill')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
