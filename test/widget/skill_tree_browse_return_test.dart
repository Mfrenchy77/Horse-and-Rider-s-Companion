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

  Widget wrap(_MockAppCubit app, ValueNotifier<String?> initialSkill) {
    return SettingsControllerScope(
      controller: settings,
      child: BlocProvider<AppCubit>.value(
        value: app,
        child: MaterialApp(
          home: ValueListenableBuilder<String?>(
            valueListenable: initialSkill,
            builder: (context, id, _) => SkillTreeV2View(
              repository: repository,
              initialSkillId: id,
              initialLevel: DifficultyState.Intermediate,
            ),
          ),
        ),
      ),
    );
  }

  for (final size in [const Size(390, 844), const Size(1200, 900)]) {
    final layout = size.width < 900 ? 'mobile' : 'desktop';
    for (final exit in [
      'My Skills',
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
