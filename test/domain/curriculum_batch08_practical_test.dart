import 'dart:convert';
import 'dart:io';

import 'package:database_repository/database_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/cubit/skill_tree_v2_state.dart';

const _entries = {
  'rider.mounted.sidepass': (
    name: 'Sidepass',
    family: 'rider.mounted.lateral_movements',
    intermediateVersion: 2,
  ),
  'horse.mounted.sidepass': (
    name: 'Sidepass',
    family: 'horse.mounted.lateral_movements',
    intermediateVersion: 2,
  ),
  'rider.mounted.half_halt': (
    name: 'Half-Halt',
    family: 'rider.mounted.gaits_rhythm_transitions',
    intermediateVersion: 3,
  ),
  'rider.in_hand.trailer_loading': (
    name: 'Trailer Loading',
    family: 'rider.in_hand.obstacles_outings_travel',
    intermediateVersion: 3,
  ),
};

void main() {
  late List<CurriculumSkill> skills;
  late Map<String, CurriculumSkill> byId;

  setUpAll(() {
    skills = [
      for (final path in AssetCurriculumV2Loader.skillAssetPaths)
        for (final raw in jsonDecode(File(path).readAsStringSync()) as List)
          CurriculumSkill.fromMap(Map<String, dynamic>.from(raw as Map)),
    ];
    byId = {for (final skill in skills) skill.id: skill};
  });

  SkillTreeV2State selected(String id, DifficultyState level) {
    final skill = byId[id]!;
    return SkillTreeV2State(
      skills: skills,
      subject: skill.subject,
      realm: skill.realm,
      selectedSkillId: id,
      selectedLevel: level,
    );
  }

  String teaching(CurriculumSkill skill, DifficultyState level) {
    final definition = skill.levelDefinition(level)!;
    return [
      definition.overview,
      definition.proficient,
      for (final component in definition.components) ...[
        component.title,
        component.description,
      ],
    ].join(' ').toLowerCase();
  }

  test('entry levels retain canonical identities and published versions', () {
    for (final entry in _entries.entries) {
      final skill = byId[entry.key]!;
      expect(skill.name, entry.value.name);
      expect(skill.familyId, entry.value.family);
      expect(skill.status, CurriculumSkillStatus.active);
      expect(skill.availableLevels, [
        DifficultyState.Introductory,
        DifficultyState.Intermediate,
      ]);
      expect(
        skill.levelDefinition(DifficultyState.Introductory)!.standardVersion,
        1,
      );
      expect(
        skill.levelDefinition(DifficultyState.Intermediate)!.standardVersion,
        entry.value.intermediateVersion,
      );
    }
    expect(byId.containsKey('horse.mounted.half_halt'), isFalse);
  });

  test(
    'each difficulty opens within the correct existing Subject and Category',
    () {
      for (final id in _entries.keys) {
        for (final level in [
          DifficultyState.Introductory,
          DifficultyState.Intermediate,
        ]) {
          final state = selected(id, level);
          expect(state.selectedSkill!.id, id);
          expect(state.effectiveSelectedLevel, level);
          expect(state.selectedSkill!.subject, byId[id]!.subject);
          expect(state.selectedSkill!.realm, byId[id]!.realm);
        }
      }
      expect(
        byId['rider.in_hand.trailer_loading']!.realm,
        SkillCategory.In_Hand,
      );
      expect(byId['rider.mounted.sidepass']!.realm, SkillCategory.Mounted);
      expect(byId['horse.mounted.sidepass']!.subject, SkillSubject.horse);
    },
  );

  test(
    'Sidepass entry assesses a whole-body response and forward recovery',
    () {
      for (final subject in ['rider', 'horse']) {
        final skill = byId['$subject.mounted.sidepass']!;
        final entry = teaching(skill, DifficultyState.Introductory);
        expect(entry, contains('whole-body sideways'));
        expect(entry, contains('shoulders and hindquarters'));
        expect(entry, contains('forward walk'));
        expect(entry, contains('coordination'));
        expect(
          skill.levelDefinition(DifficultyState.Intermediate)!.proficient,
          contains('both directions'),
          reason: 'Reliable parallel travel remains the published higher task.',
        );
      }
      expect(
        byId['rider.mounted.sidepass']!
            .levelDefinition(DifficultyState.Introductory)!
            .proficient,
        isNot(
          byId['horse.mounted.sidepass']!
              .levelDefinition(DifficultyState.Introductory)!
              .proficient,
        ),
        reason:
            'Rider coordination and Horse responsiveness remain independent.',
      );
    },
  );

  test('Half-Halt entry isolates gather and release while walk continues', () {
    final skill = byId['rider.mounted.half_halt']!;
    final entry = teaching(skill, DifficultyState.Introductory);
    expect(entry, contains('straight walk'));
    expect(entry, contains('release'));
    expect(entry, contains('forward rhythm'));
    expect(entry, contains('contact'));
    expect(entry, contains('drape'));
    final intermediate = skill.levelDefinition(DifficultyState.Intermediate)!;
    expect(intermediate.proficient, contains('before turns and transitions'));
    expect(intermediate.standardVersion, 3);
  });

  test(
    'Trailer entry keeps vehicle checks and securing with a competent helper',
    () {
      final skill = byId['rider.in_hand.trailer_loading']!;
      final entry = teaching(skill, DifficultyState.Introductory);
      expect(entry, contains('experienced horse'));
      expect(entry, contains('open parked'));
      expect(entry, contains('competent helper completes all vehicle'));
      expect(entry, contains('responsible for securing and unsecuring'));
      expect(entry, contains('does not establish independent transport'));
      final intermediate = teaching(skill, DifficultyState.Intermediate);
      expect(intermediate, contains('actual trailer and restraint system'));
      expect(intermediate, contains('manufacturer'));
      expect(intermediate, contains('prevents backing against a tie'));
    },
  );

  test('new practice occupies one slot and covers the added level', () {
    for (final id in _entries.keys) {
      final skill = byId[id]!;
      final exercises = skill.learningGuide!.exercises;
      expect(exercises, hasLength(3));
      expect(exercises.last.focusLevel, DifficultyState.Introductory);
      expect(
        exercises.map((exercise) => exercise.focusLevel).toSet(),
        skill.availableLevels.toSet(),
      );
      expect(
        exercises
            .take(2)
            .every(
              (exercise) => exercise.focusLevel == DifficultyState.Intermediate,
            ),
        isTrue,
      );
    }
  });

  test(
    'new teaching queries find the parent skills without changing titles',
    () {
      const queries = {
        'rider.mounted.sidepass': 'whole body',
        'horse.mounted.sidepass': 'move both ends',
        'rider.mounted.half_halt': 'momentary gather',
        'rider.in_hand.trailer_loading': 'open entry',
      };
      for (final entry in queries.entries) {
        final skill = byId[entry.key]!;
        final results = SkillTreeV2State(
          skills: skills,
          subject: skill.subject,
          searchQuery: entry.value,
        ).visibleSkills;
        expect(
          results.map((result) => result.id),
          contains(entry.key),
          reason: 'The component query must find its canonical parent skill.',
        );
        final found = results.singleWhere((result) => result.id == entry.key);
        expect(found.name, _entries[entry.key]!.name);
        expect(found.subject, skill.subject);
        expect(found.realm, skill.realm);
        expect(
          results.every((result) => result.subject == skill.subject),
          isTrue,
        );
      }
    },
  );
}
