import 'dart:convert';
import 'dart:io';

import 'package:database_repository/database_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/cubit/skill_tree_v2_state.dart';

const _groupRidingId = 'rider.mounted.riding_with_others';

void main() {
  late List<CurriculumSkill> skills;
  late CurriculumSkill groupRiding;

  setUpAll(() {
    skills = [
      for (final path in AssetCurriculumV2Loader.skillAssetPaths)
        for (final raw in jsonDecode(File(path).readAsStringSync()) as List)
          CurriculumSkill.fromMap(Map<String, dynamic>.from(raw as Map)),
    ];
    groupRiding = skills.singleWhere((skill) => skill.id == _groupRidingId);
  });

  test(
    'leadership extends the existing Rider skill with one version1 level',
    () {
      expect(groupRiding.name, 'Riding with Others');
      expect(groupRiding.subject, SkillSubject.rider);
      expect(groupRiding.realm, SkillCategory.Mounted);
      expect(groupRiding.familyId, 'rider.mounted.steering_bend_direction');
      expect(groupRiding.status, CurriculumSkillStatus.active);
      expect(groupRiding.availableLevels, [
        DifficultyState.Introductory,
        DifficultyState.Intermediate,
        DifficultyState.Advanced,
      ]);
      for (final level in groupRiding.availableLevels) {
        expect(groupRiding.levelDefinition(level)!.standardVersion, 1);
      }
      expect(
        groupRiding.relatedSkills.where(
          (link) => link.relation == SkillRelationType.counterpart,
        ),
        isEmpty,
        reason: 'Human group leadership does not imply a Horse assessment.',
      );
    },
  );

  test(
    'leadership queries retain the canonical Rider identity and Category',
    () {
      for (final query in ['Group ride leadership', 'Leading a riding group']) {
        final state = SkillTreeV2State(skills: skills, searchQuery: query);
        final result = state.visibleSkills.single;
        expect(result.id, _groupRidingId);
        expect(result.name, 'Riding with Others');
        expect(result.realm, SkillCategory.Mounted);
        expect(
          state.copyWith(subject: SkillSubject.horse).visibleSkills,
          isEmpty,
        );
      }
    },
  );

  test(
    'participation and leadership levels remain independently selectable',
    () {
      for (final level in groupRiding.availableLevels) {
        final state = SkillTreeV2State(
          skills: skills,
          realm: SkillCategory.Mounted,
          selectedSkillId: _groupRidingId,
          selectedLevel: level,
        );
        expect(state.selectedSkill!.id, _groupRidingId);
        expect(state.effectiveSelectedLevel, level);
        expect(state.selectedSkill!.levelDefinition(level), isNotNull);
      }
    },
  );

  test(
    'third guide exercise covers leadership without replacing earlier work',
    () {
      final guide = groupRiding.learningGuide!;
      expect(guide.exercises, hasLength(3));
      expect(guide.exercises.map((exercise) => exercise.focusLevel), [
        DifficultyState.Introductory,
        DifficultyState.Intermediate,
        DifficultyState.Advanced,
      ]);
      expect(
        guide.exercises.map((exercise) => exercise.title).toSet(),
        hasLength(3),
      );
      final dictionary =
          jsonDecode(File('functions/dictionary_seed.json').readAsStringSync())
              as List<dynamic>;
      final publishedSlugs = {
        for (final raw in dictionary.cast<Map<String, dynamic>>())
          if (raw['status'] == 'published') raw['slug'] as String,
      };
      expect(guide.relatedDictionaryTerms.length, inInclusiveRange(1, 4));
      for (final slug in guide.relatedDictionaryTerms) {
        expect(publishedSlugs, contains(slug));
      }
    },
  );
}
