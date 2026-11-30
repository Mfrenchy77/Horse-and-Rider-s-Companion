import 'dart:async';

import 'package:authentication_repository/authentication_repository.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/SkillTree/skill_tree_page.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/cubit/skill_tree_v2_cubit.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_view.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/featured_category_navigation.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_detail_v2_panel.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_family_list_v2.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_tree_v2_header.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';
import 'package:horseandriderscompanion/Utilities/SharedPreferences/shared_prefs.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockAppCubit extends MockCubit<AppState> implements AppCubit {}

class _MockResourcesStore extends Mock implements ResourcesStore {}

const _riderId = 'alex@example.com';
const _horseId = 'horse-comet';
const _starter = 'rider.husbandry.health_monitoring';
const _horseStarter = 'horse.in_hand.standing_quietly';
const _leading = 'rider.in_hand.leading';
const _trot = 'rider.mounted.trot';
const _card = Key('skillTreeV2LandingCard');
const _open = Key('skillTreeV2LandingOpen');
const _search = Key('skillTreeV2SearchField');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<CurriculumSkill> skills;
  late List<SkillFamily> families;

  setUpAll(() async {
    registerFallbackValue(Resource());
    final store = await const AssetCurriculumV2Loader().loadInMemoryStore();
    skills = await store.fetchSkills();
    families = await store.fetchFamilies();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefs().init();
  });

  SkillTreeV2Repository repo({
    Map<String, Map<String, SkillProgressRecord>>? progress,
  }) => SkillTreeV2Repository(
    store: InMemorySkillTreeV2Store(
      skills: skills,
      families: families,
      initialProgress: progress,
    ),
  );

  AppState riderState() =>
      const AppState.authenticated(
        User(id: 'alex', name: 'Alex', email: _riderId),
      ).copyWith(
        isGuest: false,
        usersProfile: RiderProfile(id: _riderId, email: _riderId, name: 'Alex'),
        hasResourceCatalogue: true,
      );

  AppState horseState() => riderState().copyWith(
    isForRider: false,
    horseProfile: HorseProfile(
      id: _horseId,
      name: 'Comet',
      currentOwnerId: _riderId,
    ),
  );

  Future<void> mount(
    WidgetTester tester, {
    required Size size,
    required AppCubit app,
    required SkillTreeV2Repository repository,
    ResourcesStore? resources,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      RepositoryProvider<ResourcesStore?>.value(
        value: resources,
        child: BlocProvider<AppCubit>.value(
          value: app,
          child: MaterialApp(
            theme: mainThemeDark,
            home: SkillTreeV2View(repository: repository),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  SkillTreeV2Cubit cubit(WidgetTester tester) =>
      tester.element(find.byType(SkillTreeV2Header)).read<SkillTreeV2Cubit>();

  SkillDetailV2Panel detail(WidgetTester tester) =>
      tester.widget<SkillDetailV2Panel>(find.byType(SkillDetailV2Panel));

  Finder inCard(String text) =>
      find.descendant(of: find.byKey(_card), matching: find.text(text));

  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    for (final subject in SkillSubject.values) {
      testWidgets('deselected ${subject.name} at ${size.width}px opens '
          'the Introductory starter', (tester) async {
        final isRider = subject == SkillSubject.rider;
        final resource = Resource(
          id: 'book',
          name: 'Daily checks',
          type: ResourceType.link,
          skillTreeIds: [_starter],
        );
        final resources = isRider && size.width < 900
            ? _MockResourcesStore()
            : null;
        if (resources != null) {
          when(
            () =>
                resources.getResourcesForSkill(skillId: any(named: 'skillId')),
          ).thenAnswer(
            (invocation) => Stream.value(
              invocation.namedArguments[#skillId] == _starter
                  ? [resource]
                  : const [],
            ),
          );
        }
        final app = _MockAppCubit();
        when(() => app.state).thenReturn(
          isRider
              ? const AppState.unauthenticated().copyWith(
                  hasResourceCatalogue: resources == null,
                  resources: resources == null ? [resource] : const [],
                )
              : horseState(),
        );
        when(() => app.isNewResource(any())).thenReturn(false);
        when(() => app.isRatingPositive(any())).thenReturn(false);
        when(() => app.isRatingNegative(any())).thenReturn(false);
        when(() => app.canEditResource(any())).thenReturn(false);
        await mount(
          tester,
          size: size,
          app: app,
          repository: repo(),
          resources: resources,
        );

        final categories = tester.widget<FeaturedCategoryNavigation>(
          find.byType(FeaturedCategoryNavigation),
        );
        expect(categories.selectedRealm, isNull);
        expect(categories.availableRealms, hasLength(isRider ? 5 : 3));
        expect(find.byKey(_search), findsOneWidget);
        expect(inCard('Where would you like to start?'), findsOneWidget);
        expect(inCard('Starting with the essentials'), findsOneWidget);
        expect(
          inCard(isRider ? 'Health Monitoring' : 'Standing Quietly'),
          findsOneWidget,
        );
        expect(find.byType(SkillFamilyListV2), findsNothing);
        expect(find.byType(SkillDetailV2Panel), findsNothing);
        if (isRider) expect(inCard('1 linked resource'), findsOneWidget);
        if (resources != null) {
          verify(
            () => resources.getResourcesForSkill(skillId: _starter),
          ).called(1);
        }

        await tap(tester, find.byKey(_open));
        final panel = detail(tester);
        expect(panel.skill.id, isRider ? _starter : _horseStarter);
        expect(panel.state.subject, subject);
        expect(
          panel.state.effectiveSelectedLevel,
          DifficultyState.Introductory,
        );
        expect(panel.state.expandedFamilyIds, contains(panel.skill.familyId));
        expect(panel.canSelfAssess, !isRider);
      });
    }
  }

  testWidgets('Experienced discovery cycles and opens the displayed level', (
    tester,
  ) async {
    final app = _MockAppCubit();
    when(() => app.state).thenReturn(riderState());
    await mount(
      tester,
      size: const Size(390, 844),
      app: app,
      repository: repo(),
    );
    await tap(tester, find.byKey(const Key('skillTreeV2LandingExperienced')));
    final card = find.byKey(_card);
    List<String?> cardText() => tester
        .widgetList<Text>(
          find.descendant(of: card, matching: find.byType(Text)),
        )
        .map((text) => text.data)
        .toList();
    final first = cardText();
    await tap(tester, find.byKey(const Key('skillTreeV2LandingShowAnother')));
    final second = cardText();
    expect(second, isNot(first));
    await tap(tester, find.byKey(_open));
    final panel = detail(tester);
    expect(second, contains(panel.skill.name));
    expect(
      panel.state.effectiveSelectedLevel,
      isIn([DifficultyState.Intermediate, DifficultyState.Advanced]),
    );
  });

  testWidgets('Continue and Try next use only the current profile', (
    tester,
  ) async {
    SkillProgressRecord record(
      String id,
      SkillSubject subject,
      DifficultyState level,
      LevelState state,
      int day,
    ) => SkillProgressRecord(
      skillId: id,
      subject: subject,
      levels: {level: LevelProgress(state: state)},
      updatedAt: DateTime.utc(2026, 11, day),
    );

    final repository = repo(
      progress: {
        'rider:$_riderId': {
          _leading: record(
            _leading,
            SkillSubject.rider,
            DifficultyState.Introductory,
            LevelState.LEARNING,
            15,
          ),
          _trot: record(
            _trot,
            SkillSubject.rider,
            DifficultyState.Intermediate,
            LevelState.LEARNING,
            20,
          ),
        },
        'horse:$_horseId': {
          _horseStarter: record(
            _horseStarter,
            SkillSubject.horse,
            DifficultyState.Introductory,
            LevelState.PROFICIENT,
            21,
          ),
        },
      },
    );
    final app = _MockAppCubit();
    final states = StreamController<AppState>.broadcast();
    addTearDown(states.close);
    whenListen(app, states.stream, initialState: riderState());
    await mount(
      tester,
      size: const Size(1280, 800),
      app: app,
      repository: repository,
    );

    expect(inCard('Continue practicing'), findsOneWidget);
    expect(inCard('Trot'), findsOneWidget);
    await tap(tester, find.byKey(_open));
    expect(detail(tester).skill.id, _trot);
    expect(
      detail(tester).state.effectiveSelectedLevel,
      DifficultyState.Intermediate,
    );

    states.add(horseState());
    await tester.pumpAndSettle();
    expect(cubit(tester).state.realm, isNull);
    expect(inCard('Continue practicing'), findsNothing);
    expect(inCard('Try next'), findsOneWidget);
    expect(inCard('Standing Quietly'), findsOneWidget);
    expect(
      inCard('Next level after Standing Quietly · Introductory'),
      findsOneWidget,
    );
    await tap(tester, find.byKey(_open));
    expect(detail(tester).skill.id, _horseStarter);
    expect(
      detail(tester).state.effectiveSelectedLevel,
      DifficultyState.Intermediate,
    );
  });

  testWidgets('Cross-category search clears back to its origin', (
    tester,
  ) async {
    final app = _MockAppCubit();
    when(() => app.state).thenReturn(riderState());
    await mount(
      tester,
      size: const Size(1280, 800),
      app: app,
      repository: repo(),
    );

    await tester.enterText(find.byKey(_search), 'Unlisted arena phrase');
    await tester.pumpAndSettle();
    expect(find.byKey(_card), findsNothing);
    expect(find.text('No matching skills'), findsOneWidget);
    expect(find.text('Suggest a name or example'), findsOneWidget);
    await tester.enterText(find.byKey(_search), 'trot');
    await tester.pumpAndSettle();
    expect(find.text('Search Results'), findsOneWidget);
    await tap(tester, find.byKey(const Key('skillCard_$_trot')));
    expect(detail(tester).skill.id, _trot);
    await tap(tester, find.byTooltip('Clear search'));
    expect(cubit(tester).state.realm, isNull);
    expect(find.byKey(_card), findsOneWidget);

    await tap(tester, find.byKey(const Key('skillTreeV2Realm_In_Hand')));
    expect(find.byType(SkillFamilyListV2), findsOneWidget);
    final previous = detail(tester).skill.id;
    await tester.enterText(find.byKey(_search), 'trot');
    await tester.pumpAndSettle();
    await tap(tester, find.byKey(const Key('skillCard_$_trot')));
    await tap(tester, find.byTooltip('Clear search'));
    expect(cubit(tester).state.realm, SkillCategory.In_Hand);
    expect(detail(tester).skill.id, previous);
    await tap(tester, find.byKey(const Key('skillTreeV2AllCategories')));
    expect(find.byType(SkillDetailV2Panel), findsNothing);
    expect(find.byKey(_card), findsOneWidget);

    await tap(tester, find.byKey(const Key('skillTreeV2Realm_In_Hand')));
    expect(find.byType(SkillFamilyListV2), findsOneWidget);
    await tap(tester, find.byKey(const Key('skillTreeV2Realm_In_Hand')));
    expect(cubit(tester).state.realm, isNull);
    expect(find.byType(SkillDetailV2Panel), findsNothing);
    expect(find.byKey(_card), findsOneWidget);
  });

  testWidgets(
    'A direct Skill Tree URL bypasses the landing until the bare route',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final app = _MockAppCubit();
      when(() => app.state).thenReturn(riderState());
      final router = GoRouter(
        initialLocation: '/SkillTree?skillId=$_trot&level=Advanced',
        routes: [
          GoRoute(
            path: SkillTreePage.path,
            builder: (context, state) => SkillTreePage(
              initialSkillId: state.uri.queryParameters['skillId'],
              initialLevel: DifficultyState.values
                  .asNameMap()[state.uri.queryParameters['level']],
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        BlocProvider<AppCubit>.value(
          value: app,
          child: RepositoryProvider<SkillTreeV2Repository>.value(
            value: repo(),
            child: MaterialApp.router(routerConfig: router),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(_card), findsNothing);
      expect(detail(tester).skill.id, _trot);
      expect(
        detail(tester).state.effectiveSelectedLevel,
        DifficultyState.Advanced,
      );

      await tap(tester, find.byKey(const Key('skillTreeV2Realm_Mounted')));
      expect(cubit(tester).state.realm, isNull);
      expect(find.byType(SkillDetailV2Panel), findsNothing);
      expect(find.byKey(_card), findsOneWidget);
      expect(
        router.routerDelegate.currentConfiguration.uri.toString(),
        SkillTreePage.path,
      );

      router.go('/SkillTree?skillId=$_trot&level=Advanced');
      await tester.pumpAndSettle();
      expect(detail(tester).skill.id, _trot);

      router.go(SkillTreePage.path);
      await tester.pumpAndSettle();
      expect(find.byType(SkillDetailV2Panel), findsNothing);
      expect(cubit(tester).state.realm, isNull);
      expect(find.byKey(_card), findsOneWidget);
    },
  );
}
