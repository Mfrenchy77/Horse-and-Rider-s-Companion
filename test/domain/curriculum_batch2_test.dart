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
        searchQuery: query,
      ).visibleSkills;

  test(
    'batch additions use existing families and independent learner records',
    () {
      const additions = {
        'mounted.half_pass': ('Half-Pass', 'mounted.lateral_movements'),
        'mounted.gallop': ('Gallop', 'mounted.gaits_rhythm_transitions'),
        'in_hand.leg_yield': ('Leg Yield', 'in_hand.ground_control_yielding'),
        'in_hand.shoulder_in': (
          'Shoulder-In',
          'in_hand.ground_control_yielding',
        ),
        'in_hand.travers': ('Haunches-In', 'in_hand.ground_control_yielding'),
        'in_hand.half_pass': ('Half-Pass', 'in_hand.ground_control_yielding'),
      };
      for (final subject in SkillSubject.values) {
        for (final entry in additions.entries) {
          final id = '${subject.name}.${entry.key}';
          final skill = byId[id]!;
          expect(skill.id, id);
          expect(skill.name, entry.value.$1);
          expect(skill.subject, subject);
          expect(
            skill.realm,
            entry.key.startsWith('in_hand.')
                ? SkillCategory.In_Hand
                : SkillCategory.Mounted,
          );
          expect(skill.familyId, '${subject.name}.${entry.value.$2}');
          expect(skill.status, CurriculumSkillStatus.active);
          expect(skill.legacyIds, isEmpty);
        }
      }
    },
  );

  test('Appuyer search finds canonical Half-Pass in the correct Subject', () {
    for (final subject in SkillSubject.values) {
      final id = '${subject.name}.mounted.half_pass';
      final results = search('Appuyer', subject);
      expect(results.map((skill) => skill.id), contains(id));
      expect(results.every((skill) => skill.subject == subject), isTrue);
      final halfPass = results.singleWhere((skill) => skill.id == id);
      expect(halfPass.name, 'Half-Pass');
      expect(halfPass.realm, SkillCategory.Mounted);
    }
  });

  test(
    'lateral search retains separate In-Hand and Mounted skill identities',
    () {
      for (final subject in SkillSubject.values) {
        for (final (slug, name) in [
          ('leg_yield', 'Leg Yield'),
          ('shoulder_in', 'Shoulder-In'),
          ('travers', 'Haunches-In'),
          ('half_pass', 'Half-Pass'),
        ]) {
          final results = search(name, subject);
          final contextIds = {
            '${subject.name}.in_hand.$slug',
            '${subject.name}.mounted.$slug',
          };
          expect(results.map((skill) => skill.id), containsAll(contextIds));
          expect(results.every((skill) => skill.subject == subject), isTrue);
          final records = results
              .where((skill) => contextIds.contains(skill.id))
              .toList();
          expect(records.map((skill) => skill.name).toSet(), {name});
          expect(records.map((skill) => skill.id).toSet(), hasLength(2));
          expect(records.map((skill) => skill.realm).toSet(), {
            SkillCategory.In_Hand,
            SkillCategory.Mounted,
          });
        }
      }
    },
  );

  test('Gallop discovery preserves the distinct Canter and Trot records', () {
    for (final subject in SkillSubject.values) {
      final prefix = '${subject.name}.mounted';
      final gallop = search(
        'gallop',
        subject,
      ).singleWhere((skill) => skill.id == '$prefix.gallop');
      final canter = byId['$prefix.canter']!;
      final trot = byId['$prefix.trot']!;
      expect(gallop.name, 'Gallop');
      expect(canter.name, 'Canter');
      expect(trot.name, 'Trot');
      expect({gallop.id, canter.id, trot.id}, hasLength(3));
      expect(gallop.subject, subject);
      expect(gallop.realm, SkillCategory.Mounted);
      expect(gallop.matchesQuery('hand gallop'), isFalse);
    }
  });
}
