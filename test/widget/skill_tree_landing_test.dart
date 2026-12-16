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
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/illustrated_category_gallery.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_detail_v2_panel.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_family_list_v2.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';
import 'package:horseandriderscompanion/Utilities/SharedPreferences/shared_prefs.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockAppCubit extends MockCubit<AppState> implements AppCubit {}

const _riderId = 'alex@example.com';
const _horseId = 'horse-comet';
const _horseStarter = 'horse.in_hand.standing_quietly';
const _leading = 'rider.in_hand.leading';
const _trot = 'rider.mounted.trot';
const _continueLink = Key('skillTreeV2ContinuePracticing');
const _searchButton = Key('skillTreeV2AppBarSearchButton');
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

  SkillTreeV2Cubit cubit(WidgetTester tester) => tester
      .element(find.byKey(const Key('skillTreeV2View')))
      .read<SkillTreeV2Cubit>();

  SkillDetailV2Panel detail(WidgetTester tester) =>
      tester.widget<SkillDetailV2Panel>(find.byType(SkillDetailV2Panel));

  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    for (final subject in SkillSubject.values) {
      testWidgets('clean landing ${subject.name} at ${size.width}px shows '
          'illustrated categories only and enters category without opening '
          'a skill', (tester) async {
        final isRider = subject == SkillSubject.rider;
        final app = _MockAppCubit();
        when(() => app.state).thenReturn(
          isRider ? const AppState.unauthenticated() : horseState(),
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
        );

        final categories = tester.widget<IllustratedCategoryGallery>(
          find.byType(IllustratedCategoryGallery),
        );
        expect(categories.selectedRealm, isNull);
        expect(categories.realms, hasLength(isRider ? 5 : 3));
        expect(find.byKey(_searchButton), findsOneWidget);
        expect(find.byKey(_continueLink), findsNothing);
        expect(find.byType(SkillFamilyListV2), findsNothing);
        expect(find.byType(SkillDetailV2Panel), findsNothing);

        await tap(tester, find.byKey(const Key('skillTreeV2Realm_Mounted')));
        expect(cubit(tester).state.realm, SkillCategory.Mounted);
        expect(cubit(tester).state.selectedSkill, isNull);
        expect(find.byType(SkillFamilyListV2), findsOneWidget);
        expect(find.byType(SkillDetailV2Panel), findsNothing);
      });
    }
  }

  testWidgets(
    'Quiet Continue practicing link uses only current profile progress',
    (tester) async {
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

      expect(find.byKey(_continueLink), findsOneWidget);
      expect(
        find.textContaining('Continue practicing · Trot', findRichText: true),
        findsOneWidget,
      );
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      final link = find.byKey(_continueLink);
      await tester.ensureVisible(link);
      await tester.pumpAndSettle();
      final text = tester.widget<RichText>(
        find.descendant(of: link, matching: find.byType(RichText)).first,
      );
      expect(text.textScaler.scale(14), 21);
      expect(tester.getSemantics(link).label, 'Continue practicing · Trot');
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(_continueLink));
      expect(detail(tester).skill.id, _trot);
      expect(
        detail(tester).state.effectiveSelectedLevel,
        DifficultyState.Intermediate,
      );

      states.add(horseState());
      await tester.pumpAndSettle();
      expect(cubit(tester).state.realm, isNull);
      // Horse has only Proficient (no active Learning) so no Continue link.
      expect(find.byKey(_continueLink), findsNothing);
    },
  );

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

    await tap(tester, find.byKey(_searchButton));
    await tester.enterText(find.byKey(_search), 'Unlisted arena phrase');
    await tester.pumpAndSettle();
    expect(find.byType(IllustratedCategoryGallery), findsNothing);
    expect(find.text('No matching skills'), findsOneWidget);
    expect(find.text('Suggest a name or example'), findsOneWidget);
    await tester.enterText(find.byKey(_search), 'trot');
    await tester.pumpAndSettle();
    expect(find.text('Search Results'), findsOneWidget);
    await tap(tester, find.byKey(const Key('skillCard_$_trot')));
    expect(detail(tester).skill.id, _trot);
    await tap(tester, find.byTooltip('Close search'));
    expect(cubit(tester).state.realm, isNull);
    expect(find.byType(IllustratedCategoryGallery), findsOneWidget);

    await tap(tester, find.byKey(const Key('skillTreeV2Realm_In_Hand')));
    expect(find.byType(SkillFamilyListV2), findsOneWidget);
    await tap(tester, find.byKey(_searchButton));
    await tester.enterText(find.byKey(_search), 'trot');
    await tester.pumpAndSettle();
    await tap(tester, find.byKey(const Key('skillCard_$_trot')));
    await tap(tester, find.byTooltip('Close search'));
    expect(cubit(tester).state.realm, SkillCategory.In_Hand);
    expect(find.byType(SkillDetailV2Panel), findsNothing);
    await tap(tester, find.byKey(const Key('skillTreeV2AllCategories')));
    expect(find.byType(SkillDetailV2Panel), findsNothing);
    expect(find.byType(IllustratedCategoryGallery), findsOneWidget);

    await tap(tester, find.byKey(const Key('skillTreeV2Realm_In_Hand')));
    expect(find.byType(SkillFamilyListV2), findsOneWidget);
    await tap(tester, find.byKey(const Key('skillTreeV2Realm_In_Hand')));
    expect(cubit(tester).state.realm, isNull);
    expect(find.byType(SkillDetailV2Panel), findsNothing);
    expect(find.byType(IllustratedCategoryGallery), findsOneWidget);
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
      expect(find.byType(IllustratedCategoryGallery), findsNothing);
      expect(detail(tester).skill.id, _trot);
      expect(
        detail(tester).state.effectiveSelectedLevel,
        DifficultyState.Advanced,
      );

      router.go(SkillTreePage.path);
      await tester.pumpAndSettle();
      expect(find.byType(SkillDetailV2Panel), findsNothing);
      expect(cubit(tester).state.realm, isNull);
      expect(find.byType(IllustratedCategoryGallery), findsOneWidget);
    },
  );
}
