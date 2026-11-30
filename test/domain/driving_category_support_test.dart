import 'dart:convert';

import 'package:database_repository/database_repository.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/firebase_dictionary_store.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/cubit/create_resource_dialog_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resource_skill_catalog.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/cubit/skill_tree_v2_cubit.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_helpers.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/curriculum_export_dialog.dart';
import 'package:mocktail/mocktail.dart';

class _MockResources extends Mock implements ResourcesRepository {}

CurriculumSkill _walk(SkillSubject subject, SkillCategory realm) {
  final category = realm == SkillCategory.Driving ? 'driving' : 'mounted';
  return CurriculumSkill(
    id: '${subject.name}.$category.walk',
    subject: subject,
    realm: realm,
    familyId: '${subject.name}.$category.control',
    name: 'Walk',
    aliases: const ['Walking forward'],
    summary: 'Calm, regular walking in the stated working context.',
    purpose: 'Develops balanced communication.',
    availableLevels: const [DifficultyState.Introductory],
    levels: const {
      DifficultyState.Introductory: SkillLevelDefinition(
        overview: 'Walking calmly with appropriate preparation.',
        learning: 'Needs occasional guidance.',
        proficient: 'Demonstrates calm, regular walking.',
      ),
    },
  );
}

SkillFamily _family(CurriculumSkill skill) => SkillFamily(
  id: skill.familyId,
  subject: skill.subject,
  realm: skill.realm,
  name: 'Control & Coordination',
  description: 'Communication and balanced movement in this context.',
);

class _FixtureBundle extends CachingAssetBundle {
  _FixtureBundle(this.skills);

  final List<CurriculumSkill> skills;
  final requested = <String>[];

  @override
  Future<ByteData> load(String key) async {
    requested.add(key);
    final Object payload;
    if (key == AssetCurriculumV2Loader.familiesAssetPath) {
      payload = skills.map(_family).map((family) => family.toMap()).toList();
    } else if (key.endsWith('skills_rider_driving.json')) {
      payload = skills
          .where((skill) => skill.subject == SkillSubject.rider)
          .map((skill) => skill.toMap())
          .toList();
    } else if (key.endsWith('skills_horse_driving.json')) {
      payload = skills
          .where((skill) => skill.subject == SkillSubject.horse)
          .map((skill) => skill.toMap())
          .toList();
    } else {
      payload = const <Object>[];
    }
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(payload)));
    return ByteData.sublistView(bytes);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final driving = [
    for (final subject in SkillSubject.values)
      _walk(subject, SkillCategory.Driving),
  ];
  final skills = [
    ...driving,
    for (final subject in SkillSubject.values)
      _walk(subject, SkillCategory.Mounted),
  ];

  test('Driving round-trips separately for both subjects and legacy views', () {
    expect(Skill.categoryToString(SkillCategory.Driving), 'Driving');
    expect(parseSkillRealm('Driving'), SkillCategory.Driving);
    expect(realmDisplayLabel(SkillCategory.Driving), 'Driving');
    for (final skill in driving) {
      final restored = CurriculumSkill.fromMap(skill.toMap());
      final family = SkillFamily.fromMap(_family(skill).toMap());
      expect(restored.realm, SkillCategory.Driving);
      expect(restored.subject, skill.subject);
      expect(restored.id, skill.id);
      expect(restored.name, 'Walk');
      expect(family.realm, SkillCategory.Driving);
      expect(family.subject, skill.subject);
      final legacyView = ResourceSkillCatalog.toLegacyCompatibleSkill(restored);
      expect(Skill.fromMap(legacyView.toMap()).category, SkillCategory.Driving);
      expect(realmsForSubject(skill.subject), contains(SkillCategory.Driving));
    }
    // Existing wire values retain their original interpretation.
    for (final value in ['Husbandry', 'In_Hand', 'Mounted', 'Other']) {
      expect(Skill.categoryToString(parseSkillRealm(value)), value);
    }
  });

  test('Driving imports and exports without merging equivalent titles', () {
    final exported = buildCanonicalCurriculumExportJson(
      families: skills.map(_family).toList(),
      skills: skills,
    );
    final imported = parseAndValidateCurriculumImportJson(exported);
    expect(imported.errors, isEmpty);
    expect(imported.isValid, isTrue);
    expect(imported.skills!.map((skill) => skill.id).toSet(), hasLength(4));
    expect(
      imported.skills!.where((skill) => skill.realm == SkillCategory.Driving),
      hasLength(2),
    );
    expect(imported.skills!.every((skill) => skill.name == 'Walk'), isTrue);
    expect(
      buildCanonicalCurriculumExportJson(
        families: imported.families!,
        skills: imported.skills!,
      ),
      exported,
    );
  });

  test('Driving import retains subject and family realm validation', () {
    final payload =
        jsonDecode(
              buildCanonicalCurriculumExportJson(
                families: driving.map(_family).toList(),
                skills: driving,
              ),
            )
            as Map<String, dynamic>;
    final rawSkills = payload['skills'] as List<dynamic>;
    final riderSkill = rawSkills.cast<Map<String, dynamic>>().singleWhere(
      (skill) => skill['id'] == driving.first.id,
    );
    riderSkill['familyId'] = driving.last.familyId;
    expect(
      parseAndValidateCurriculumImportJson(jsonEncode(payload)).errors,
      isNotEmpty,
    );
    riderSkill['familyId'] = driving.first.familyId;
    final families = payload['families'] as List<dynamic>;
    families.cast<Map<String, dynamic>>().singleWhere(
      (family) => family['id'] == driving.first.familyId,
    )['realm'] = 'Mounted';
    expect(
      parseAndValidateCurriculumImportJson(jsonEncode(payload)).errors,
      isNotEmpty,
    );
  });

  test(
    'bundled fallback and Dictionary labels load both Driving files',
    () async {
      final bundle = _FixtureBundle(driving);
      final loader = AssetCurriculumV2Loader(bundle: bundle);
      expect(
        (await loader.loadFamilies()).map((family) => family.realm),
        everyElement(SkillCategory.Driving),
      );
      expect(
        (await loader.loadSkills()).map((skill) => skill.id),
        unorderedEquals(driving.map((skill) => skill.id)),
      );
      expect(
        bundle.requested,
        contains('curriculum/v2/skills_rider_driving.json'),
      );
      expect(
        bundle.requested,
        contains('curriculum/v2/skills_horse_driving.json'),
      );
      final labels = await FirebaseDictionaryStore(
        bundle: bundle,
      ).loadSkillLabels();
      expect(labels['rider.driving.walk'], 'Rider · Driving · Walk');
      expect(labels['horse.driving.walk'], 'Horse · Driving · Walk');
    },
  );

  test(
    'Driving search and profile switches preserve separate progress',
    () async {
      final repository = SkillTreeV2Repository(
        store: InMemorySkillTreeV2Store(
          families: skills.map(_family).toList(),
          skills: skills,
        ),
      );
      for (final (subject, profileId, skillId, progress) in [
        (
          SkillSubject.rider,
          'person',
          'rider.driving.walk',
          LevelState.PROFICIENT,
        ),
        (
          SkillSubject.horse,
          'horse',
          'horse.driving.walk',
          LevelState.LEARNING,
        ),
      ]) {
        await repository.setLevelProgress(
          subject: subject,
          profileDocId: profileId,
          skillId: skillId,
          level: DifficultyState.Introductory,
          state: progress,
          actorUid: 'test-user',
        );
      }
      final cubit = SkillTreeV2Cubit(repository: repository);
      addTearDown(cubit.close);
      await cubit.initialize(profileDocId: 'person');
      cubit.selectRealm(SkillCategory.Driving);
      expect(cubit.state.visibleSkills.single.id, 'rider.driving.walk');
      cubit.setSearchQuery('walking forward');
      expect(
        cubit.state.visibleSkills.map((skill) => skill.id),
        unorderedEquals(['rider.driving.walk', 'rider.mounted.walk']),
      );
      cubit.selectSkill('rider.driving.walk');
      expect(cubit.state.realm, SkillCategory.Driving);
      expect(cubit.state.progressBySkillId.keys, ['rider.driving.walk']);

      await cubit.switchProfileContext(
        subject: SkillSubject.horse,
        profileDocId: null,
      );
      cubit.selectRealm(SkillCategory.Driving);
      expect(cubit.state.visibleSkills.single.id, 'horse.driving.walk');
      expect(cubit.state.loadedProfileKey, 'horse:none');
      expect(cubit.state.progressBySkillId, isEmpty);
      await cubit.syncProfile(
        subject: SkillSubject.horse,
        profileDocId: 'horse',
      );
      expect(cubit.state.progressBySkillId.keys, ['horse.driving.walk']);
      expect(
        cubit
            .state
            .progressBySkillId['horse.driving.walk']!
            .levels[DifficultyState.Introductory]!
            .state,
        LevelState.LEARNING,
      );
      await cubit.switchProfileContext(
        subject: SkillSubject.rider,
        profileDocId: 'person',
      );
      expect(cubit.state.progressBySkillId.keys, ['rider.driving.walk']);
      expect(
        cubit
            .state
            .progressBySkillId['rider.driving.walk']!
            .levels[DifficultyState.Introductory]!
            .state,
        LevelState.PROFICIENT,
      );
    },
  );

  test(
    'Resource Driving filter keeps independent Rider and Horse records',
    () async {
      final cubit = CreateResourceDialogCubit(
        isEdit: false,
        resource: null,
        skills: ResourceSkillCatalog.toSkillList(skills),
        usersProfile: null,
        resourcesRepository: _MockResources(),
      );
      addTearDown(cubit.close);
      cubit.categoryFilterChanged(CategoryFilter.Driving);
      expect(
        cubit.state.filteredSkills!.map((skill) => skill!.id),
        unorderedEquals(['rider.driving.walk', 'horse.driving.walk']),
      );
      cubit.skillSubjectFilterChanged(SkillSubject.horse);
      expect(cubit.state.filteredSkills!.single!.id, 'horse.driving.walk');
      cubit.searchSkills('Walk');
      expect(cubit.state.filteredSkills!.single!.id, 'horse.driving.walk');
    },
  );
}
