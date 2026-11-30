import 'package:authentication_repository/authentication_repository.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/CommonWidgets/driving_icon.dart';
import 'package:horseandriderscompanion/CommonWidgets/profile_skills.dart';
import 'package:horseandriderscompanion/CommonWidgets/resource_icon.dart';
import 'package:horseandriderscompanion/CommonWidgets/skill_level_card.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_skill_catalog.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/curriculum_draft_dialogs.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_category_illustration.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/skill_family_icon.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/suggest_improvement_dialog.dart';
import 'package:horseandriderscompanion/horse_and_rider_icons.dart';
import 'package:mocktail/mocktail.dart';

class _MockAppCubit extends MockCubit<AppState> implements AppCubit {}

void main() {
  for (final subject in SkillSubject.values) {
    testWidgets(
      'New ${subject.name} Driving family keeps its category and ID',
      (tester) async {
        SkillFamily? created;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    created = await showDialog<SkillFamily>(
                      context: context,
                      builder: (_) => EditSkillFamilyDialog(
                        defaultSubject: subject,
                        defaultRealm: SkillCategory.Driving,
                        existingFamilyIds: const {},
                      ),
                    );
                  },
                  child: const Text('Add driving family'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Add driving family'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Family Name *'),
          'Driving Control & Coordination',
        );
        await tester.tap(find.text('Add Family'));
        await tester.pumpAndSettle();
        expect(created, isNotNull);
        expect(created!.subject, subject);
        expect(created!.realm, SkillCategory.Driving);
        expect(
          created!.id,
          '${subject.name}.driving.driving_control_coordination',
        );
        expect(created!.toMap()['realm'], 'Driving');
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '${subject.name} Driving suggestions submit exact wire context',
      (tester) async {
        final app = _MockAppCubit();
        when(() => app.state).thenReturn(
          const AppState.authenticated(
            User(
              id: 'person',
              name: 'Person',
              email: 'person@example.com',
              emailVerified: true,
            ),
          ).copyWith(isGuest: false),
        );
        final repository = SkillTreeSuggestionsRepository(
          store: InMemorySkillTreeSuggestionsStore(
            actorUid: 'person',
            actorEmail: 'person@example.com',
            actorName: 'Person',
          ),
        );
        await tester.pumpWidget(
          BlocProvider<AppCubit>.value(
            value: app,
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => showSuggestImprovementDialog(
                      context,
                      subject: subject,
                      realm: SkillCategory.Driving,
                      familyId: '${subject.name}.driving.control_coordination',
                      repository: repository,
                    ),
                    child: const Text('Suggest'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Suggest'));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(Chip, 'Driving'), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('suggestionTitleField')),
          'Clarify driving preparation',
        );
        await tester.enterText(
          find.byKey(const Key('suggestionDescriptionField')),
          'Explain the driving helper communication before moving off.',
        );
        await tester.tap(find.byKey(const Key('suggestionSubmitButton')));
        await tester.pumpAndSettle();
        final submitted = await repository.fetchMySuggestions(
          submitterUid: 'person',
        );
        expect(submitted.single.subject, subject.name);
        expect(submitted.single.realm, 'Driving');
        expect(
          submitted.single.familyId,
          '${subject.name}.driving.control_coordination',
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('Driving categories share harness-and-vehicle artwork', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Row(
          children: [
            for (final subject in SkillSubject.values)
              SkillCategoryIllustration(
                subject: subject,
                realm: SkillCategory.Driving,
                color: Colors.teal,
                width: 64,
                height: 48,
              ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final pictures = tester.widgetList<SvgPicture>(find.byType(SvgPicture));
    expect(pictures, hasLength(2));
    for (final picture in pictures) {
      expect(
        (picture.bytesLoader as SvgAssetLoader).assetName,
        DrivingIcon.assetPath,
      );
      expect(
        picture.colorFilter,
        const ColorFilter.mode(Colors.teal, BlendMode.srcIn),
      );
    }
    expect(find.byIcon(HorseAndRiderIcons.horseIcon), findsNothing);
    expect(find.byIcon(Icons.pets_outlined), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Compact Driving surfaces use vehicle art at icon-theme size', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: IconTheme(
            data: const IconThemeData(size: 30, color: Colors.teal),
            child: Column(
              children: [
                const ResourceIcon(
                  category: SkillCategory.Driving,
                  difficulty: DifficultyState.Introductory,
                ),
                SkillLevelCard(
                  onTap: null,
                  category: SkillCategory.Driving,
                  difficulty: DifficultyState.Intermediate,
                  skillLevel: SkillLevel(
                    skillId: 'rider.driving.walk',
                    skillName: 'Walk',
                    lastEditBy: null,
                    lastEditDate: null,
                  ),
                ),
                const DrivingIcon(size: 20),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final pictures = tester
        .widgetList<SvgPicture>(find.byType(SvgPicture))
        .toList();
    expect(pictures, hasLength(3));
    expect(pictures.map((picture) => picture.width), [30, 30, 20]);
    expect(pictures.map((picture) => picture.colorFilter), const [
      ColorFilter.mode(Colors.green, BlendMode.srcIn),
      ColorFilter.mode(Colors.yellow, BlendMode.srcIn),
      ColorFilter.mode(Colors.teal, BlendMode.srcIn),
    ]);
    expect(find.byIcon(HorseAndRiderIcons.horseIcon), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Driving families and custom fallback use vehicle artwork', (
    tester,
  ) async {
    final expectedAssets = {
      for (final subject in SkillSubject.values) ...{
        '${subject.name}.driving.harness_vehicle_preparation':
            SkillFamilyIconAssets.drivingHarnessVehicle,
        '${subject.name}.driving.control_coordination':
            SkillFamilyIconAssets.drivingControl,
        '${subject.name}.driving.terrain_outings':
            SkillFamilyIconAssets.drivingTerrain,
      },
    };
    await tester.pumpWidget(
      MaterialApp(
        home: Row(
          children: [
            for (final id in [...expectedAssets.keys, 'rider.driving.custom'])
              SkillFamilyIcon(
                familyId: id,
                fallbackRealm: SkillCategory.Driving,
                colorOverride: Colors.teal,
              ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final entry in expectedAssets.entries) {
      expect(SkillFamilyIconAssets.assetForFamily(entry.key), entry.value);
    }
    final pictures = tester.widgetList<SvgPicture>(find.byType(SvgPicture));
    expect(
      pictures.map(
        (picture) => (picture.bytesLoader as SvgAssetLoader).assetName,
      ),
      [...expectedAssets.values, DrivingIcon.assetPath],
    );
    expect(
      pictures.map((picture) => picture.colorFilter),
      everyElement(const ColorFilter.mode(Colors.teal, BlendMode.srcIn)),
    );
    expect(find.byIcon(HorseAndRiderIcons.horseIcon), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final subject in SkillSubject.values) {
    testWidgets('${subject.name} profile Driving rows use vehicle artwork', (
      tester,
    ) async {
      final store = (await tester.runAsync(
        () => const AssetCurriculumV2Loader().loadInMemoryStore(),
      ))!;
      final repository = SkillTreeV2Repository(store: store);
      final id = '${subject.name}.driving.walk';
      await repository.setLevelProgress(
        subject: subject,
        profileDocId: 'profile',
        skillId: id,
        level: DifficultyState.Introductory,
        state: LevelState.LEARNING,
        actorUid: 'person',
      );
      final app = _MockAppCubit();
      when(() => app.state).thenReturn(const AppState.unauthenticated());
      await tester.pumpWidget(
        BlocProvider<AppCubit>.value(
          value: app,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ProfileSkills(
                  skillLevels: null,
                  subject: subject,
                  profileDocId: 'profile',
                  repository: repository,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final row = find.byKey(Key('profileSkillV2_${id}_Introductory'));
      expect(row, findsOneWidget);
      expect(
        find.descendant(of: row, matching: find.byType(DrivingIcon)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: row,
          matching: find.byIcon(HorseAndRiderIcons.horseIcon),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Legacy profile Driving rows also use vehicle artwork', (
    tester,
  ) async {
    final skills = (await tester.runAsync(
      () => const AssetCurriculumV2Loader().loadSkills(),
    ))!;
    final skill = ResourceSkillCatalog.toLegacyCompatibleSkill(
      skills.singleWhere((skill) => skill.id == 'rider.driving.walk'),
    );
    final app = _MockAppCubit();
    when(
      () => app.state,
    ).thenReturn(const AppState.unauthenticated().copyWith(allSkills: [skill]));
    await tester.pumpWidget(
      BlocProvider<AppCubit>.value(
        value: app,
        child: MaterialApp(
          home: Scaffold(
            body: ProfileSkills(
              subject: SkillSubject.rider,
              skillLevels: [
                SkillLevel(
                  skillId: skill.id,
                  skillName: skill.skillName,
                  lastEditBy: null,
                  lastEditDate: null,
                  levelState: LevelState.LEARNING,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DrivingIcon), findsOneWidget);
    expect(find.byIcon(HorseAndRiderIcons.horseIcon), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
