import 'dart:convert';
import 'dart:io';

import 'package:database_repository/database_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/cubit/skill_tree_v2_state.dart';

void main() {
  late List<CurriculumSkill> skills;
  late Map<String, CurriculumSkill> byId;

  setUpAll(() {
    skills = [
      for (final file in AssetCurriculumV2Loader.skillAssetPaths)
        for (final item in jsonDecode(File(file).readAsStringSync()) as List)
          CurriculumSkill.fromMap(Map<String, dynamic>.from(item as Map)),
    ];
    byId = {for (final skill in skills) skill.id: skill};
  });

  List<CurriculumSkill> search(String query, SkillSubject subject) =>
      SkillTreeV2State(
        skills: skills,
        subject: subject,
        realm: SkillCategory.Mounted,
        searchQuery: query,
      ).visibleSkills;

  test(
    'new capabilities share titles but retain independent subject records',
    () {
      const additions = {
        'ambling_gaits': 'Ambling Gaits',
        'jumping': 'Jumping',
      };
      for (final entry in additions.entries) {
        final rider = byId['rider.mounted.${entry.key}']!;
        final horse = byId['horse.mounted.${entry.key}']!;
        expect(rider.id, isNot(horse.id));
        for (final skill in [rider, horse]) {
          expect(skill.name, entry.value);
          expect(
            skill.subject,
            identical(skill, rider) ? SkillSubject.rider : SkillSubject.horse,
          );
          expect(skill.realm, SkillCategory.Mounted);
          expect(skill.status, CurriculumSkillStatus.active);
          expect(skill.legacyIds, isEmpty);
          expect(skill.availableLevels, [
            DifficultyState.Introductory,
            DifficultyState.Intermediate,
            if (entry.key == 'jumping') DifficultyState.Advanced,
          ]);
          for (final level in skill.availableLevels) {
            expect(skill.levels[level]!.standardVersion, 1);
          }
        }
      }
    },
  );

  test('ambling terminology finds each subject without crossing profiles', () {
    for (final subject in SkillSubject.values) {
      final id = '${subject.name}.mounted.ambling_gaits';
      for (final query in ['running walk', 'tolt', 'tölt']) {
        final results = search(query, subject);
        expect(results.map((skill) => skill.id), contains(id));
        expect(results.every((skill) => skill.subject == subject), isTrue);
        expect(
          results.singleWhere((skill) => skill.id == id).name,
          'Ambling Gaits',
        );
      }
    }
  });

  test(
    'fence and jumping searches retain canonical subject-specific records',
    () {
      for (final subject in SkillSubject.values) {
        final id = '${subject.name}.mounted.jumping';
        for (final query in ['over fences', 'show jumping']) {
          final results = search(query, subject);
          expect(results.map((skill) => skill.id), contains(id));
          expect(results.every((skill) => skill.subject == subject), isTrue);
          expect(
            results.singleWhere((skill) => skill.id == id).name,
            'Jumping',
          );
        }
      }
    },
  );

  test(
    'new skills use existing families and preserve terrain capabilities',
    () {
      for (final subject in SkillSubject.values) {
        final prefix = '${subject.name}.mounted';
        final ambling = byId['$prefix.ambling_gaits']!;
        final jumping = byId['$prefix.jumping']!;
        final terrain = byId['$prefix.terrain_obstacles']!;
        expect(ambling.familyId, '$prefix.gaits_rhythm_transitions');
        expect(jumping.familyId, '$prefix.terrain_obstacles');
        expect(terrain.familyId, jumping.familyId);
        expect(terrain.name, 'Terrain & Obstacle Negotiation');
        expect(terrain.status, CurriculumSkillStatus.active);
        expect(terrain.id, isNot(jumping.id));
      }
    },
  );

  test('Trot remains a distinct two-beat skill with no ambling aliases', () {
    for (final subject in SkillSubject.values) {
      final trot = byId['${subject.name}.mounted.trot']!;
      expect(trot.name, 'Trot');
      expect(trot.summary.toLowerCase(), contains('two-beat'));
      for (final query in ['ambling', 'running walk', 'tolt', 'tölt']) {
        expect(trot.matchesQuery(query), isFalse);
      }
    }
  });
}
