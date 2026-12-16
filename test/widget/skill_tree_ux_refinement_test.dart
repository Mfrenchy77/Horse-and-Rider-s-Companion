// ignore_for_file: lines_longer_than_80_chars

import 'dart:async';
import 'dart:io';

import 'package:authentication_repository/authentication_repository.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_view.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/illustrated_category_gallery.dart';
import 'package:horseandriderscompanion/Settings/settings_controller.dart';
import 'package:horseandriderscompanion/Settings/settings_controller_scope.dart';
import 'package:horseandriderscompanion/Settings/settings_service.dart';
import 'package:horseandriderscompanion/Theme/surface_gradients.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';
import 'package:mocktail/mocktail.dart';

import '../support/visual_test_helpers.dart';

class _MockAppCubit extends MockCubit<AppState> implements AppCubit {}

AppState _buildAppState({bool isForRider = true, HorseProfile? horseProfile}) {
  final rider = RiderProfile(
    id: 'uid-alex',
    email: 'alex@example.com',
    name: 'Alex Rider',
    homeUrl: '',
    picUrl: '',
  );
  return const AppState.authenticated(
    User(id: 'uid-alex', name: 'Alex Rider', email: 'alex@example.com'),
  ).copyWith(
    isGuest: false,
    isForRider: isForRider,
    usersProfile: rider,
    horseProfile: horseProfile,
    hasResourceCatalogue: true,
    resources: const [],
  );
}

ThemeData _withScreenshotFonts(ThemeData base) {
  return base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: 'Roboto'),
    primaryTextTheme: base.primaryTextTheme.apply(fontFamily: 'Roboto'),
    chipTheme: base.chipTheme.copyWith(
      labelStyle: (base.chipTheme.labelStyle ?? const TextStyle()).copyWith(
        fontFamily: 'Roboto',
      ),
    ),
  );
}

Future<InMemorySkillTreeV2Store> _createMultiStateStore({
  required List<SkillFamily> families,
  required List<CurriculumSkill> skills,
}) async {
  const riderProfileId = 'alex@example.com';
  const horseId = 'horse-comet';
  final store = InMemorySkillTreeV2Store(
    families: families,
    skills: skills,
    initialVerifications: {
      'rider:$riderProfileId': {
        'rider.mounted.walk': SkillVerificationRecord(
          skillId: 'rider.mounted.walk',
          levels: {
            DifficultyState.Introductory: LevelVerification(
              verifiedByUid: 'coach-sam',
              verifiedByName: 'Coach Sam',
              verifiedAt: DateTime(2026, 11, 21),
            ),
          },
        ),
        'rider.husbandry.grooming': SkillVerificationRecord(
          skillId: 'rider.husbandry.grooming',
          levels: {
            DifficultyState.Introductory: LevelVerification(
              verifiedByUid: 'coach-sam',
              verifiedByName: 'Coach Sam',
              verifiedAt: DateTime(2026, 11, 21),
            ),
          },
        ),
      },
      'horse:$horseId': {
        'horse.in_hand.standing_quietly': SkillVerificationRecord(
          skillId: 'horse.in_hand.standing_quietly',
          levels: {
            DifficultyState.Introductory: LevelVerification(
              verifiedByUid: 'coach-sam',
              verifiedByName: 'Coach Sam',
              verifiedAt: DateTime(2026, 11, 21),
            ),
          },
        ),
      },
    },
  );

  // Rider Mounted -> Gaits, Rhythm & Transitions showcases all states:
  // - Walk: Intro Instructor Verified
  // - Trot: Intro Proficient, Intermediate Learning, Advanced Not Started
  // - Canter: Intro Learning, Intermediate/Advanced Not Started
  await store.setLevelProgress(
    subject: SkillSubject.rider,
    profileDocId: riderProfileId,
    skillId: 'rider.mounted.walk',
    level: DifficultyState.Introductory,
    state: LevelState.PROFICIENT,
    actorUid: 'uid-alex',
  );
  await store.setLevelProgress(
    subject: SkillSubject.rider,
    profileDocId: riderProfileId,
    skillId: 'rider.mounted.trot',
    level: DifficultyState.Introductory,
    state: LevelState.PROFICIENT,
    actorUid: 'uid-alex',
  );
  await store.setLevelProgress(
    subject: SkillSubject.rider,
    profileDocId: riderProfileId,
    skillId: 'rider.mounted.trot',
    level: DifficultyState.Intermediate,
    state: LevelState.LEARNING,
    actorUid: 'uid-alex',
  );
  await store.setLevelProgress(
    subject: SkillSubject.rider,
    profileDocId: riderProfileId,
    skillId: 'rider.mounted.canter',
    level: DifficultyState.Introductory,
    state: LevelState.LEARNING,
    actorUid: 'uid-alex',
  );
  await store.setLevelProgress(
    subject: SkillSubject.rider,
    profileDocId: riderProfileId,
    skillId: 'rider.husbandry.grooming',
    level: DifficultyState.Introductory,
    state: LevelState.PROFICIENT,
    actorUid: 'uid-alex',
  );
  await store.setLevelProgress(
    subject: SkillSubject.rider,
    profileDocId: riderProfileId,
    skillId: 'rider.husbandry.grooming',
    level: DifficultyState.Intermediate,
    state: LevelState.LEARNING,
    actorUid: 'uid-alex',
  );
  // Horse progress stays isolated to Comet.
  await store.setLevelProgress(
    subject: SkillSubject.horse,
    profileDocId: horseId,
    skillId: 'horse.in_hand.standing_quietly',
    level: DifficultyState.Introductory,
    state: LevelState.PROFICIENT,
    actorUid: 'uid-alex',
  );
  await store.setLevelProgress(
    subject: SkillSubject.horse,
    profileDocId: horseId,
    skillId: 'horse.in_hand.longeing',
    level: DifficultyState.Introductory,
    state: LevelState.LEARNING,
    actorUid: 'uid-alex',
  );
  return store;
}

Widget _wrapTree({
  required AppCubit appCubit,
  required SkillTreeV2Repository repo,
  required SettingsController settings,
  ThemeData? themeOverride,
  bool disableAnimations = false,
  String? initialSkillId,
  DifficultyState? initialLevel,
}) {
  final theme = themeOverride ?? mainThemeDark;
  return SettingsControllerScope(
    controller: settings,
    child: BlocProvider<AppCubit>.value(
      value: appCubit,
      child: MaterialApp(
        key: UniqueKey(),
        debugShowCheckedModeBanner: false,
        theme: theme,
        darkTheme: theme,
        themeMode: theme.brightness == Brightness.dark
            ? ThemeMode.dark
            : ThemeMode.light,
        builder: (context, child) {
          final gradients = Theme.of(context).extension<SurfaceGradients>();
          Widget result = DecoratedBox(
            decoration: BoxDecoration(gradient: gradients?.background),
            child: child ?? const SizedBox.shrink(),
          );
          if (disableAnimations) {
            result = MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: result,
            );
          }
          return result;
        },
        home: SkillTreeV2View(
          repository: repo,
          initialSkillId: initialSkillId,
          initialLevel: initialLevel,
        ),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SettingsController settings;
  late List<SkillFamily> allFamilies;
  late List<CurriculumSkill> allSkills;

  setUpAll(() async {
    settings = SettingsController(SettingsService());
    await settings.loadSettings();
    await loadPortableTestFonts();
    await DictionaryRepository.cachedEntries();
    final baseStore = await const AssetCurriculumV2Loader().loadInMemoryStore();
    allFamilies = await baseStore.fetchFamilies();
    allSkills = await baseStore.fetchSkills();
  });

  group('Skill Tree UX Refinement', () {
    testWidgets(
      'keeps Rider and Horse category order and adapts the selected category '
      'to desktop (1280px), tablet (768px), and intermediate (640px) widths',
      (tester) async {
        final store = await _createMultiStateStore(
          families: allFamilies,
          skills: allSkills,
        );
        final repo = SkillTreeV2Repository(store: store);
        final mockAppCubit = _MockAppCubit();
        final stateController = StreamController<AppState>.broadcast();
        addTearDown(stateController.close);

        final riderState = _buildAppState();
        final horseState = _buildAppState(
          isForRider: false,
          horseProfile: HorseProfile(id: 'horse-comet', name: 'Comet'),
        );
        when(() => mockAppCubit.state).thenReturn(riderState);
        whenListen(
          mockAppCubit,
          stateController.stream,
          initialState: riderState,
        );

        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.view.devicePixelRatio = 1;

        for (final size in const [
          Size(1280, 860),
          Size(768, 1024),
          Size(640, 820),
        ]) {
          tester.view.physicalSize = size;
          when(() => mockAppCubit.state).thenReturn(riderState);
          await tester.pumpWidget(
            _wrapTree(
              appCubit: mockAppCubit,
              repo: repo,
              settings: settings,
              themeOverride: _withScreenshotFonts(mainThemeDark),
            ),
          );
          await tester.pumpAndSettle();

          const riderRealms = [
            SkillCategory.Husbandry,
            SkillCategory.In_Hand,
            SkillCategory.Mounted,
            SkillCategory.Driving,
            SkillCategory.Other,
          ];

          expect(find.byType(IllustratedCategoryGallery), findsOneWidget);
          final rects = [
            for (final realm in riderRealms)
              tester.getRect(find.byKey(Key('skillTreeV2Realm_${realm.name}'))),
          ];
          if (size.width >= 700) {
            expect(rects[0].top, rects[1].top);
            expect(rects[0].left, lessThan(rects[1].left));
            expect(rects[2].top, rects[3].top);
            expect(rects[4].top, greaterThan(rects[2].bottom));
          } else {
            for (var i = 0; i < rects.length - 1; i++) {
              expect(rects[i].bottom, lessThan(rects[i + 1].top));
            }
          }

          await tester.tap(find.byKey(const Key('skillTreeV2Realm_Mounted')));
          await tester.pumpAndSettle();
          if (size.width < 900) {
            expect(find.byType(CompactSelectedCategoryBanner), findsOneWidget);
            expect(find.text('Mounted'), findsOneWidget);
            expect(find.text('Mounted Skill Families'), findsNothing);
            final gaits = find.byKey(
              const Key(
                'skillFamilyHeader_rider.mounted.gaits_rhythm_transitions',
              ),
            );
            final other = find.byKey(
              const Key(
                'skillFamilyHeader_rider.mounted.position_balance_safety',
              ),
            );
            expect(other, findsOneWidget);
            await tester.ensureVisible(gaits);
            await tester.tap(gaits);
            await tester.pumpAndSettle();
            expect(other, findsNothing);
            expect(
              find.byKey(const Key('skillCard_rider.mounted.trot')),
              findsOneWidget,
            );
            await tester.tap(
              find.byKey(const Key('skillTreeV2AppBarBackButton')),
            );
            await tester.pumpAndSettle();
            expect(gaits, findsOneWidget);
            expect(other, findsOneWidget);
            expect(
              find.byKey(const Key('skillCard_rider.mounted.trot')),
              findsNothing,
            );
          } else {
            expect(find.text('Mounted Skill Families'), findsOneWidget);
          }

          // Return to Landing and switch to Horse -> 3 categories cleanly.
          final allCategories = find.byKey(
            const Key('skillTreeV2AllCategories'),
          );
          await tester.ensureVisible(allCategories);
          await tester.tap(allCategories);
          await tester.pumpAndSettle();
          expect(find.byType(IllustratedCategoryGallery), findsOneWidget);
          when(() => mockAppCubit.state).thenReturn(horseState);
          stateController.add(horseState);
          await tester.pumpAndSettle();

          final inHandRect = tester.getRect(
            find.byKey(const Key('skillTreeV2Realm_In_Hand')),
          );
          final mountedRect = tester.getRect(
            find.byKey(const Key('skillTreeV2Realm_Mounted')),
          );
          final drivingRect = tester.getRect(
            find.byKey(const Key('skillTreeV2Realm_Driving')),
          );
          if (size.width >= 700) {
            expect(inHandRect.top, mountedRect.top);
            expect(inHandRect.left, lessThan(mountedRect.left));
            expect(drivingRect.top, greaterThan(inHandRect.bottom));
          } else {
            expect(inHandRect.bottom, lessThan(mountedRect.top));
            expect(mountedRect.bottom, lessThan(drivingRect.top));
          }
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'preserves compact mobile banner and desktop category switch state '
      'across category switches and All categories returns',
      (tester) async {
        final store = await _createMultiStateStore(
          families: allFamilies,
          skills: allSkills,
        );
        final repo = SkillTreeV2Repository(store: store);
        final mockAppCubit = _MockAppCubit();
        when(() => mockAppCubit.state).thenReturn(_buildAppState());

        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.view.devicePixelRatio = 1;

        // 1) Mobile 390px shows compact selected-category banner & All categories.
        tester.view.physicalSize = const Size(390, 844);
        await tester.pumpWidget(
          _wrapTree(appCubit: mockAppCubit, repo: repo, settings: settings),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('skillTreeV2Realm_Mounted')));
        await tester.pumpAndSettle();
        expect(find.byType(CompactSelectedCategoryBanner), findsOneWidget);
        expect(
          find.byKey(const Key('skillTreeV2AllCategories')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('skillTreeV2Realm_Husbandry')),
          findsNothing,
        );

        // 2) Desktop 1280px: opening Mounted -> Gaits -> Trot opens split view;
        // switching left rail to Husbandry keeps Trot open and shows Return cue.
        tester.view.physicalSize = const Size(1280, 860);
        await tester.pumpWidget(
          _wrapTree(appCubit: mockAppCubit, repo: repo, settings: settings),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('skillTreeV2Realm_Mounted')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(
            const Key(
              'skillFamilyHeader_rider.mounted.gaits_rhythm_transitions',
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('skillCard_rider.mounted.trot')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('skillDetailV2_rider.mounted.trot')),
          findsOneWidget,
        );

        // Switch left category to Husbandry -> Trot remains open + Return cue.
        await tester.tap(find.byKey(const Key('skillTreeV2Realm_Husbandry')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('skillDetailV2_rider.mounted.trot')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const Key('skillTreeV2ReturnToSkillCategory')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Mounted Skill Families'), findsOneWidget);

        // Return to All categories -> returns cleanly to Landing.
        await tester.tap(find.byKey(const Key('skillTreeV2AllCategories')));
        await tester.pumpAndSettle();
        expect(find.byType(IllustratedCategoryGallery), findsOneWidget);
        expect(
          find.byKey(const Key('skillDetailV2_rider.mounted.trot')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'displays 3 distinct self-assessment button states, accurate multi-level '
      'row indicators, Instructor Verified distinction, Rider/Horse isolation, '
      'and repository persistence across Dark & Light themes',
      (tester) async {
        final store = await _createMultiStateStore(
          families: allFamilies,
          skills: allSkills,
        );
        final repo = SkillTreeV2Repository(store: store);
        final mockAppCubit = _MockAppCubit();
        final stateController = StreamController<AppState>.broadcast();
        addTearDown(stateController.close);

        final riderState = _buildAppState();
        final horseState = _buildAppState(
          isForRider: false,
          horseProfile: HorseProfile(id: 'horse-comet', name: 'Comet'),
        );
        when(() => mockAppCubit.state).thenReturn(riderState);
        whenListen(
          mockAppCubit,
          stateController.stream,
          initialState: riderState,
        );

        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1280, 860);

        for (final theme in [mainThemeDark, mainThemeLight]) {
          when(() => mockAppCubit.state).thenReturn(riderState);
          await tester.pumpWidget(
            _wrapTree(
              appCubit: mockAppCubit,
              repo: repo,
              settings: settings,
              themeOverride: _withScreenshotFonts(theme),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('skillTreeV2Realm_Mounted')));
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(
              const Key(
                'skillFamilyHeader_rider.mounted.gaits_rhythm_transitions',
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(const Key('skillCard_rider.mounted.trot')),
          );
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(const Key('levelTab_rider.mounted.trot_Advanced')),
          );
          await tester.pumpAndSettle();

          // Row level pills show independent multi-level statuses truthfully:
          // Walk: Verified, Trot: Intro·Proficient + Int·Learning + neutral Adv,
          // Canter: Intro·Learning + neutral Int/Adv.
          expect(
            find.descendant(
              of: find.byKey(
                const Key('skillRowLevelPill_rider.mounted.walk_Introductory'),
              ),
              matching: find.text('Intro · Verified'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: find.byKey(
                const Key('skillRowLevelPill_rider.mounted.trot_Introductory'),
              ),
              matching: find.text('Intro · Proficient'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: find.byKey(
                const Key('skillRowLevelPill_rider.mounted.trot_Intermediate'),
              ),
              matching: find.text('Int · Learning'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: find.byKey(
                const Key('skillRowLevelPill_rider.mounted.trot_Advanced'),
              ),
              matching: find.text('Adv'),
            ),
            findsOneWidget,
          );

          // Check Advanced -> Not Started state: both buttons neutral + status badge.
          expect(
            find.descendant(
              of: find.byKey(
                const Key('selfAssessStatusBadge_rider.mounted.trot_Advanced'),
              ),
              matching: find.text('Status: Not Started'),
            ),
            findsOneWidget,
          );
          final advLearn = tester.widget<ChoiceChip>(
            find.byKey(const Key('assessLearning_rider.mounted.trot_Advanced')),
          );
          final advProf = tester.widget<ChoiceChip>(
            find.byKey(
              const Key('assessProficient_rider.mounted.trot_Advanced'),
            ),
          );
          expect(advLearn.selected, isFalse);
          expect(advProf.selected, isFalse);

          // Check Intermediate -> Learning state.
          await tester.tap(
            find.byKey(const Key('levelTab_rider.mounted.trot_Intermediate')),
          );
          await tester.pumpAndSettle();
          expect(
            find.descendant(
              of: find.byKey(
                const Key(
                  'selfAssessStatusBadge_rider.mounted.trot_Intermediate',
                ),
              ),
              matching: find.text('Status: Learning'),
            ),
            findsOneWidget,
          );
          final intLearn = tester.widget<ChoiceChip>(
            find.byKey(
              const Key('assessLearning_rider.mounted.trot_Intermediate'),
            ),
          );
          final intProf = tester.widget<ChoiceChip>(
            find.byKey(
              const Key('assessProficient_rider.mounted.trot_Intermediate'),
            ),
          );
          expect(intLearn.selected, isTrue);
          expect(intProf.selected, isFalse);
          expect(intLearn.selectedColor, isNot(equals(intProf.selectedColor)));
          expect(
            find.descendant(
              of: find.byKey(
                const Key('assessLearning_rider.mounted.trot_Intermediate'),
              ),
              matching: find.byIcon(Icons.check_rounded),
            ),
            findsOneWidget,
          );

          // Check Introductory -> Proficient state.
          await tester.tap(
            find.byKey(const Key('levelTab_rider.mounted.trot_Introductory')),
          );
          await tester.pumpAndSettle();
          expect(
            find.descendant(
              of: find.byKey(
                const Key(
                  'selfAssessStatusBadge_rider.mounted.trot_Introductory',
                ),
              ),
              matching: find.text('Status: Proficient'),
            ),
            findsOneWidget,
          );
          final introProf = tester.widget<ChoiceChip>(
            find.byKey(
              const Key('assessProficient_rider.mounted.trot_Introductory'),
            ),
          );
          expect(introProf.selected, isTrue);
          expect(
            find.descendant(
              of: find.byKey(
                const Key('assessProficient_rider.mounted.trot_Introductory'),
              ),
              matching: find.byIcon(Icons.check_circle_rounded),
            ),
            findsOneWidget,
          );

          // Verify coral self-assessed Proficient remains distinct (no gold halo
          // or gold gradient) and has no VerifiedByBadge.
          final trotIntroBox = tester.widget<Container>(
            find.descendant(
              of: find.byKey(
                const Key('skillRowLevelPill_rider.mounted.trot_Introductory'),
              ),
              matching: find.byType(Container),
            ),
          );
          final trotIntroDec = trotIntroBox.decoration! as BoxDecoration;
          expect(trotIntroDec.boxShadow ?? const [], isEmpty);
          expect(trotIntroDec.gradient, isNull);
          expect(
            find.byKey(
              const Key('verifiedByBadge_rider.mounted.trot_Introductory'),
            ),
            findsNothing,
          );

          // Select Walk -> Instructor Verified uses enhanced prestige gold
          // gradient, prominent gold border, layered static halo, larger gold
          // icon, and high-contrast text in row pills, level tab, and badge.
          final walkCard = find.byKey(
            const Key('skillCard_rider.mounted.walk'),
          );
          await tester.ensureVisible(walkCard);
          await tester.pumpAndSettle();
          await tester.tap(walkCard);
          await tester.pumpAndSettle();

          final walkRowPillKey = find.byKey(
            const Key('skillRowLevelPill_rider.mounted.walk_Introductory'),
          );
          expect(walkRowPillKey, findsOneWidget);
          final walkPillBox = tester.widget<Container>(
            find.descendant(
              of: walkRowPillKey,
              matching: find.byType(Container),
            ),
          );
          final walkPillDec = walkPillBox.decoration! as BoxDecoration;
          expect(walkPillDec.gradient, isA<LinearGradient>());
          expect(walkPillDec.boxShadow, isNotNull);
          expect(walkPillDec.boxShadow, hasLength(2));
          expect(
            (walkPillDec.border as Border?)?.top.width,
            greaterThanOrEqualTo(1.4),
          );
          final walkPillIcon = tester.widget<Icon>(
            find.descendant(
              of: walkRowPillKey,
              matching: find.byIcon(Icons.verified),
            ),
          );
          expect(walkPillIcon.size, greaterThanOrEqualTo(14));
          // Gold channel: red and green well above blue on both Dark and Light.
          final iconColor = walkPillIcon.color!;
          expect(iconColor.r, greaterThan(iconColor.b));
          expect(iconColor.g, greaterThan(iconColor.b));

          final verifiedBadgeFinder = find.byKey(
            const Key('verifiedByBadge_rider.mounted.walk_Introductory'),
          );
          expect(verifiedBadgeFinder, findsOneWidget);
          expect(find.textContaining('Verified by Coach Sam'), findsOneWidget);
          final verifiedBadgeBox = tester.widget<Container>(
            find.descendant(
              of: verifiedBadgeFinder,
              matching: find.byType(Container),
            ),
          );
          final verifiedBadgeDec =
              verifiedBadgeBox.decoration! as BoxDecoration;
          expect(verifiedBadgeDec.gradient, isA<LinearGradient>());
          expect(verifiedBadgeDec.boxShadow, isNotNull);
          expect(verifiedBadgeDec.boxShadow, hasLength(2));
          expect(
            (verifiedBadgeDec.border as Border?)?.top.width,
            greaterThanOrEqualTo(1.6),
          );
          final verifiedBadgeIcon = tester.widget<Icon>(
            find.descendant(
              of: verifiedBadgeFinder,
              matching: find.byIcon(Icons.verified),
            ),
          );
          expect(verifiedBadgeIcon.size, greaterThanOrEqualTo(18));

          final walkLevelTab = find.byKey(
            const Key('levelTab_rider.mounted.walk_Introductory'),
          );
          expect(
            find.descendant(
              of: walkLevelTab,
              matching: find.byIcon(Icons.verified),
            ),
            findsOneWidget,
          );
          final walkLevelChip = tester.widget<ChoiceChip>(walkLevelTab);
          expect(walkLevelChip.side?.color, isNotNull);
          expect(walkLevelChip.side?.width, greaterThanOrEqualTo(1.8));
          final tabBorderColor = walkLevelChip.side!.color;
          expect(tabBorderColor.r, greaterThan(tabBorderColor.b));
        }

        // Update assessment on Trot Advanced -> Learning, confirm row pill
        // updates immediately, and confirm persistence across tree reload.
        final trotCardRetry = find.byKey(
          const Key('skillCard_rider.mounted.trot'),
        );
        await tester.ensureVisible(trotCardRetry);
        await tester.pumpAndSettle();
        await tester.tap(trotCardRetry);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('levelTab_rider.mounted.trot_Advanced')),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('assessLearning_rider.mounted.trot_Advanced')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('assessLearning_rider.mounted.trot_Advanced')),
        );
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byKey(
              const Key('skillRowLevelPill_rider.mounted.trot_Advanced'),
            ),
            matching: find.text('Adv · Learning'),
          ),
          findsOneWidget,
        );

        // Reload fresh SkillTreeV2View from same repo -> persistence check.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        await tester.pumpWidget(
          _wrapTree(appCubit: mockAppCubit, repo: repo, settings: settings),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('skillTreeV2Realm_Mounted')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(
            const Key(
              'skillFamilyHeader_rider.mounted.gaits_rhythm_transitions',
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(
              const Key('skillRowLevelPill_rider.mounted.trot_Advanced'),
            ),
            matching: find.text('Adv · Learning'),
          ),
          findsOneWidget,
        );

        // Switch to Horse -> Rider Trot/Walk statuses do not bleed over; only
        // Comet's In-Hand progress & verification appear.
        when(() => mockAppCubit.state).thenReturn(horseState);
        stateController.add(horseState);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('skillTreeV2Realm_In_Hand')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(
            const Key('skillFamilyHeader_horse.in_hand.leading_manners'),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(
              const Key(
                'skillRowLevelPill_horse.in_hand.standing_quietly_Introductory',
              ),
            ),
            matching: find.text('Intro · Verified'),
          ),
          findsOneWidget,
        );
        // Reset Trot Advanced back to null cleanly & verify no exceptions.
        when(() => mockAppCubit.state).thenReturn(riderState);
        stateController.add(riderState);
        await tester.pumpAndSettle();
        await store.setLevelProgress(
          subject: SkillSubject.rider,
          profileDocId: 'alex@example.com',
          skillId: 'rider.mounted.trot',
          level: DifficultyState.Advanced,
          state: null,
          actorUid: 'uid-alex',
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'supports keyboard focus order, descriptive Semantics, reduced motion, '
      'and responsive breakpoints without overflow from 320px to 1280px',
      (tester) async {
        final store = await _createMultiStateStore(
          families: allFamilies,
          skills: allSkills,
        );
        final repo = SkillTreeV2Repository(store: store);
        final mockAppCubit = _MockAppCubit();
        when(() => mockAppCubit.state).thenReturn(_buildAppState());

        final semanticsHandle = tester.ensureSemantics();
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.view.devicePixelRatio = 1;
        try {
          // Open Mounted -> Gaits -> Trot with reduced motion, then browse Other.
          tester.view.physicalSize = const Size(1280, 860);
          await tester.pumpWidget(
            _wrapTree(
              appCubit: mockAppCubit,
              repo: repo,
              settings: settings,
              themeOverride: _withScreenshotFonts(mainThemeDark),
              disableAnimations: true,
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('skillTreeV2Realm_Mounted')));
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(
              const Key(
                'skillFamilyHeader_rider.mounted.gaits_rhythm_transitions',
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(const Key('skillCard_rider.mounted.trot')),
          );
          await tester.pumpAndSettle();

          // Tap Theory & Knowledge with reduced motion -> immediate switch in
          // left pane without replacing the open Mounted skill.
          await tester.tap(find.byKey(const Key('skillTreeV2Realm_Other')));
          await tester.pump();
          expect(
            find.byKey(const Key('skillTreeV2ReturnToSkillCategory')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('skillDetailV2_rider.mounted.trot')),
            findsOneWidget,
          );

          // Return to Mounted and check Semantics order and level pill labels.
          await tester.tap(
            find.byKey(const Key('skillTreeV2ReturnToSkillCategory')),
          );
          await tester.pumpAndSettle();
          final pillIntroNode = tester.getSemantics(
            find.byKey(
              const Key('skillRowLevelPill_rider.mounted.trot_Introductory'),
            ),
          );
          expect(pillIntroNode.label, contains('Introductory: Proficient'));
          final pillIntNode = tester.getSemantics(
            find.byKey(
              const Key('skillRowLevelPill_rider.mounted.trot_Intermediate'),
            ),
          );
          expect(pillIntNode.label, contains('Intermediate: Learning'));
          final pillAdvNode = tester.getSemantics(
            find.byKey(
              const Key('skillRowLevelPill_rider.mounted.trot_Advanced'),
            ),
          );
          expect(pillAdvNode.label, contains('Advanced: Not Started'));
          final walkPillNode = tester.getSemantics(
            find.byKey(
              const Key('skillRowLevelPill_rider.mounted.walk_Introductory'),
            ),
          );
          expect(
            walkPillNode.label,
            contains('Introductory: Instructor Verified'),
          );

          // Keyboard traversal visits category cards in canonical left-to-right order.
          final husbandryFocusElement = tester.element(
            find
                .descendant(
                  of: find.byKey(const Key('skillTreeV2Realm_Husbandry')),
                  matching: find.byType(Row),
                )
                .first,
          );
          final husbandryFocus = Focus.of(husbandryFocusElement)
            ..requestFocus();
          await tester.pump();
          expect(husbandryFocus.hasPrimaryFocus, isTrue);
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          final inHandRect = tester.getRect(
            find.byKey(const Key('skillTreeV2Realm_In_Hand')),
          );
          expect(
            FocusManager.instance.primaryFocus?.rect.overlaps(inHandRect),
            isTrue,
          );

          // Theory & Knowledge follows Driving in the canonical order even
          // when another category is enlarged and painted last.
          final semanticsFinder = find.ancestor(
            of: find.byKey(const Key('skillTreeV2Realm_Other')),
            matching: find.byType(Semantics),
          );
          final hasOrdinalFour = tester
              .widgetList<Semantics>(semanticsFinder)
              .any(
                (s) =>
                    s.properties.sortKey is OrdinalSortKey &&
                    (s.properties.sortKey! as OrdinalSortKey).order == 4.0,
              );
          expect(hasOrdinalFour, isTrue);

          // 2) Sweep responsive widths for zero overflow with long label active.
          for (final size in const [
            Size(320, 700),
            Size(390, 844),
            Size(600, 820),
            Size(768, 1024),
            Size(1024, 860),
            Size(1280, 860),
          ]) {
            tester.view.physicalSize = size;
            await tester.pumpWidget(
              _wrapTree(
                appCubit: mockAppCubit,
                repo: repo,
                settings: settings,
                themeOverride: _withScreenshotFonts(mainThemeDark),
              ),
            );
            await tester.pumpAndSettle();
            final targetCard = find.byKey(const Key('skillTreeV2Realm_Other'));
            await tester.ensureVisible(targetCard);
            await tester.tap(targetCard);
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: 'Overflow or layout error at $size',
            );
          }
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets('captures before/after Skill Tree UX refinement screenshots when '
        'CAPTURE_UX_REFINEMENT_SCREENSHOTS=1', (tester) async {
      if (Platform.environment['CAPTURE_UX_REFINEMENT_SCREENSHOTS'] != '1') {
        return;
      }

      final phase = Platform.environment['CAPTURE_PHASE'] ?? 'after';
      final boundaryKey = GlobalKey();
      final mockAppCubit = _MockAppCubit();
      when(() => mockAppCubit.state).thenReturn(_buildAppState());

      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.devicePixelRatio = 1;

      Future<void> pumpScene({
        required Size size,
        required ThemeData theme,
        required SkillTreeV2Repository repo,
        String? initialSkillId,
        DifficultyState? initialLevel,
      }) async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: _wrapTree(
              appCubit: mockAppCubit,
              repo: repo,
              settings: settings,
              themeOverride: _withScreenshotFonts(theme),
              initialSkillId: initialSkillId,
              initialLevel: initialLevel,
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> expandGaitsAndSelectTrot({bool selectSkill = true}) async {
        final trotCard = find.byKey(const Key('skillCard_rider.mounted.trot'));
        if (trotCard.evaluate().isEmpty) {
          final header = find.byKey(
            const Key(
              'skillFamilyHeader_rider.mounted.gaits_rhythm_transitions',
            ),
          );
          await tester.ensureVisible(header);
          await tester.pumpAndSettle();
          await tester.tap(header);
          await tester.pumpAndSettle();
        }
        if (selectSkill) {
          await tester.ensureVisible(trotCard);
          await tester.pumpAndSettle();
          await tester.tap(trotCard);
          await tester.pumpAndSettle();
        }
      }

      Future<void> scrollToAssessmentControls() async {
        final target = find.byKey(
          const Key('assessLearning_rider.mounted.trot_Introductory'),
        );
        if (target.evaluate().isNotEmpty) {
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          return;
        }
        final intTarget = find.byKey(
          const Key('assessLearning_rider.mounted.trot_Intermediate'),
        );
        if (intTarget.evaluate().isNotEmpty) {
          await tester.ensureVisible(intTarget);
          await tester.pumpAndSettle();
          return;
        }
        final advTarget = find.byKey(
          const Key('assessLearning_rider.mounted.trot_Advanced'),
        );
        if (advTarget.evaluate().isNotEmpty) {
          await tester.ensureVisible(advTarget);
          await tester.pumpAndSettle();
        }
      }

      final store = await _createMultiStateStore(
        families: allFamilies,
        skills: allSkills,
      );
      final repo = SkillTreeV2Repository(store: store);

      if (phase == 'before') {
        await pumpScene(
          size: const Size(1280, 860),
          theme: mainThemeDark,
          repo: repo,
          initialSkillId: 'rider.mounted.trot',
        );
        await expandGaitsAndSelectTrot();
        await captureBoundaryArtifact(
          tester,
          find.byKey(boundaryKey),
          'ux_before_desktop_mounted_dark.png',
          pixelRatio: 1.5,
        );

        await scrollToAssessmentControls();
        await captureBoundaryArtifact(
          tester,
          find.byKey(boundaryKey),
          'ux_before_detail_assessments_dark.png',
          pixelRatio: 1.5,
        );

        await pumpScene(
          size: const Size(768, 1024),
          theme: mainThemeDark,
          repo: repo,
          initialSkillId: 'rider.mounted.trot',
        );
        await captureBoundaryArtifact(
          tester,
          find.byKey(boundaryKey),
          'ux_before_tablet_mounted_dark.png',
          pixelRatio: 1.5,
        );
        return;
      }

      // After phase: desktop category ribbon (Dark), light desktop, tablet
      // (showing the category ribbon + 2-column family grid), mobile, and all
      // 3 assessment states across different difficulty levels.
      await pumpScene(
        size: const Size(1280, 860),
        theme: mainThemeDark,
        repo: repo,
      );
      await tester.tap(find.byKey(const Key('skillTreeV2Realm_Husbandry')));
      await tester.pumpAndSettle();
      await captureBoundaryArtifact(
        tester,
        find.byKey(boundaryKey),
        'ux_after_desktop_husbandry_dark.png',
        pixelRatio: 1.5,
      );

      await tester.tap(find.byKey(const Key('skillTreeV2Realm_In_Hand')));
      await tester.pumpAndSettle();
      await captureBoundaryArtifact(
        tester,
        find.byKey(boundaryKey),
        'ux_after_desktop_in_hand_dark.png',
        pixelRatio: 1.5,
      );

      await tester.tap(find.byKey(const Key('skillTreeV2Realm_Mounted')));
      await tester.pumpAndSettle();
      await expandGaitsAndSelectTrot();
      await captureBoundaryArtifact(
        tester,
        find.byKey(boundaryKey),
        'ux_after_desktop_mounted_dark.png',
        pixelRatio: 1.5,
      );

      await tester.tap(find.byKey(const Key('skillTreeV2Realm_Other')));
      await tester.pumpAndSettle();
      await captureBoundaryArtifact(
        tester,
        find.byKey(boundaryKey),
        'ux_after_desktop_theory_dark.png',
        pixelRatio: 1.5,
      );

      await pumpScene(
        size: const Size(1280, 860),
        theme: mainThemeLight,
        repo: repo,
        initialSkillId: 'rider.mounted.trot',
      );
      await expandGaitsAndSelectTrot();
      await captureBoundaryArtifact(
        tester,
        find.byKey(boundaryKey),
        'ux_after_desktop_mounted_light.png',
        pixelRatio: 1.5,
      );

      await pumpScene(
        size: const Size(768, 1024),
        theme: mainThemeDark,
        repo: repo,
      );
      await tester.tap(find.byKey(const Key('skillTreeV2Realm_Mounted')));
      await tester.pumpAndSettle();
      await expandGaitsAndSelectTrot(selectSkill: false);
      await captureBoundaryArtifact(
        tester,
        find.byKey(boundaryKey),
        'ux_after_tablet_mounted_dark.png',
        pixelRatio: 1.5,
      );

      await pumpScene(
        size: const Size(390, 844),
        theme: mainThemeDark,
        repo: repo,
      );
      await tester.tap(find.byKey(const Key('skillTreeV2Realm_Mounted')));
      await tester.pumpAndSettle();
      await expandGaitsAndSelectTrot(selectSkill: false);
      await tester.ensureVisible(
        find.byKey(const Key('skillTreeV2Realm_Mounted')),
      );
      await tester.pumpAndSettle();
      await captureBoundaryArtifact(
        tester,
        find.byKey(boundaryKey),
        'ux_after_mobile_mounted_dark.png',
        pixelRatio: 1.5,
      );

      // Assessment states across different difficulty levels on rider.mounted.trot
      await pumpScene(
        size: const Size(1280, 860),
        theme: mainThemeDark,
        repo: repo,
        initialSkillId: 'rider.mounted.trot',
        initialLevel: DifficultyState.Advanced,
      );
      await expandGaitsAndSelectTrot();
      await tester.tap(
        find.byKey(const Key('levelTab_rider.mounted.trot_Advanced')),
      );
      await tester.pumpAndSettle();
      await scrollToAssessmentControls();
      await captureBoundaryArtifact(
        tester,
        find.byKey(boundaryKey),
        'ux_after_assess_not_started_dark.png',
        pixelRatio: 1.5,
      );

      await tester.ensureVisible(
        find.byKey(const Key('levelTab_rider.mounted.trot_Intermediate')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('levelTab_rider.mounted.trot_Intermediate')),
      );
      await tester.pumpAndSettle();
      await scrollToAssessmentControls();
      await captureBoundaryArtifact(
        tester,
        find.byKey(boundaryKey),
        'ux_after_assess_learning_dark.png',
        pixelRatio: 1.5,
      );

      await tester.ensureVisible(
        find.byKey(const Key('levelTab_rider.mounted.trot_Introductory')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('levelTab_rider.mounted.trot_Introductory')),
      );
      await tester.pumpAndSettle();
      await scrollToAssessmentControls();
      await captureBoundaryArtifact(
        tester,
        find.byKey(boundaryKey),
        'ux_after_assess_proficient_dark.png',
        pixelRatio: 1.5,
      );

      await pumpScene(
        size: const Size(1280, 860),
        theme: mainThemeLight,
        repo: repo,
        initialSkillId: 'rider.mounted.trot',
        initialLevel: DifficultyState.Introductory,
      );
      await expandGaitsAndSelectTrot();
      await scrollToAssessmentControls();
      await captureBoundaryArtifact(
        tester,
        find.byKey(boundaryKey),
        'ux_after_assess_proficient_light.png',
        pixelRatio: 1.5,
      );

      // Instructor Verified champagne-gold showcase (Dark & Light) on
      // rider.mounted.walk (Verified) alongside Trot (Proficient + Learning)
      // and Canter (Learning).
      await pumpScene(
        size: const Size(1280, 860),
        theme: mainThemeDark,
        repo: repo,
        initialSkillId: 'rider.mounted.walk',
        initialLevel: DifficultyState.Introductory,
      );
      await captureBoundaryArtifact(
        tester,
        find.byKey(boundaryKey),
        'ux_after_verified_gold_dark.png',
        pixelRatio: 1.5,
      );

      await pumpScene(
        size: const Size(1280, 860),
        theme: mainThemeLight,
        repo: repo,
        initialSkillId: 'rider.mounted.walk',
        initialLevel: DifficultyState.Introductory,
      );
      await captureBoundaryArtifact(
        tester,
        find.byKey(boundaryKey),
        'ux_after_verified_gold_light.png',
        pixelRatio: 1.5,
      );
    });
  });
}
