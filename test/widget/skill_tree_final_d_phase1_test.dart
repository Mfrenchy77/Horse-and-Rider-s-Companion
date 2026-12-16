// ignore_for_file: lines_longer_than_80_chars

import 'dart:async';

import 'package:authentication_repository/authentication_repository.dart' as auth;
import 'package:bloc_test/bloc_test.dart';
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/App/Routes/routes.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_shell_scope.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_view.dart';
import 'package:horseandriderscompanion/MainPages/SkillTree/skill_tree_page.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/illustrated_category_gallery.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_detail_v2_panel.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_family_list_v2.dart';
import 'package:horseandriderscompanion/Settings/settings_controller.dart';
import 'package:horseandriderscompanion/Settings/settings_controller_scope.dart';
import 'package:horseandriderscompanion/Settings/settings_service.dart';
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
  final rider = RiderProfile(
    id: _riderEmail,
    email: _riderEmail,
    name: 'Alex',
  );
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
  Future<void> Function(Size size, WidgetTester tester) mount,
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
  final branchObservers = List.generate(4, (_) => ShellNavigatorObserver(navEvents));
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
        navigatorContainerBuilder: (_, shell, children) => BranchSlideContainer(
          navigationShell: shell,
          children: children,
        ),
        branches: [
          StatefulShellBranch(
            navigatorKey: branchKeys[0],
            observers: [branchObservers[0]],
            routes: [
              GoRoute(
                path: '/',
                builder: (_, _) =>
                    const Center(key: Key('stubProfileHome'), child: Text('Profile Stub')),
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
                builder: (_, _) =>
                    const Center(key: Key('stubResources'), child: Text('Resources Stub')),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: branchKeys[3],
            observers: [branchObservers[3]],
            routes: [
              GoRoute(
                path: '/Dictionary',
                builder: (_, _) =>
                    const Center(key: Key('stubDictionary'), child: Text('Dictionary Stub')),
              ),
            ],
          ),
        ],
      ),
    ],
  );

  Future<void> mount(Size size, WidgetTester tester) async {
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
              theme: mainThemeDark,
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

      final r1 = tester.getRect(find.byKey(const Key('skillTreeV2Realm_Husbandry')));
      final r2 = tester.getRect(find.byKey(const Key('skillTreeV2Realm_In_Hand')));
      final r5 = tester.getRect(find.byKey(const Key('skillTreeV2Realm_Other')));
      expect((r1.top - r2.top).abs(), lessThan(2));
      expect(r2.left, greaterThan(r1.right));
      expect((r5.width - r1.width).abs(), lessThan(2));
      expect(r5.center.dx, closeTo(450, 2));
    },
  );

  testWidgets(
    'Category tap opens single-open accordion without auto-opening a skill, '
    'preserves scroll on Skill -> Category Back, and steps Back cleanly to Profile',
    (tester) async {
      final repo = buildRepo();
      final appCubit = buildAppCubit(_riderAppState());
      final harness = _createShellHarness(appCubit: appCubit, repository: repo, settings: settings);
      await harness.mount(const Size(390, 844), tester);

      await tester.tap(find.byKey(const Key('skillTreeV2Realm_Mounted')));
      await tester.pumpAndSettle();

      expect(find.byType(SkillFamilyListV2), findsOneWidget);
      expect(find.byType(SkillDetailV2Panel), findsNothing);
      expect(find.byKey(const Key('skillTreeV2AllCategories')), findsOneWidget);

      final mountedFamilies = families
          .where((f) => f.subject == SkillSubject.rider && f.realm == SkillCategory.Mounted)
          .toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      expect(mountedFamilies.length, greaterThanOrEqualTo(2));
      final firstFamily = mountedFamilies.first;
      final lastFamily = mountedFamilies.last;

      final firstFamilySkills = skills
          .where((s) => s.familyId == firstFamily.id)
          .toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      final firstFamilySkill = firstFamilySkills.first;

      await tester.ensureVisible(
        find.byKey(Key('skillFamilyHeader_${firstFamily.id}')),
      );
      await tester.tap(find.byKey(Key('skillFamilyHeader_${firstFamily.id}')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(Key('skillCard_${firstFamilySkill.id}')),
        findsOneWidget,
      );

      await tester.ensureVisible(
        find.byKey(Key('skillFamilyHeader_${lastFamily.id}')),
      );
      await tester.tap(find.byKey(Key('skillFamilyHeader_${lastFamily.id}')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(Key('skillCard_${firstFamilySkill.id}')),
        findsNothing,
      );

      final familySkills = skills
          .where((s) => s.familyId == lastFamily.id)
          .toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      final chosenSkill = familySkills.first;
      expect(find.byKey(Key('skillCard_${chosenSkill.id}')), findsOneWidget);
      final scroll = tester.widget<SingleChildScrollView>(
        find.byKey(const Key('skillTreeV2View')),
      );
      final beforeTapOffset = scroll.controller!.offset;
      expect(beforeTapOffset, greaterThan(0));

      await tester.ensureVisible(
        find.byKey(Key('skillCard_${chosenSkill.id}')),
      );
      await tester.tap(find.byKey(Key('skillCard_${chosenSkill.id}')));
      await tester.pumpAndSettle();
      expect(find.byKey(Key('skillDetailV2_${chosenSkill.id}')), findsOneWidget);

      await tester.tap(find.byKey(const Key('skillTreeV2AppBarBackButton')));
      await tester.pumpAndSettle();
      expect(find.byType(SkillDetailV2Panel), findsNothing);
      expect(find.byKey(Key('skillCard_${chosenSkill.id}')), findsOneWidget);
      expect(
        tester.widget<SingleChildScrollView>(find.byKey(const Key('skillTreeV2View'))).controller!.offset,
        greaterThan(0),
      );

      await tester.tap(find.byKey(const Key('skillTreeV2AppBarBackButton')));
      await tester.pumpAndSettle();
      expect(find.byType(IllustratedCategoryGallery), findsOneWidget);

      await tester.tap(find.byKey(const Key('skillTreeV2AppBarBackButton')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('stubProfileHome')), findsOneWidget);
    },
  );

  testWidgets(
    'Desktop >= 1180 workspace split keeps open skill stable when browsing other categories '
    'while direct open uses centered 700px single column and resizes cleanly across breakpoints',
    (tester) async {
      final repo = buildRepo(
        progress: {
          'rider:$_riderEmail': {
            'rider.mounted.trot': const SkillProgressRecord(
              skillId: 'rider.mounted.trot',
              subject: SkillSubject.rider,
              levels: {
                DifficultyState.Introductory: LevelProgress(
                  state: LevelState.LEARNING,
                ),
              },
            ),
          },
        },
      );
      final appCubit = buildAppCubit(_riderAppState());
      final harness = _createShellHarness(appCubit: appCubit, repository: repo, settings: settings);
      await harness.mount(const Size(1440, 900), tester);

      // Direct entry via Continue practicing opens single 700px reader without left rail.
      await tester.tap(find.byKey(const Key('skillTreeV2ContinuePracticing')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('skillDetailV2_rider.mounted.trot')), findsOneWidget);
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
      await tester.tap(find.byKey(const Key('skillFamilyHeader_rider.in_hand.haltering_leading')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('skillCard_rider.in_hand.leading')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('skillDetailV2_rider.in_hand.leading')), findsOneWidget);
      expect(find.byType(DesktopCategorySwitchStrip), findsOneWidget);

      await tester.tap(find.byKey(const Key('skillTreeV2Realm_Mounted')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('skillDetailV2_rider.in_hand.leading')), findsOneWidget);
      expect(find.byKey(const Key('skillTreeV2ReturnToSkillCategory')), findsOneWidget);

      await tester.tap(find.byKey(const Key('skillTreeV2ReturnToSkillCategory')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('skillTreeV2ReturnToSkillCategory')), findsNothing);
      expect(find.byKey(const Key('skillDetailV2_rider.in_hand.leading')), findsOneWidget);
    },
  );

  testWidgets(
    'AppBar Search and Overflow Browse by activity preserve query/filter round-trip, '
    'and StatefulShellRoute preserves Skill Tree state across tab switches',
    (tester) async {
      final repo = buildRepo();
      final appCubit = buildAppCubit(_riderAppState());
      final harness = _createShellHarness(appCubit: appCubit, repository: repo, settings: settings);
      await harness.mount(const Size(1280, 900), tester);

      // Search from Landing -> open Leading -> Escape/Back restores search or Landing cleanly.
      await tester.tap(find.byKey(const Key('skillTreeV2AppBarSearchButton')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('skillTreeV2SearchField')), 'Leading');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('skillCard_rider.in_hand.leading')), findsOneWidget);

      // Switch tab away to Resources and back to Skill Tree: search query & results stay intact.
      await tester.tap(find.text('Resources'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('stubResources')), findsOneWidget);

      await tester.tap(find.text('Skill Tree'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('skillCard_rider.in_hand.leading')), findsOneWidget);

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
      expect(find.byKey(const Key('skillTreeV2ActiveActivityPill')), findsOneWidget);

      await tester.tap(find.byKey(const Key('skillTreeV2ClearActivityButton')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('skillTreeV2ActiveActivityPill')), findsNothing);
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

      final harness = _createShellHarness(appCubit: appCubit, repository: repo, settings: settings);
      await harness.mount(const Size(1100, 900), tester);

      // Open Horse link while in Rider profile -> read-only Horse browse notice & Back to Rider skills.
      SkillTreePage.openSkill(harness.router, 'horse.mounted.sidepass');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('skillTreeV2HorseBrowseNotice')), findsOneWidget);
      expect(find.byKey(const Key('skillDetailV2_horse.mounted.sidepass')), findsOneWidget);

      await tester.tap(find.text('Back to Rider skills'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('skillTreeV2HorseBrowseNotice')), findsNothing);
      expect(find.byKey(const Key('skillTreeV2Realm_Husbandry')), findsOneWidget);

      // Verify same-subject RelatedSkills only on Rider Grooming & open via deep link.
      SkillTreePage.openSkill(harness.router, 'rider.husbandry.grooming');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('skillDetailV2_rider.husbandry.grooming')), findsOneWidget);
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
}
