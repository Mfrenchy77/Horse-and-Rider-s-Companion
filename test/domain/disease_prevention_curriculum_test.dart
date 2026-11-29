import 'dart:convert';
import 'dart:io';

import 'package:database_repository/database_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/cubit/skill_tree_v2_state.dart';

const _healthId = 'rider.husbandry.health_monitoring';
const _stableId = 'rider.husbandry.stable_care';
const _canonicalNames = {
  _healthId: 'Health Monitoring',
  _stableId: 'Stable Care',
};

void main() {
  late List<CurriculumSkill> skills;

  setUpAll(() {
    skills = [
      for (final file in AssetCurriculumV2Loader.skillAssetPaths)
        for (final item in jsonDecode(File(file).readAsStringSync()) as List)
          CurriculumSkill.fromMap(Map<String, dynamic>.from(item as Map)),
    ];
  });

  List<CurriculumSkill> search(
    String query, {
    SkillSubject subject = SkillSubject.rider,
  }) => SkillTreeV2State(
    skills: skills,
    subject: subject,
    realm: SkillCategory.Mounted,
    searchQuery: query,
  ).visibleSkills;

  test('disease prevention searches find existing Husbandry capabilities', () {
    for (final query in ['BIOSECURITY', 'preventing disease spread']) {
      final results = search(query);
      expect(
        results.map((skill) => skill.id),
        containsAll(_canonicalNames.keys),
      );
      for (final entry in _canonicalNames.entries) {
        final skill = results.singleWhere((skill) => skill.id == entry.key);
        expect(skill.name, entry.value);
        expect(skill.subject, SkillSubject.rider);
        expect(skill.realm, SkillCategory.Husbandry);
        expect(skill.status, CurriculumSkillStatus.active);
      }
    }
  });

  test(
    'reporting illness and equipment hygiene lead to their parent skills',
    () {
      const teachingSearches = {
        'reporting illness': _healthId,
        'equipment hygiene': _stableId,
      };
      for (final entry in teachingSearches.entries) {
        final matches = search(entry.key);
        expect(
          matches.map((skill) => skill.id),
          contains(entry.value),
          reason: 'Find the existing capability through the teaching topic.',
        );
        final skill = matches.singleWhere((skill) => skill.id == entry.value);
        expect(skill.name, _canonicalNames[entry.value]);
        expect(skill.hasLevel(DifficultyState.Introductory), isTrue);
      }
    },
  );

  test('Rider care searches never become Horse assessment records', () {
    for (final query in [
      'biosecurity',
      'preventing disease spread',
      'reporting illness',
      'equipment hygiene',
    ]) {
      final results = search(query, subject: SkillSubject.horse);
      expect(
        results.any((skill) => _canonicalNames.containsKey(skill.id)),
        isFalse,
      );
      expect(
        results.every((skill) => skill.subject == SkillSubject.horse),
        isTrue,
      );
    }
  });
}
