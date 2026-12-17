// ignore_for_file: lines_longer_than_80_chars

import 'dart:async';
import 'dart:io';

import 'package:authentication_repository/authentication_repository.dart'
    as auth;
import 'package:bloc_test/bloc_test.dart';
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/App/Routes/routes.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_shell_scope.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_view.dart';
import 'package:horseandriderscompanion/MainPages/Onboarding/skill_tree_spotlight_tour.dart';
import 'package:horseandriderscompanion/MainPages/SkillTree/skill_tree_page.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/cubit/skill_tree_v2_cubit.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/illustrated_category_gallery.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_category_illustration.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_detail_v2_panel.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_family_icon.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_family_list_v2.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_tree_motion.dart';
import 'package:horseandriderscompanion/Settings/settings_controller.dart';
import 'package:horseandriderscompanion/Settings/settings_controller_scope.dart';
import 'package:horseandriderscompanion/Settings/settings_service.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';
import 'package:horseandriderscompanion/Utilities/SharedPreferences/shared_prefs.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockAppCubit extends MockCubit<AppState> implements AppCubit {}

class _MockResourcesStore extends Mock implements ResourcesStore {}

const _riderEmail = 'alex@example.com';
const _horseId = 'horse-comet';
const _horseName = 'Comet';

AppState _riderAppState({bool isForRider = true, HorseProfile? horseProfile}) {
  final rider = RiderProfile(id: _riderEmail, email: _riderEmail, name: 'Alex');
  return const AppState.authenticated(
    auth.User(id: 'uid-alex', name: 'Alex', email: _riderEmail),
  ).copyWith(
    isGuest: false,
    isForRider: isForRider,
    usersProfile: rider,
    horseProfile: horseProfile,
    hasResourceCatalogue: true,
    resources: const [],
  );
}

({
  GoRouter router,
  Future<void> Function(
    Size size,
    WidgetTester tester, {
    ThemeData? themeOverride,
  })
  mount,
})
_createShellHarness({
  required AppCubit appCubit,
  required SkillTreeV2Repository repository,
  required SettingsController settings,
  String initialLocation = SkillTreePage.path,
}) {
  final rootNavKey = GlobalKey<NavigatorState>();
  final navEvents = ShellNavigationNotifier();
  final branchKeys = List.generate(4, (_) => GlobalKey<NavigatorState>());
  final rootObserver = ShellNavigatorObserver(navEvents);
  final branchObservers = List.generate(
    4,
    (_) => ShellNavigatorObserver(navEvents),
  );
  final router = GoRouter(
    navigatorKey: rootNavKey,
    observers: [rootObserver],
    initialLocation: initialLocation,
    routes: [
      StatefulShellRoute(
        builder: (_, _, shell) => NavigationView(
          rootNavigatorKey: rootNavKey,
          rootObserver: rootObserver,
          branchNavigatorKeys: branchKeys,
          branchObservers: branchObservers,
          navigationEvents: navEvents,
          child: shell,
        ),
        navigatorContainerBuilder: (_, shell, children) =>
            BranchSlideContainer(navigationShell: shell, children: children),
        branches: [
          StatefulShellBranch(
            navigatorKey: branchKeys[0],
            observers: [branchObservers[0]],
            routes: [
              GoRoute(
                path: '/',
                builder: (_, _) => const Center(
                  key: Key('stubProfileHome'),
                  child: Text('Profile Stub'),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: branchKeys[1],
            observers: [branchObservers[1]],
            routes: [
              GoRoute(
                path: SkillTreePage.path,
                name: SkillTreePage.name,
                builder: (_, state) {
                  final skillId =
                      state.uri.queryParameters[SkillTreePage.skillPathParam];
                  final levelName = state.uri.queryParameters['level'];
                  final level = levelName == null
                      ? null
                      : DifficultyState.values
                            .where((l) => l.name == levelName)
                            .firstOrNull;
                  return SkillTreePage(
                    initialSkillId: skillId,
                    initialLevel: level,
                  );
                },
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: branchKeys[2],
            observers: [branchObservers[2]],
            routes: [
              GoRoute(
                path: '/Resources',
                builder: (_, _) => const Center(
                  key: Key('stubResources'),
                  child: Text('Resources Stub'),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: branchKeys[3],
            observers: [branchObservers[3]],
            routes: [
              GoRoute(
                path: '/Dictionary',
                builder: (_, _) => const Center(
                  key: Key('stubDictionary'),
                  child: Text('Dictionary Stub'),
                ),
                routes: [
                  GoRoute(
                    path: ':slug',
                    builder: (_, state) => Text(
                      state.pathParameters['slug']!,
                      key: const Key('stubDictionaryTerm'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );

  Future<void> mount(
    Size size,
    WidgetTester tester, {
    ThemeData? themeOverride,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<ResourcesStore?>.value(
            value: _MockResourcesStore(),
          ),
          RepositoryProvider<SkillTreeV2Repository>.value(value: repository),
        ],
        child: SettingsControllerScope(
          controller: settings,
          child: BlocProvider<AppCubit>.value(
            value: appCubit,
            child: MaterialApp.router(
              theme: themeOverride ?? mainThemeDark,
              routerConfig: router,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
  }

  return (router: router, mount: mount);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<CurriculumSkill> skills;
  late List<SkillFamily> families;
  late SettingsController settings;

  setUpAll(() async {
    registerFallbackValue(Resource());
    final store = await const AssetCurriculumV2Loader().loadInMemoryStore();
    skills = await store.fetchSkills();
    families = await store.fetchFamilies();
    settings = SettingsController(SettingsService());
    await settings.loadSettings();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefs().init();
  });

  SkillTreeV2Repository buildRepo({
    Map<String, Map<String, SkillProgressRecord>>? progress,
  }) => SkillTreeV2Repository(
    store: InMemorySkillTreeV2Store(
      families: families,
      skills: skills,
      initialProgress: progress,
    ),
  );

  _MockAppCubit buildAppCubit(AppState state) {
    final cubit = _MockAppCubit();
    when(() => cubit.state).thenReturn(state);
    whenListen(cubit, const Stream<AppState>.empty(), initialState: state);
    when(() => cubit.isNewResource(any())).thenReturn(false);
    when(() => cubit.isRatingPositive(any())).thenReturn(false);
    when(() => cubit.isRatingNegative(any())).thenReturn(false);
    when(() => cubit.canEditResource(any())).thenReturn(false);
    return cubit;
  }

  Future<GoRouter> mountTree(
    WidgetTester tester,
    Size size, {
    bool learningTrot = false,
    String location = SkillTreePage.path,
  }) async {
    const progress = {
      'rider:$_riderEmail': {
        'rider.mounted.trot': SkillProgressRecord(
          skillId: 'rider.mounted.trot',
          subject: SkillSubject.rider,
          levels: {
            DifficultyState.Introductory: LevelProgress(
              state: LevelState.LEARNING,
            ),
          },
        ),
      },
    };
    final harness = _createShellHarness(
      appCubit: buildAppCubit(_riderAppState()),
      repository: buildRepo(progress: learningTrot ? progress : null),
      settings: settings,
      initialLocation: location,
    );
    addTearDown(harness.router.dispose);
    await harness.mount(size, tester);
    return harness.router;
  }

  Finder keyed(String name) => find.byKey(Key(name));

  Future<void> tapKey(WidgetTester tester, String name) async {
    final target = keyed(name);
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  ScrollController scrollFor(
    WidgetTester tester, [
    String key = 'skillTreeV2View',
  ]) => tester.widget<SingleChildScrollView>(keyed(key)).controller!;

  Future<void> openLeading(WidgetTester tester) async {
    await tapKey(tester, 'skillTreeV2Realm_In_Hand');
    await tapKey(tester, 'skillFamilyHeader_rider.in_hand.haltering_leading');
    await tapKey(tester, 'skillCard_rider.in_hand.leading');
  }

  testWidgets(
    'Landing uses 1-col < 700, 2-col centered odd banner >= 700, no dashboards, '
    'and omits Continue link until Learning progress exists',
    (tester) async {
      final repo = buildRepo();
      final appCubit = buildAppCubit(_riderAppState());
      final harness = _createShellHarness(
        appCubit: appCubit,
        repository: repo,
        settings: settings,
      );

      await harness.mount(const Size(390, 844), tester);
      expect(find.byType(IllustratedCategoryGallery), findsOneWidget);
      expect(
        find.byKey(const Key('skillTreeV2ContinuePracticing')),
        findsNothing,
      );
      expect(find.byKey(const Key('skillTreeV2LandingCard')), findsNothing);

      final husbandryPhone = tester.getRect(
        find.byKey(const Key('skillTreeV2Realm_Husbandry')),
      );
      final inHandPhone = tester.getRect(
        find.byKey(const Key('skillTreeV2Realm_In_Hand')),
      );
      expect(inHandPhone.top, greaterThan(husbandryPhone.bottom));

      tester.view.physicalSize = const Size(900, 900);
      await tester.pumpAndSettle();

      final r1 = tester.getRect(
        find.byKey(const Key('skillTreeV2Realm_Husbandry')),
      );
      final r2 = tester.getRect(
        find.byKey(const Key('skillTreeV2Realm_In_Hand')),
      );
      final r5 = tester.getRect(
        find.byKey(const Key('skillTreeV2Realm_Other')),
      );
      expect((r1.top - r2.top).abs(), lessThan(2));
      expect(r2.left, greaterThan(r1.right));
      expect((r5.width - r1.width).abs(), lessThan(2));
      expect(r5.center.dx, closeTo(450, 2));
    },
  );

  testWidgets(
    'Phone Back restores the focused family, the scrolled family list, '
    'the gallery and then Profile',
    (tester) async {
      await mountTree(tester, const Size(390, 844));

      await tester.tap(find.byKey(const Key('skillTreeV2Realm_Mounted')));
      await tester.pumpAndSettle();

      expect(find.byType(SkillFamilyListV2), findsOneWidget);
      expect(find.byType(SkillDetailV2Panel), findsNothing);
      expect(find.byKey(const Key('skillTreeV2AllCategories')), findsOneWidget);

      final mountedFamilies =
          families
              .where(
                (f) =>
                    f.subject == SkillSubject.rider &&
                    f.realm == SkillCategory.Mounted,
              )
              .toList()
            ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      expect(mountedFamilies.length, greaterThanOrEqualTo(2));
      final firstFamily = mountedFamilies.first;
      final lastFamily = mountedFamilies.last;

      final firstFamilySkills =
          skills.where((s) => s.familyId == firstFamily.id).toList()
            ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      final firstFamilySkill = firstFamilySkills.first;

      final firstHeader = 'skillFamilyHeader_${firstFamily.id}';
      final lastHeader = 'skillFamilyHeader_${lastFamily.id}';
      await tapKey(tester, firstHeader);
      expect(keyed('skillCard_${firstFamilySkill.id}'), findsOneWidget);
      expect(keyed(lastHeader), findsNothing);
      expect(find.byType(SkillDetailV2Panel), findsNothing);
      await tapKey(tester, 'skillTreeV2BackToCategory');
      expect(keyed(firstHeader), findsOneWidget);
      expect(keyed(lastHeader), findsOneWidget);
      expect(keyed('skillCard_${firstFamilySkill.id}'), findsNothing);

      await tester.ensureVisible(keyed(lastHeader));
      await tester.pumpAndSettle();
      final listOffset = scrollFor(tester).offset;
      expect(listOffset, greaterThan(0));
      await tester.tap(keyed(lastHeader));
      await tester.pumpAndSettle();
      expect(keyed(firstHeader), findsNothing);
      expect(keyed(lastHeader), findsOneWidget);
      expect(find.byType(SkillDetailV2Panel), findsNothing);

      final familySkills =
          skills.where((s) => s.familyId == lastFamily.id).toList()
            ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      final chosenSkill = familySkills.first;
      expect(find.byKey(Key('skillCard_${chosenSkill.id}')), findsOneWidget);
      await tapKey(tester, 'skillCard_${chosenSkill.id}');
      expect(
        find.byKey(Key('skillDetailV2_${chosenSkill.id}')),
        findsOneWidget,
      );

      const back = 'skillTreeV2AppBarBackButton';
      await tapKey(tester, back);
      expect(find.byType(SkillDetailV2Panel), findsNothing);
      expect(find.byKey(Key('skillCard_${chosenSkill.id}')), findsOneWidget);
      expect(keyed(firstHeader), findsNothing);
      expect(keyed('skillTreeV2BackToCategory'), findsOneWidget);

      await tapKey(tester, back);
      expect(keyed(firstHeader), findsOneWidget);
      expect(keyed(lastHeader), findsOneWidget);
      expect(keyed('skillCard_${chosenSkill.id}'), findsNothing);
      expect(scrollFor(tester).offset, closeTo(listOffset, 1));

      await tapKey(tester, back);
      expect(find.byType(IllustratedCategoryGallery), findsOneWidget);

      await tapKey(tester, back);
      expect(find.byKey(const Key('stubProfileHome')), findsOneWidget);
    },
  );

  testWidgets(
    'Phone search restores the query and scroll offset after a result',
    (tester) async {
      await mountTree(tester, const Size(390, 600));
      await tapKey(tester, 'skillTreeV2AppBarSearchButton');
      final field = keyed('skillTreeV2SearchField');
      await tester.enterText(field, 'a');
      await tester.pumpAndSettle();
      const skill = 'rider.theory.training_pyramid';
      final result = keyed('skillCard_$skill');
      await tester.ensureVisible(result);
      await tester.pumpAndSettle();
      final resultsOffset = scrollFor(tester).offset;
      expect(resultsOffset, greaterThan(100));
      await tester.tap(result);
      await tester.pumpAndSettle();
      expect(keyed('skillDetailV2_$skill'), findsOneWidget);
      expect(scrollFor(tester).offset, 0);
      await tapKey(tester, 'skillTreeV2AppBarBackButton');
      expect(tester.widget<TextField>(field).controller!.text, 'a');
      expect(scrollFor(tester).offset, closeTo(resultsOffset, 1));
      expect(result.hitTestable(), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(field, findsNothing);
      expect(find.byType(IllustratedCategoryGallery), findsOneWidget);
    },
  );

  for (final reading in [false, true]) {
    testWidgets(
      'The ${reading ? "lesson" : "family list"} retains its scroll position '
      'across 1180 → 1179 → 1180',
      (tester) async {
        const wide = Size(1180, 590);
        await mountTree(tester, wide);
        if (reading) {
          await openLeading(tester);
        } else {
          await tapKey(tester, 'skillTreeV2Realm_Mounted');
        }
        final splitKey = reading
            ? 'skillTreeV2DetailScroll'
            : 'skillTreeV2ListScroll';
        final offset = reading ? 225.0 : 160.0;
        scrollFor(tester, splitKey).jumpTo(offset);
        await tester.pumpAndSettle();
        expect(scrollFor(tester, splitKey).offset, closeTo(offset, 1));
        tester.view.physicalSize = const Size(1179, 590);
        await tester.pumpAndSettle();
        expect(keyed(splitKey), findsNothing);
        expect(scrollFor(tester).offset, closeTo(offset, 1));

        // Use a fresh offset to catch accidentally restoring the old desktop
        // controller's position instead of the current single-pane position.
        scrollFor(tester).jumpTo(offset / 2);
        await tester.pumpAndSettle();
        tester.view.physicalSize = wide;
        await tester.pumpAndSettle();
        expect(scrollFor(tester, splitKey).offset, closeTo(offset / 2, 1));
        expect(
          find.byType(SkillDetailV2Panel),
          reading ? findsOneWidget : findsNothing,
        );
        if (reading) {
          await tapKey(tester, 'desktopTopNavBackButton');
          expect(keyed('skillCard_rider.in_hand.leading'), findsOneWidget);
          expect(find.byType(SkillDetailV2Panel), findsNothing);
        }
      },
    );
  }

  testWidgets('Search Back restores a split lesson and its category', (
    tester,
  ) async {
    await mountTree(tester, const Size(1440, 900));
    await openLeading(tester);
    const search = 'skillTreeV2AppBarSearchButton';
    const back = 'desktopTopNavBackButton';
    final leading = keyed('skillDetailV2_rider.in_hand.leading');
    await tapKey(tester, search);
    await tapKey(tester, back);
    expect(leading, findsOneWidget);
    expect(keyed('skillTreeV2SearchField'), findsNothing);

    await tapKey(tester, 'skillTreeV2Realm_Mounted');
    await tapKey(tester, search);
    await tester.enterText(keyed('skillTreeV2SearchField'), 'Trot');
    await tester.pumpAndSettle();
    await tapKey(tester, 'skillCard_rider.mounted.trot');
    expect(keyed('skillDetailV2_rider.mounted.trot'), findsOneWidget);
    expect(find.byType(DesktopCategorySwitchStrip), findsNothing);
    await tapKey(tester, back);
    expect(keyed('skillCard_rider.mounted.trot'), findsOneWidget);
    await tapKey(tester, back);
    expect(leading, findsOneWidget);
    expect(keyed('skillTreeV2ReturnToSkillCategory'), findsOneWidget);
    await tapKey(tester, back);
    expect(keyed('skillCard_rider.in_hand.leading'), findsOneWidget);
    expect(find.byType(SkillDetailV2Panel), findsNothing);
  });

  testWidgets(
    'A stale activity selection cannot change a linked lesson or URL',
    (tester) async {
      const location =
          '/SkillTree?skillId=rider.mounted.travers&level=Advanced';
      final router = await mountTree(
        tester,
        const Size(390, 844),
        location: location,
      );
      final reader = find.byType(SkillDetailV2Panel);
      final cubit = tester.element(reader).read<SkillTreeV2Cubit>();
      final before = cubit.state;
      expect(before.selectedSkillId, 'rider.mounted.travers');
      expect(keyed('skillTreeV2AppBarOverflowMenu'), findsNothing);
      expect(keyed('skillTreeV2ShareSkill'), findsOneWidget);
      cubit.selectActivity('driving');
      await tester.pumpAndSettle();
      expect(cubit.state.selectedSkillId, before.selectedSkillId);
      expect(cubit.state.effectiveSelectedLevel, before.effectiveSelectedLevel);
      expect(cubit.state.subject, before.subject);
      expect(router.routeInformationProvider.value.uri, Uri.parse(location));
    },
  );

  testWidgets(
    'An immediate Back cancels the flight without an extra history step',
    (tester) async {
      await mountTree(tester, const Size(390, 844));
      await tester.tap(keyed('skillTreeV2Realm_Mounted'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(keyed('moving_category:Mounted'), findsOneWidget);
      await tester.tap(keyed('skillTreeV2AppBarBackButton'));
      await tester.pumpAndSettle();
      expect(keyed('moving_category:Mounted'), findsNothing);
      expect(find.byType(IllustratedCategoryGallery), findsOneWidget);
      await tapKey(tester, 'skillTreeV2AppBarBackButton');
      expect(keyed('stubProfileHome'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('A direct skill URL replaces an active local history entry', (
    tester,
  ) async {
    final router = await mountTree(tester, const Size(390, 844));
    await openLeading(tester);
    router.go('/SkillTree?skillId=rider.husbandry.grooming');
    await tester.pumpAndSettle();
    expect(keyed('skillDetailV2_rider.husbandry.grooming'), findsOneWidget);
    expect(keyed('skillDetailV2_rider.in_hand.leading'), findsNothing);
    await tapKey(tester, 'skillTreeV2AppBarBackButton');
    expect(keyed('stubProfileHome'), findsOneWidget);
  });

  testWidgets('Search from My Skills returns to the same profile list', (
    tester,
  ) async {
    await mountTree(tester, const Size(1440, 900), learningTrot: true);
    await tapKey(tester, 'skillTreeV2MySkillsButton');
    final myTrot = keyed('mySkillCard_rider.mounted.trot');
    expect(myTrot, findsOneWidget);
    await tapKey(tester, 'skillTreeV2AppBarSearchButton');
    await tester.enterText(keyed('skillTreeV2SearchField'), 'Leading');
    await tester.pumpAndSettle();
    await tapKey(tester, 'skillCard_rider.in_hand.leading');
    expect(keyed('skillDetailV2_rider.in_hand.leading'), findsOneWidget);
    await tapKey(tester, 'desktopTopNavBackButton');
    expect(keyed('skillCard_rider.in_hand.leading'), findsOneWidget);
    await tapKey(tester, 'desktopTopNavBackButton');
    expect(myTrot, findsOneWidget);
    expect(keyed('skillTreeV2SearchField'), findsNothing);
  });

  testWidgets(
    'Continue practicing returns to the gallery after switching tabs and resizing',
    (tester) async {
      await mountTree(tester, const Size(1440, 900), learningTrot: true);
      await tapKey(tester, 'skillTreeV2ContinuePracticing');
      await tester.tap(find.text('Resources'));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skill Tree'));
      await tester.pumpAndSettle();
      expect(keyed('skillDetailV2_rider.mounted.trot'), findsOneWidget);
      await tapKey(tester, 'skillTreeV2AppBarBackButton');
      expect(find.byType(IllustratedCategoryGallery), findsOneWidget);
      expect(find.byType(SkillFamilyListV2), findsNothing);
    },
  );

  testWidgets(
    'Desktop >= 1180 workspace split keeps open skill stable when browsing other categories '
    'while direct open uses centered 700px single column and resizes cleanly across breakpoints',
    (tester) async {
      await mountTree(tester, const Size(1440, 900), learningTrot: true);

      // Direct entry via Continue practicing opens single 700px reader without left rail.
      await tester.tap(find.byKey(const Key('skillTreeV2ContinuePracticing')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('skillDetailV2_rider.mounted.trot')),
        findsOneWidget,
      );
      expect(find.byType(DesktopCategorySwitchStrip), findsNothing);
      final directWidth = tester.getSize(find.byType(SkillDetailV2Panel)).width;
      expect(directWidth, lessThanOrEqualTo(700));

      // Back from Continue practicing returns to Landing.
      await tester.tap(find.byKey(const Key('desktopTopNavBackButton')));
      await tester.pumpAndSettle();
      expect(find.byType(IllustratedCategoryGallery), findsOneWidget);

      // Open category at desktop split width -> 2 columns without open skill.
      await tester.tap(find.byKey(const Key('skillTreeV2Realm_In_Hand')));
      await tester.pumpAndSettle();
      expect(find.byType(SkillFamilyListV2), findsOneWidget);
      expect(find.byType(SkillDetailV2Panel), findsNothing);

      // Resize across breakpoints (1180 -> 1179 -> 899 -> 699 -> 1440) preserving open category.
      for (final width in [1179.0, 899.0, 699.0, 1440.0]) {
        tester.view.physicalSize = Size(width, 900);
        await tester.pumpAndSettle();
        expect(find.byType(SkillFamilyListV2), findsOneWidget);
      }

      // Open Leading from category -> split view appears; clicking Mounted updates left pane only.
      await tester.tap(
        find.byKey(
          const Key('skillFamilyHeader_rider.in_hand.haltering_leading'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('skillCard_rider.in_hand.leading')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('skillDetailV2_rider.in_hand.leading')),
        findsOneWidget,
      );
      expect(find.byType(DesktopCategorySwitchStrip), findsOneWidget);

      await tester.tap(find.byKey(const Key('skillTreeV2Realm_Mounted')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('skillDetailV2_rider.in_hand.leading')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('skillTreeV2ReturnToSkillCategory')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const Key('skillTreeV2ReturnToSkillCategory')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('skillTreeV2ReturnToSkillCategory')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('skillDetailV2_rider.in_hand.leading')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'AppBar Search and Overflow Browse by activity preserve query/filter round-trip, '
    'and StatefulShellRoute preserves Skill Tree state across tab switches',
    (tester) async {
      final repo = buildRepo();
      final appCubit = buildAppCubit(_riderAppState());
      final harness = _createShellHarness(
        appCubit: appCubit,
        repository: repo,
        settings: settings,
      );
      await harness.mount(const Size(1280, 900), tester);

      // Search from Landing -> open Leading -> Escape/Back restores search or Landing cleanly.
      await tester.tap(find.byKey(const Key('skillTreeV2AppBarSearchButton')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('skillTreeV2SearchField')),
        'Leading',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('skillCard_rider.in_hand.leading')),
        findsOneWidget,
      );

      // Switch tab away to Resources and back to Skill Tree: search query & results stay intact.
      await tester.tap(find.text('Resources'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('stubResources')), findsOneWidget);

      await tester.tap(find.text('Skill Tree'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('skillCard_rider.in_hand.leading')),
        findsOneWidget,
      );

      // Close search -> back to clean Landing.
      await tester.tap(find.byKey(const Key('skillTreeV2ClearSearchButton')));
      await tester.pumpAndSettle();
      expect(find.byType(IllustratedCategoryGallery), findsOneWidget);

      // Open Overflow -> Browse by activity -> pick Trail Riding -> pill shows & dismisses cleanly.
      await tester.tap(find.byKey(const Key('skillTreeV2AppBarOverflowMenu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('skillTreeV2MenuActivityFilter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trail Riding').last);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('skillTreeV2ActiveActivityPill')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('skillTreeV2ClearActivityButton')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('skillTreeV2ActiveActivityPill')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'Rider/Horse stay strictly separated (3 Horse categories, same-subject RelatedSkills only, '
    'read-only Horse browse Back to Rider skills) and SkillTreePage.openSkill works from deep links',
    (tester) async {
      final repo = buildRepo();
      final horse = HorseProfile(
        id: _horseId,
        name: _horseName,
        currentOwnerId: _riderEmail,
      );
      final initialRider = _riderAppState(horseProfile: horse);
      final appCubit = _MockAppCubit();
      final controller = StreamController<AppState>.broadcast();
      addTearDown(controller.close);
      var currentState = initialRider;
      when(() => appCubit.state).thenAnswer((_) => currentState);
      whenListen(appCubit, controller.stream, initialState: currentState);
      when(() => appCubit.isNewResource(any())).thenReturn(false);
      when(() => appCubit.isRatingPositive(any())).thenReturn(false);
      when(() => appCubit.isRatingNegative(any())).thenReturn(false);
      when(() => appCubit.canEditResource(any())).thenReturn(false);

      final harness = _createShellHarness(
        appCubit: appCubit,
        repository: repo,
        settings: settings,
      );
      await harness.mount(const Size(1100, 900), tester);

      // Open Horse link while in Rider profile -> read-only Horse browse notice & Back to Rider skills.
      SkillTreePage.openSkill(harness.router, 'horse.mounted.sidepass');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('skillTreeV2HorseBrowseNotice')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('skillDetailV2_horse.mounted.sidepass')),
        findsOneWidget,
      );

      await tester.tap(find.text('Back to Rider skills'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('skillTreeV2HorseBrowseNotice')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('skillTreeV2Realm_Husbandry')),
        findsOneWidget,
      );

      // Verify same-subject RelatedSkills only on Rider Grooming & open via deep link.
      SkillTreePage.openSkill(harness.router, 'rider.husbandry.grooming');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('skillDetailV2_rider.husbandry.grooming')),
        findsOneWidget,
      );
      final relatedTab = find.byKey(const Key('skillDetailTabRelated'));
      if (relatedTab.evaluate().isNotEmpty) {
        await tester.tap(relatedTab);
        await tester.pumpAndSettle();
        final chips = tester
            .widgetList<ActionChip>(find.byType(ActionChip))
            .where((chip) => chip.key.toString().contains('relatedSkillChip_'));
        for (final chip in chips) {
          expect(chip.key.toString(), isNot(contains('_horse.')));
        }
      }

      // Switch Subject context to Horse mode -> 3 Horse categories only.
      currentState = _riderAppState(isForRider: false, horseProfile: horse);
      controller.add(currentState);
      harness.router.go(SkillTreePage.path);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('skillTreeV2Realm_In_Hand')), findsOneWidget);
      expect(find.byKey(const Key('skillTreeV2Realm_Mounted')), findsOneWidget);
      expect(find.byKey(const Key('skillTreeV2Realm_Driving')), findsOneWidget);
      expect(find.byKey(const Key('skillTreeV2Realm_Husbandry')), findsNothing);
    },
  );

  testWidgets(
    'In-app skill links restore each actual caller on phone and system Back',
    (tester) async {
      const firstCaller = '/Resources?sort=recent';
      const secondCaller = '/Dictionary/grooming?topic=care';
      const id = 'rider.husbandry.grooming';
      final router = await mountTree(
        tester,
        const Size(390, 844),
        location: firstCaller,
      );

      SkillTreePage.openSkill(router, id);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('skillDetailV2_$id')), findsOneWidget);
      expect(router.state.uri.toString(), '/SkillTree?skillId=$id');
      await tester.tap(find.byKey(const Key('skillTreeV2AppBarBackButton')));
      await tester.pumpAndSettle();
      expect(router.state.uri.toString(), firstCaller);
      expect(find.byKey(const Key('stubResources')), findsOneWidget);

      // A fresh call for the same skill must replace the old return target.
      router.go('/Dictionary');
      await tester.pumpAndSettle();
      unawaited(router.push<void>(secondCaller));
      await tester.pumpAndSettle();
      SkillTreePage.openSkill(router, id);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('skillDetailV2_$id')), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(router.state.uri.toString(), secondCaller);
      expect(find.byKey(const Key('stubDictionaryTerm')), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('stubDictionary')), findsOneWidget);
    },
  );

  testWidgets('A Dictionary term pushed above Skill Tree is still the caller', (
    tester,
  ) async {
    final router = await mountTree(tester, const Size(390, 844));
    unawaited(router.push<void>('/Dictionary/grooming'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('stubDictionaryTerm')), findsOneWidget);
    SkillTreePage.openSkill(router, 'rider.husbandry.grooming');
    await tester.pumpAndSettle();
    expect(find.byType(SkillDetailV2Panel), findsOneWidget);
    await tester.tap(find.byKey(const Key('skillTreeV2AppBarBackButton')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('stubDictionaryTerm')), findsOneWidget);
  });

  testWidgets('A read-only Horse link from Resources keeps the real caller', (
    tester,
  ) async {
    final router = await mountTree(
      tester,
      const Size(1440, 900),
      location: '/Resources',
    );
    SkillTreePage.openSkill(router, 'horse.mounted.sidepass');
    await tester.pumpAndSettle();
    final reader = tester.widget<SkillDetailV2Panel>(
      find.byType(SkillDetailV2Panel),
    );
    expect(reader.state.loadedProfileKey, 'horse:none');
    expect(reader.canSelfAssess, isFalse);
    expect(reader.canVerify, isFalse);
    expect(find.text('Browsing Horse Skills'), findsOneWidget);
    await tester.tap(find.byKey(const Key('desktopTopNavBackButton')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('stubResources')), findsOneWidget);
  });

  testWidgets('A cold skill URL has no in-app return target', (tester) async {
    await mountTree(
      tester,
      const Size(390, 844),
      location: '/SkillTree?skillId=rider.husbandry.grooming',
    );
    expect(find.byType(SkillDetailV2Panel), findsOneWidget);
    await tester.tap(find.byKey(const Key('skillTreeV2AppBarBackButton')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('stubProfileHome')), findsOneWidget);
  });

  for (final fromSearch in [true, false]) {
    testWidgets(
      'Desktop skill link discards stale ${fromSearch ? "Search" : "My Skills"} history',
      (tester) async {
        final router = await mountTree(
          tester,
          const Size(1440, 900),
          learningTrot: true,
        );
        final search = find.byKey(const Key('skillTreeV2SearchField'));
        if (fromSearch) {
          await tester.tap(
            find.byKey(const Key('skillTreeV2AppBarSearchButton')),
          );
          await tester.pumpAndSettle();
          await tester.enterText(search, 'Leading');
        } else {
          await tester.tap(find.byKey(const Key('skillTreeV2MySkillsButton')));
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(const Key('mySkillCard_rider.mounted.trot')),
          );
        }
        await tester.pumpAndSettle();
        await tester.tap(find.text('Resources'));
        await tester.pumpAndSettle();
        SkillTreePage.openSkill(router, 'rider.husbandry.grooming');
        await tester.pumpAndSettle();
        expect(search, findsNothing);
        expect(
          find.byKey(const Key('skillDetailV2_rider.husbandry.grooming')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('desktopTopNavBackButton')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('stubResources')), findsOneWidget);
      },
    );
  }

  testWidgets(
    'Phase 1.5 motion overlaps outgoing snapshot, morphs containers, preserves '
    'category silhouette in L3/L4 links, avoids tour key collisions, and restores '
    'keyboard focus on two-step < Category return',
    (tester) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(
        () => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic,
      );
      SkillTreeSpotlightTour.isTourActive.value = true;
      addTearDown(() => SkillTreeSpotlightTour.isTourActive.value = false);

      await mountTree(tester, const Size(390, 844));
      final mountedFamilies =
          families
              .where(
                (f) =>
                    f.subject == SkillSubject.rider &&
                    f.realm == SkillCategory.Mounted,
              )
              .toList()
            ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      final firstFamily = mountedFamilies.first;
      final firstFamilySkills =
          skills.where((s) => s.familyId == firstFamily.id).toList()
            ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      final firstSkill = firstFamilySkills.first;

      // L1 -> L2: Outgoing snapshot and morphing category container overlap around 50ms.
      await tester.tap(find.byKey(const Key('skillTreeV2Realm_Mounted')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        find.byKey(const ValueKey('moving_category:Mounted')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('moving_category:Mounted')),
          matching: find.byType(DecoratedBox),
        ),
        findsWidgets,
      );
      expect(find.byType(SkillTreeMotionScope), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();

      // L2 -> L3: Container surface (familyCard:) and header (family:) morph together cleanly.
      await tester.tap(find.byKey(Key('skillFamilyHeader_${firstFamily.id}')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        find.byKey(ValueKey('moving_familyCard:${firstFamily.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey('moving_family:${firstFamily.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('moving_category:Mounted')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();

      // L3 preserves monochrome category silhouette in < [sil] Category link.
      final l3BackToCategory = find.byKey(
        const Key('skillTreeV2BackToCategory'),
      );
      expect(
        find.descendant(
          of: l3BackToCategory,
          matching: find.byType(SkillCategoryIllustration),
        ),
        findsOneWidget,
      );

      // L3 -> L4: skillCard: surface and skill:/family:/category: fly with unique tour & toggle keys.
      await tester.tap(find.byKey(Key('skillCard_${firstSkill.id}')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        find.byKey(ValueKey('moving_skillCard:${firstSkill.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey('moving_skill:${firstSkill.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey('moving_family:${firstFamily.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('moving_category:Mounted')),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const Key('educationalComponentsToggle'),
          skipOffstage: false,
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();

      // L4 breadcrumb keeps monochrome category silhouette.
      final l4BackToCategory = find.byKey(
        const Key('skillTreeV2BackToCategory'),
      );
      expect(
        find.descendant(
          of: l4BackToCategory,
          matching: find.byType(SkillCategoryIllustration),
        ),
        findsOneWidget,
      );

      // Two-step ancestor return (L4 -> L2 via < Category) restores focus onto firstFamily card.
      await tester.tap(l4BackToCategory);
      await tester.pumpAndSettle();
      final familyCardFinder = find.byKey(Key('skillFamily_${firstFamily.id}'));
      expect(familyCardFinder, findsOneWidget);
      final primaryFocus = FocusManager.instance.primaryFocus;
      expect(primaryFocus, isNotNull);
      expect(
        primaryFocus!.context
            ?.findAncestorWidgetOfExactType<AppSurfaceCard>()
            ?.key,
        Key('skillFamily_${firstFamily.id}'),
        reason:
            'primaryFocus=${primaryFocus.debugLabel} widget=${primaryFocus.context?.widget}',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Phase 3 mobile reader uses visual icons, compact subject strip, +2pt mobile typography, 1-row Practice tabs expanding immediately, and stays overflow-free at 1.5x text scale in Dark and Light',
    (tester) async {
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      for (final (theme, scale) in [
        (mainThemeDark, 1.0),
        (mainThemeLight, 1.5),
      ]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        final harness = _createShellHarness(
          appCubit: buildAppCubit(_riderAppState()),
          repository: buildRepo(),
          settings: settings,
        );
        await harness.mount(const Size(390, 844), tester, themeOverride: theme);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();

        // Compact subject strip & slim My Skills pill.
        final contextTitle = tester.widget<Text>(
          find.byKey(const Key('skillTreeV2ContextTitle')),
        );
        expect(contextTitle.style?.fontSize, lessThanOrEqualTo(14.0));
        final mySkillsRect = tester.getRect(
          find.byKey(const Key('skillTreeV2MySkillsButton')),
        );
        if (scale == 1.0) {
          expect(mySkillsRect.height, lessThanOrEqualTo(48.0));
          // +2pt category card readability.
          final mountedLabel = tester.widget<Text>(find.text('Mounted'));
          expect(mountedLabel.style?.fontSize, greaterThanOrEqualTo(18.0));
        }

        // Open Mounted -> Gaits & Transitions -> Trot.
        await tester.tap(find.byKey(const Key('skillTreeV2Realm_Mounted')));
        await tester.pumpAndSettle();
        final mountedFamilies =
            families
                .where(
                  (f) =>
                      f.subject == SkillSubject.rider &&
                      f.realm == SkillCategory.Mounted,
                )
                .toList()
              ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
        await tester.tap(
          find.byKey(Key('skillFamilyHeader_${mountedFamilies.first.id}')),
        );
        await tester.pumpAndSettle();

        const targetSkillId = 'rider.mounted.rein_back';
        final skillWithGuide = skills.firstWhere((s) => s.id == targetSkillId);
        final guideFamily = families.firstWhere(
          (f) => f.id == skillWithGuide.familyId,
        );
        if (guideFamily.id != mountedFamilies.first.id) {
          await tester.tap(find.byKey(const Key('skillTreeV2BackToCategory')));
          await tester.pumpAndSettle();
          final familyTile = find.byKey(
            Key('skillFamilyHeader_${guideFamily.id}'),
          );
          await tester.ensureVisible(familyTile);
          await tester.pumpAndSettle();
          await tester.tap(familyTile);
          await tester.pumpAndSettle();
        }
        final skillCard = find.byKey(const Key('skillCard_$targetSkillId'));
        await tester.ensureVisible(skillCard);
        await tester.pumpAndSettle();
        await tester.tap(skillCard);
        await tester.pumpAndSettle();

        // Phase 3 reader: family SVG badge alongside 24px title + Subject emblem pill.
        final reader = find.byType(SkillDetailV2Panel);
        expect(
          find.descendant(
            of: reader,
            matching: find.byType(SkillFamilyIconBadge),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: reader,
            matching: find.byKey(const Key('skillDetailV2SubjectBadge_rider')),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: reader, matching: find.text('Rider')),
          findsNothing,
        );

        final detailTitle = tester.widget<Text>(
          find.descendant(of: reader, matching: find.text(skillWithGuide.name)),
        );
        expect(detailTitle.style?.fontSize, greaterThanOrEqualTo(24.0));

        // Visual section tabs never ellipsize or overflow at 1.0x or 1.5x.
        final standardsTab = find.byKey(const Key('skillDetailTabStandards'));
        final guideTab = find.byKey(const Key('skillDetailTabGuide'));
        final relatedTab = find.byKey(const Key('skillDetailTabRelated'));
        expect(
          find.descendant(of: standardsTab, matching: find.text('Standards')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: guideTab, matching: find.text('Practice')),
          findsOneWidget,
        );
        expect(relatedTab, findsOneWidget);
        for (final tab in [standardsTab, guideTab, relatedTab]) {
          final rich = find.descendant(of: tab, matching: find.byType(RichText));
          final paragraph = tester.renderObject<RenderParagraph>(rich.last);
          expect(paragraph.didExceedMaxLines, isFalse);
        }

        // Practice opens exercises directly without collapsing on mobile.
        await tester.ensureVisible(guideTab);
        await tester.pumpAndSettle();
        await tester.tap(guideTab);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('developSkillFeaturedExerciseCard')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      }
    },
  );

  group('Reader probe', () {
    const phone = Size(390, 844);
    const walk = '/SkillTree?skillId=rider.mounted.walk';
    const rowKey = 'skillCard_rider.mounted.mounting';
    const backKey = 'skillTreeV2AppBarBackButton';

    Future<void> openMounting(WidgetTester tester) async {
      await mountTree(tester, phone);
      await tapKey(tester, 'skillTreeV2Realm_Mounted');
      await tapKey(tester, 'skillFamilyHeader_rider.mounted.position_balance_safety');
      await tapKey(tester, rowKey);
    }

    for (final origin in ['card', 'link', 'Resources', 'Dictionary', 'other']) {
      testWidgets('Reopen after Practice via $origin', (tester) async {
        const id = 'rider.mounted.mounting';
        final router = await mountTree(tester, phone);
        await tapKey(tester, 'skillTreeV2Realm_Mounted');
        await tapKey(
          tester,
          'skillFamilyHeader_rider.mounted.position_balance_safety',
        );
        await tapKey(tester, rowKey);
        await tapKey(tester, 'skillDetailTabGuide');
        final exercise = keyed('developSkillFeaturedExerciseCard');
        expect(exercise, findsOneWidget);
        await tapKey(tester, backKey);
        expect(keyed(rowKey), findsOneWidget);

        final target = origin == 'other' ? 'rider.mounted.walk' : id;
        if (origin == 'card') {
          await tapKey(tester, rowKey);
        } else {
          if (origin == 'Resources' || origin == 'Dictionary') {
            router.go('/$origin');
            await tester.pumpAndSettle();
            expect(keyed('stub$origin'), findsOneWidget);
          }
          SkillTreePage.openSkill(router, target);
          await tester.pumpAndSettle();
        }
        expect(keyed('skillDetailV2_$target'), findsOneWidget);
        expect(exercise, findsNothing, reason: 'Fresh open via $origin');
        expect(find.text('Introductory Level'), findsOneWidget);
      });
    }

    testWidgets(
      'Switching away and returning to an open reader preserves Practice',
      (tester) async {
        await openMounting(tester);
        await tapKey(tester, 'skillDetailTabGuide');
        expect(keyed('developSkillFeaturedExerciseCard'), findsOneWidget);
        await tester.tap(find.text('Resources'));
        await tester.pumpAndSettle();
        expect(keyed('stubResources'), findsOneWidget);
        await tester.tap(find.text('Skill Tree'));
        await tester.pumpAndSettle();
        expect(keyed('skillDetailV2_rider.mounted.mounting'), findsOneWidget);
        expect(keyed('developSkillFeaturedExerciseCard'), findsOneWidget);
      },
    );

    testWidgets('sections activate through semantics', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await mountTree(tester, phone, location: walk);
        await tester.ensureVisible(keyed('skillDetailTabGuide'));
        await tester.pumpAndSettle();
        for (final (label, content) in [
          ('Practice', keyed('developSkillFeaturedExerciseCard')),
          ('Related (5)', find.text('Related skills')),
          ('Standards', find.text('Introductory Level')),
        ]) {
          final sem = find.semantics.byLabel(label);
          expect(sem, findsOneWidget, reason: 'single semantic node for $label');
          tester.semantics.tap(sem);
          await tester.pumpAndSettle();
          expect(content, findsOneWidget, reason: label);
        }

        // Neutral selected difficulty chip must not stack checkmark + empty circle.
        expect(
          find.descendant(
            of: keyed('levelTab_rider.mounted.walk_Introductory'),
            matching: find.byIcon(Icons.radio_button_unchecked_rounded),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: keyed('levelTab_rider.mounted.walk_Intermediate'),
            matching: find.byIcon(Icons.radio_button_unchecked_rounded),
          ),
          findsOneWidget,
        );

        // Also cover the "Resources" label when a skill has no related skills.
        final walkSkill = skills.firstWhere((s) => s.id == 'rider.mounted.walk');
        final zeroRelatedStore = InMemorySkillTreeV2Store(
          families: families,
          skills: [
            CurriculumSkill(
              id: walkSkill.id,
              name: walkSkill.name,
              subject: walkSkill.subject,
              realm: walkSkill.realm,
              familyId: walkSkill.familyId,
              summary: walkSkill.summary,
              purpose: walkSkill.purpose,
              availableLevels: walkSkill.availableLevels,
              levels: walkSkill.levels,
              sortOrder: walkSkill.sortOrder,
              safety: walkSkill.safety,
              learningGuide: walkSkill.learningGuide,
            ),
          ],
        );
        final zeroRelatedHarness = _createShellHarness(
          appCubit: buildAppCubit(_riderAppState()),
          repository: SkillTreeV2Repository(store: zeroRelatedStore),
          settings: settings,
          initialLocation: walk,
        );
        await zeroRelatedHarness.mount(phone, tester);
        await tester.ensureVisible(keyed('skillDetailTabRelated'));
        await tester.pumpAndSettle();
        final resourcesTab = find.semantics.byLabel('Resources');
        expect(resourcesTab, findsOneWidget);
        tester.semantics.tap(resourcesTab);
        await tester.pumpAndSettle();
        expect(find.text('No resources linked to this skill yet.'), findsOneWidget);
      } finally {
        handle.dispose();
      }
    });

    testWidgets('Back focuses the skill that opened the reader', (tester) async {
      final original = FocusManager.instance.highlightStrategy;
      addTearDown(() => FocusManager.instance.highlightStrategy = original);
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
      await openMounting(tester);
      await tapKey(tester, backKey);
      final row = tester.element(keyed(rowKey));
      final focus = FocusManager.instance.primaryFocus?.context;
      var inRow = focus == row;
      focus?.visitAncestorElements((element) {
        if (element == row) inRow = true;
        return !inRow;
      });
      expect(inRow, isTrue, reason: 'Focus landed on $focus');

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(keyed('skillDetailV2_rider.mounted.mounting'), findsOneWidget);
    });

    testWidgets('Back keeps Practice visible during the fade', (tester) async {
      await openMounting(tester);
      await tapKey(tester, 'skillDetailTabGuide');
      final exercise = keyed('developSkillFeaturedExerciseCard');
      expect(exercise, findsOneWidget);
      await tester.tap(keyed(backKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 35));
      // For a future image-based transition, check the rendered frame instead.
      expect(exercise, findsOneWidget);
      await tester.pumpAndSettle();
      expect(keyed(rowKey), findsOneWidget);
    });

    group('with SDK Roboto', () {
      setUpAll(() async {
        final sdk =
            Platform.environment['FLUTTER_ROOT'] ??
            Directory(
              Platform.resolvedExecutable,
            ).parent.parent.parent.parent.parent.path;
        final fonts = '$sdk/bin/cache/artifacts/material_fonts';
        final loader = FontLoader('Roboto');
        for (final weight in ['Regular', 'Medium', 'Bold']) {
          final file = File('$fonts/Roboto-$weight.ttf');
          loader.addFont(file.readAsBytes().then(ByteData.sublistView));
        }
        await loader.load();
      });

      testWidgets('full labels at 125 percent', (tester) async {
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        for (final scale in [1.0, 1.25]) {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          await mountTree(tester, phone, location: walk);
          await tester.ensureVisible(keyed('skillDetailTabGuide'));
          await tester.pumpAndSettle();
          final clipped = <String>[];
          for (final section in ['Standards', 'Guide', 'Related']) {
            final tab = keyed('skillDetailTab$section');
            final text = find.descendant(
              of: tab,
              matching: find.byType(RichText),
            );
            final paragraph = tester.renderObject<RenderParagraph>(text.last);
            if (paragraph.didExceedMaxLines) {
              clipped.add(paragraph.text.toPlainText());
            }
          }
          expect(clipped, isEmpty, reason: 'clipped at scale $scale');
          expect(
            (tester.getTopLeft(keyed('skillDetailTabStandards')).dy -
                    tester.getTopLeft(keyed('skillDetailTabGuide')).dy)
                .abs(),
            lessThanOrEqualTo(2.0),
          );
          expect(
            (tester.getTopLeft(keyed('skillDetailTabGuide')).dy -
                    tester.getTopLeft(keyed('skillDetailTabRelated')).dy)
                .abs(),
            lessThanOrEqualTo(2.0),
          );
        }
      });

      testWidgets(
        'safety preview omits mid-word stub at 125 and 150 percent',
        (tester) async {
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          for (final scale in [1.25, 1.5]) {
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            await mountTree(tester, phone, location: walk);
            await tester.pumpAndSettle();
            final safety = keyed('skillDetailSafetyToggle');
            final rich = find.descendant(
              of: safety,
              matching: find.textContaining('Safety notes'),
            );
            final text = tester
                .renderObject<RenderParagraph>(rich)
                .text
                .toPlainText();
            expect(text, 'Safety notes (2)', reason: 'scale $scale');
          }
        },
      );
    });
  });
}
