import 'package:authentication_repository/authentication_repository.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/cubit/skill_tree_v2_cubit.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/cubit/skill_tree_v2_state.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_view.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/sport_lenses/sport_lens_repository.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_detail_v2_panel.dart';
import 'package:horseandriderscompanion/Settings/settings_controller.dart';
import 'package:horseandriderscompanion/Settings/settings_controller_scope.dart';
import 'package:horseandriderscompanion/Settings/settings_service.dart';
import 'package:horseandriderscompanion/Utilities/SharedPreferences/shared_prefs.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockAppCubit extends MockCubit<AppState> implements AppCubit {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SettingsController settings;
  late SkillTreeV2Repository repository;
  late List<CurriculumSkill> skills;

  const riderId = 'alex@example.com';
  const horseId = 'horse-comet';
  const mountingId = 'rider.mounted.mounting';

  setUpAll(() async {
    await const SportLensRepository().load();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefs().init();
    settings = SettingsController(SettingsService());
    await settings.loadSettings();
    final store = await const AssetCurriculumV2Loader().loadInMemoryStore();
    repository = SkillTreeV2Repository(store: store);
    skills = await repository.fetchSkills();
    await repository.setLevelProgress(
      subject: SkillSubject.rider,
      profileDocId: riderId,
      skillId: mountingId,
      level: DifficultyState.Introductory,
      state: LevelState.PROFICIENT,
      actorUid: 'alex',
    );
  });
  tearDown(() => settings.dispose());

  AppState profileState({bool forRider = true, bool cachedHorse = false}) {
    return const AppState.authenticated(
      User(id: 'alex', name: 'Alex Rider', email: riderId),
    ).copyWith(
      isForRider: forRider,
      isGuest: false,
      usersProfile: RiderProfile(
        id: riderId,
        name: 'Alex Rider',
        email: riderId,
      ),
      horseProfile: cachedHorse
          ? HorseProfile(id: horseId, name: 'Comet', currentOwnerId: riderId)
          : null,
      hasResourceCatalogue: true,
      resources: const [],
    );
  }

  Widget wrap(
    _MockAppCubit app,
    ValueNotifier<String?> initialSkill, {
    bool enableInstructorPreview = false,
    bool withParentRoute = false,
  }) {
    final page = ValueListenableBuilder<String?>(
      valueListenable: initialSkill,
      builder: (context, id, _) => SkillTreeV2View(
        repository: repository,
        initialSkillId: id,
        initialLevel: DifficultyState.Intermediate,
        enableLocalInstructorPreview: enableInstructorPreview,
      ),
    );
    return SettingsControllerScope(
      controller: settings,
      child: BlocProvider<AppCubit>.value(
        value: app,
        child: MaterialApp(
          home: withParentRoute
              ? const Scaffold(body: Text('Previous page'))
              : page,
          initialRoute: withParentRoute ? '/skills' : '/',
          routes: {if (withParentRoute) '/skills': (_) => page},
        ),
      ),
    );
  }

  for (final size in [const Size(390, 844), const Size(1200, 900)]) {
    final layout = size.width < 900 ? 'mobile' : 'desktop';
    for (final exit in [
      'return action',
      'app back',
      'system back',
    ]) {
      testWidgets('Rider My Skills survives Horse browse via $exit '
          'on $layout', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final app = _MockAppCubit();
        final state = profileState(cachedHorse: exit == 'return action');
        when(() => app.state).thenReturn(state);
        final initialSkill = ValueNotifier<String?>(null);
        addTearDown(initialSkill.dispose);
        await tester.pumpWidget(wrap(app, initialSkill));
        await tester.pumpAndSettle();
        await tester.tap(find.text('My Skills'));
        await tester.pumpAndSettle();
        final mounting = find.byKey(const Key('mySkillCard_$mountingId'));
        await tester.ensureVisible(mounting);
        await tester.tap(mounting);
        await tester.pumpAndSettle();
        final cubit = tester
            .element(find.byKey(const Key('skillDetailV2_$mountingId')))
            .read<SkillTreeV2Cubit>();
        final mountingSkill = skills.singleWhere(
          (skill) => skill.id == mountingId,
        );
        final standing = skills.singleWhere(
          (skill) => mountingSkill.relatedSkills.any(
            (relation) =>
                relation.skillId == skill.id &&
                relation.relation == SkillRelationType.counterpart,
          ),
        );
        expect(standing.subject, SkillSubject.horse);
        expect(standing.name, 'Standing Under Saddle');
        final relatedTab = find.byKey(const Key('skillDetailTabRelated'));
        await tester.ensureVisible(relatedTab);
        await tester.tap(relatedTab);
        await tester.pumpAndSettle();
        expect(
          find.byKey(Key('relatedSkillChip_${mountingId}_${standing.id}')),
          findsNothing,
        );
        expect(
          find.byKey(Key('developSkillRelatedSkill_${standing.id}')),
          findsNothing,
        );
        expect(
          find.byKey(
            const Key(
              'relatedSkillChip_${mountingId}_rider.mounted.seat_balance',
            ),
          ),
          findsOneWidget,
        );

        // A deliberate external/direct skill request still permits Horse browsing.
        initialSkill.value = standing.id;
        await tester.pumpAndSettle();
        final panel = tester.widget<SkillDetailV2Panel>(
          find.byType(SkillDetailV2Panel),
        );
        expect(panel.skill.id, standing.id);
        expect(
          panel.state.effectiveSelectedLevel,
          DifficultyState.Intermediate,
        );
        expect(panel.state.loadedProfileKey, 'horse:none');
        expect(panel.canSelfAssess, isFalse);
        expect(panel.canVerify, isFalse);
        expect(panel.onLogPractice, isNull);
        expect(find.text('Browsing Horse Skills'), findsOneWidget);
        expect(find.text('Back to Rider skills'), findsOneWidget);

        switch (exit) {
          case 'My Skills':
            await tester.tap(find.text('My Skills'));
          case 'return action':
            await tester.tap(
              find.byKey(const Key('skillTreeV2ReturnToRiderSkills')),
            );
          case 'app back':
            await tester.tap(
              find.byKey(const Key('skillTreeV2AppBarBackButton')),
            );
          case 'system back':
            await tester.binding.handlePopRoute();
        }
        await tester.pumpAndSettle();
        expect(cubit.state.subject, SkillSubject.rider);
        expect(cubit.state.viewMode, SkillTreeV2ViewMode.summary);
        expect(cubit.state.loadedProfileKey, 'rider:$riderId');
        expect(cubit.state.progressBySkillId.keys, contains(mountingId));
        expect(
          cubit.state.progressBySkillId.keys,
          isNot(contains(standing.id)),
        );
        expect(
          find.byKey(const Key('mySkillCard_$mountingId')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('mySkillsEmptyState')), findsNothing);
        expect(
          find.byKey(const Key('skillTreeV2HorseBrowseNotice')),
          findsNothing,
        );
        expect(find.text('Rider Skills · Alex Rider'), findsOneWidget);
        expect(app.state.isForRider, isTrue);
        verifyNever(
          () => app.setSkillSubject(isForRider: any(named: 'isForRider')),
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets(
      'Back unwinds Horse search before leaving read-only browse on $layout',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final app = _MockAppCubit();
        when(() => app.state).thenReturn(profileState(cachedHorse: true));
        final initialSkill = ValueNotifier<String?>('horse.mounted.sidepass');
        addTearDown(initialSkill.dispose);
        await tester.pumpWidget(wrap(app, initialSkill, withParentRoute: true));
        await tester.pumpAndSettle();
        final cubit = tester
            .element(find.byType(SkillDetailV2Panel))
            .read<SkillTreeV2Cubit>();
        final before = cubit.state;
        expect(before.loadedProfileKey, 'horse:none');
        await tester.tap(
          find.byKey(const Key('skillTreeV2AppBarSearchButton')),
        );
        await tester.pumpAndSettle();
        final field = find.byKey(const Key('skillTreeV2SearchField'));
        await tester.enterText(field, 'Walk');
        await tester.pumpAndSettle();
        final result = find.byKey(const Key('skillCard_horse.mounted.walk'));
        expect(
          find.byKey(const Key('skillCard_rider.mounted.walk')),
          findsNothing,
        );
        await tester.ensureVisible(result);
        await tester.tap(result);
        await tester.pumpAndSettle();
        final lesson = tester.widget<SkillDetailV2Panel>(
          find.byType(SkillDetailV2Panel),
        );
        expect(lesson.skill.id, 'horse.mounted.walk');
        expect(lesson.canSelfAssess, isFalse);
        expect(lesson.canVerify, isFalse);
        expect(lesson.onLogPractice, isNull);

        await tester.tap(find.byKey(const Key('skillTreeV2AppBarBackButton')));
        await tester.pumpAndSettle();
        expect(cubit.state.searchQuery, 'Walk');
        expect(tester.widget<TextField>(field).controller?.text, 'Walk');
        expect(result, findsOneWidget);
        expect(cubit.state.loadedProfileKey, 'horse:none');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(field, findsNothing);
        expect(cubit.state.selectedSkillId, before.selectedSkillId);
        expect(
          cubit.state.effectiveSelectedLevel,
          before.effectiveSelectedLevel,
        );
        expect(cubit.state.loadedProfileKey, 'horse:none');
        expect(find.text('Browsing Horse Skills'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(cubit.state.loadedProfileKey, 'rider:$riderId');
        expect(
          find.byKey(const Key('skillTreeV2Realm_Husbandry')),
          findsOneWidget,
        );
        expect(find.text('Previous page'), findsNothing);
        verifyNever(
          () => app.setSkillSubject(isForRider: any(named: 'isForRider')),
        );
      },
    );

    testWidgets(
      'My Skills lesson returns to the list then Explore on $layout',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        // A distinctive skill adds the Riding Mix expansion, whose saved
        // state must never collide with the parent list's scroll offset.
        const piaffeId = 'rider.mounted.piaffe';
        await repository.setLevelProgress(
          subject: SkillSubject.rider,
          profileDocId: riderId,
          skillId: piaffeId,
          level: DifficultyState.Advanced,
          state: LevelState.LEARNING,
          actorUid: 'alex',
        );
        final app = _MockAppCubit();
        when(() => app.state).thenReturn(profileState());
        final initialSkill = ValueNotifier<String?>(null);
        addTearDown(initialSkill.dispose);
        await tester.pumpWidget(wrap(app, initialSkill, withParentRoute: true));
        await tester.pumpAndSettle();
        await tester.tap(find.text('My Skills'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('ridingMixActive')), findsOneWidget);
        final piaffe = find.byKey(const Key('mySkillCard_$piaffeId'));
        await tester.ensureVisible(piaffe);
        await tester.tap(piaffe);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('skillDetailV2_$piaffeId')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('skillTreeV2AppBarBackButton')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('ridingMixActive')), findsOneWidget);
        expect(piaffe, findsOneWidget);
        await tester.ensureVisible(find.text('Explore Skills'));
        await tester.tap(find.text('Explore Skills'));
        await tester.pumpAndSettle();
        expect(find.byType(SkillDetailV2Panel), findsNothing);
        expect(
          find.byKey(const Key('skillTreeV2Realm_Husbandry')),
          findsOneWidget,
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Previous page'), findsOneWidget);
      },
    );

    testWidgets(
      'Horse browse returns to the Rider detail and level on $layout',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final app = _MockAppCubit();
        when(() => app.state).thenReturn(profileState());
        final initialSkill = ValueNotifier<String?>('rider.mounted.trot');
        addTearDown(initialSkill.dispose);
        await tester.pumpWidget(wrap(app, initialSkill));
        await tester.pumpAndSettle();
        initialSkill.value = 'horse.mounted.trot';
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('skillTreeV2ReturnToRiderSkills')),
        );
        await tester.pumpAndSettle();
        final panel = tester.widget<SkillDetailV2Panel>(
          find.byType(SkillDetailV2Panel),
        );
        expect(panel.skill.id, 'rider.mounted.trot');
        expect(
          panel.state.effectiveSelectedLevel,
          DifficultyState.Intermediate,
        );
        expect(panel.state.loadedProfileKey, 'rider:$riderId');
        expect(panel.canSelfAssess, isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('Horse browse returns to the Rider overview on $layout', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final app = _MockAppCubit();
      when(() => app.state).thenReturn(profileState(cachedHorse: true));
      final initialSkill = ValueNotifier<String?>(null);
      addTearDown(initialSkill.dispose);
      await tester.pumpWidget(wrap(app, initialSkill));
      await tester.pumpAndSettle();
      final overviewRealm = find.byKey(const Key('skillTreeV2Realm_Husbandry'));
      final cubit = tester.element(overviewRealm).read<SkillTreeV2Cubit>();
      expect(cubit.state.realm, isNull);
      expect(cubit.state.selectedSkill, isNull);

      initialSkill.value = 'horse.mounted.trot';
      await tester.pumpAndSettle();
      expect(find.text('Browsing Horse Skills'), findsOneWidget);
      expect(cubit.state.loadedProfileKey, 'horse:none');

      final returnAction = find.byKey(
        const Key('skillTreeV2ReturnToRiderSkills'),
      );
      await tester.ensureVisible(returnAction);
      await tester.tap(returnAction);
      await tester.pumpAndSettle();
      expect(cubit.state.subject, SkillSubject.rider);
      expect(cubit.state.loadedProfileKey, 'rider:$riderId');
      expect(cubit.state.realm, isNull);
      expect(cubit.state.selectedSkill, isNull);
      expect(find.byType(SkillDetailV2Panel), findsNothing);
      expect(overviewRealm, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'desktop Explore Horse link system Back restores Rider origin and level',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final app = _MockAppCubit();
      when(() => app.state).thenReturn(profileState(cachedHorse: true));
      final initialSkill = ValueNotifier<String?>(null);
      addTearDown(initialSkill.dispose);
      await tester.pumpWidget(wrap(app, initialSkill, withParentRoute: true));
      await tester.pumpAndSettle();

      // Browse normally without first visiting My Skills or opening a URL.
      await tester.tap(find.byKey(const Key('skillTreeV2Realm_Mounted')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('skillTreeV2AppBarSearchButton')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('skillTreeV2SearchField')),
        'Trot',
      );
      await tester.pumpAndSettle();
      final trot = find.byKey(const Key('skillCard_rider.mounted.trot'));
      await tester.ensureVisible(trot);
      await tester.tap(trot);
      await tester.pumpAndSettle();
      final intermediate = find.byKey(
        const Key('levelTab_rider.mounted.trot_Intermediate'),
      );
      await tester.ensureVisible(intermediate);
      await tester.tap(intermediate);
      await tester.pumpAndSettle();
      final cubit = tester
          .element(find.byKey(const Key('skillDetailV2_rider.mounted.trot')))
          .read<SkillTreeV2Cubit>();

      // Resource and Dictionary requests enter through initialSkillId too.
      initialSkill.value = 'horse.mounted.trot';
      await tester.pumpAndSettle();
      final horsePanel = tester.widget<SkillDetailV2Panel>(
        find.byType(SkillDetailV2Panel),
      );
      expect(horsePanel.state.loadedProfileKey, 'horse:none');
      expect(horsePanel.canSelfAssess, isFalse);
      expect(horsePanel.onLogPractice, isNull);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Previous page'), findsNothing);
      expect(cubit.state.viewMode, SkillTreeV2ViewMode.browse);
      expect(cubit.state.subject, SkillSubject.rider);
      expect(cubit.state.selectedSkillId, 'rider.mounted.trot');
      expect(cubit.state.effectiveSelectedLevel, DifficultyState.Intermediate);
      expect(cubit.state.loadedProfileKey, 'rider:$riderId');
      expect(find.text('Browsing Horse Skills'), findsNothing);
      expect(app.state.isForRider, isTrue);
      verifyNever(
        () => app.setSkillSubject(isForRider: any(named: 'isForRider')),
      );

      // The external link ended the previous search. After the restored
      // Rider lesson, Back returns to the gallery, then the previous page.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('skillTreeV2Realm_Husbandry')),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Previous page'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final size in [const Size(390, 844), const Size(1200, 900)]) {
    final layout = size.width < 900 ? 'mobile' : 'desktop';
    testWidgets('matrix Back restores summary then Explore on $layout', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final app = _MockAppCubit();
      when(() => app.state).thenReturn(profileState());
      final initialSkill = ValueNotifier<String?>(null);
      addTearDown(initialSkill.dispose);
      await tester.pumpWidget(
        wrap(
          app,
          initialSkill,
          enableInstructorPreview: true,
          withParentRoute: true,
        ),
      );
      await tester.pumpAndSettle();
      final cubit = tester
          .element(find.byKey(const Key('skillTreeV2View')))
          .read<SkillTreeV2Cubit>();
      await tester.tap(find.text('My Skills'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('reviewVerificationsButton')));
      await tester.pumpAndSettle();
      expect(cubit.state.viewMode, SkillTreeV2ViewMode.matrix);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(cubit.state.viewMode, SkillTreeV2ViewMode.summary);
      expect(find.text('Previous page'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(cubit.state.viewMode, SkillTreeV2ViewMode.browse);
      expect(
        find.byKey(const Key('skillTreeV2Realm_Husbandry')),
        findsOneWidget,
      );
      expect(find.text('Previous page'), findsNothing);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Previous page'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final action in ['Category selection', 'nonempty search']) {
    final expected = action == 'Category selection' ? 'clears' : 'preserves';
    testWidgets('desktop $action $expected the My Skills return', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final app = _MockAppCubit();
      when(() => app.state).thenReturn(profileState());
      final initialSkill = ValueNotifier<String?>(null);
      addTearDown(initialSkill.dispose);
      await tester.pumpWidget(wrap(app, initialSkill, withParentRoute: true));
      await tester.pumpAndSettle();
      await tester.tap(find.text('My Skills'));
      await tester.pumpAndSettle();
      final mounting = find.byKey(const Key('mySkillCard_$mountingId'));
      await tester.ensureVisible(mounting);
      await tester.tap(mounting);
      await tester.pumpAndSettle();

      if (action == 'Category selection') {
        tester
            .element(find.byKey(const Key('skillDetailV2_$mountingId')))
            .read<SkillTreeV2Cubit>()
            .selectRealm(SkillCategory.In_Hand);
      } else {
        await tester.tap(
          find.byKey(const Key('skillTreeV2AppBarSearchButton')),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('skillTreeV2SearchField')),
          'Walk',
        );
      }
      await tester.pumpAndSettle();
      if (action == 'nonempty search') {
        // Search is temporary. Its original reader and My Skills caller
        // should both survive.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('skillDetailV2_$mountingId')),
          findsOneWidget,
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(mounting, findsOneWidget);
      }
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('skillTreeV2Realm_Husbandry')),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Previous page'), findsOneWidget);
      expect(find.byKey(const Key('mySkillCard_$mountingId')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Explicit Horse profile keeps Horse My Skills and recording', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    const standingId = 'horse.mounted.standing';
    await repository.setLevelProgress(
      subject: SkillSubject.horse,
      profileDocId: horseId,
      skillId: standingId,
      level: DifficultyState.Introductory,
      state: LevelState.LEARNING,
      actorUid: 'alex',
    );
    final app = _MockAppCubit();
    when(
      () => app.state,
    ).thenReturn(profileState(forRider: false, cachedHorse: true));
    final initialSkill = ValueNotifier<String?>(null);
    addTearDown(initialSkill.dispose);
    await tester.pumpWidget(wrap(app, initialSkill));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My Skills'));
    await tester.pumpAndSettle();
    final horseCard = find.byKey(const Key('mySkillCard_$standingId'));
    expect(horseCard, findsOneWidget);
    expect(find.byKey(const Key('mySkillCard_$mountingId')), findsNothing);
    await tester.ensureVisible(horseCard);
    await tester.tap(horseCard);
    await tester.pumpAndSettle();
    final panel = tester.widget<SkillDetailV2Panel>(
      find.byType(SkillDetailV2Panel),
    );
    expect(panel.state.subject, SkillSubject.horse);
    expect(panel.state.loadedProfileKey, 'horse:$horseId');
    expect(panel.canSelfAssess, isTrue);
    expect(find.byKey(const Key('skillTreeV2HorseBrowseNotice')), findsNothing);
    await tester.tap(find.byKey(const Key('skillTreeV2AppBarBackButton')));
    await tester.pumpAndSettle();
    expect(horseCard, findsOneWidget);
    expect(find.text('Horse Skills · Comet'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
