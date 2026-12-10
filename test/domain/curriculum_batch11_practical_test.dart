import 'dart:convert';
import 'dart:io';

import 'package:database_repository/database_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/cubit/skill_tree_v2_state.dart';

const _drivingId = 'rider.driving.driving_with_others';
const _movementFamilies = {
  'haunches_out': 'lateral_movements',
  'rollback': 'pivots_body_control',
};

List<Map<String, dynamic>> _records(String path) =>
    (jsonDecode(File(path).readAsStringSync()) as List)
        .cast<Map<String, dynamic>>();

void main() {
  late List<CurriculumSkill> skills;
  late Map<String, CurriculumSkill> byId;
  late Set<String> publishedTerms;

  setUpAll(() {
    skills = [
      for (final path in AssetCurriculumV2Loader.skillAssetPaths)
        for (final raw in _records(path)) CurriculumSkill.fromMap(raw),
    ];
    byId = {for (final skill in skills) skill.id: skill};
    publishedTerms = {
      for (final entry in _records('functions/dictionary_seed.json'))
        if (entry['status'] == 'published') entry['slug'] as String,
    };
  });

  test('the Mounted aliases resolve to each subject’s own Advanced skill', () {
    for (final (key, name, alias) in [
      ('haunches_out', 'Haunches-Out', 'Renvers'),
      ('rollback', 'Rollback', 'Ranch rollback'),
    ]) {
      final rider = byId['rider.mounted.$key']!;
      final horse = byId['horse.mounted.$key']!;
      for (final (skill, counterpart) in [(rider, horse), (horse, rider)]) {
        final state = SkillTreeV2State(
          skills: skills,
          subject: skill.subject,
          searchQuery: alias,
        );
        expect(state.visibleSkills.single.id, skill.id);
        expect(skill.name, name);
        expect(skill.realm, SkillCategory.Mounted);
        expect(
          skill.familyId,
          '${skill.subject.name}.mounted.${_movementFamilies[key]}',
        );
        expect(skill.availableLevels, [DifficultyState.Advanced]);
        expect(
          skill.relatedSkills
              .where((link) => link.relation == SkillRelationType.counterpart)
              .single
              .skillId,
          counterpart.id,
        );
        expect(
          skill.levelDefinition(DifficultyState.Advanced)!.proficient,
          isNot(
            counterpart.levelDefinition(DifficultyState.Advanced)!.proficient,
          ),
        );
      }
    }
  });

  test('Driving with Others assesses coordination between drivers', () {
    final skill = byId[_drivingId]!;
    expect(skill.realm, SkillCategory.Driving);
    expect(skill.familyId, 'rider.driving.control_coordination');
    expect(skill.availableLevels, [DifficultyState.Intermediate]);
    expect(
      skill.relatedSkills.where(
        (link) => link.relation == SkillRelationType.counterpart,
      ),
      isEmpty,
    );
    final proficient = skill.levelDefinition(DifficultyState.Intermediate)!;
    expect(proficient.proficient, contains('another driver'));
    expect(proficient.proficient, contains('waits'));
  });

  test(
    'each new standard has focused practice and published glossary links',
    () {
      final ids = {
        for (final subject in SkillSubject.values)
          for (final key in _movementFamilies.keys)
            '${subject.name}.mounted.$key',
        _drivingId,
      };
      for (final id in ids) {
        final skill = byId[id]!;
        final level = skill.availableLevels.single;
        final definition = skill.levelDefinition(level)!;
        final guide = skill.learningGuide!;

        expect(definition.standardVersion, 1, reason: id);
        expect(definition.learning.trim(), isNotEmpty, reason: id);
        expect(definition.proficient.trim(), isNotEmpty, reason: id);
        expect(guide.exercises.length, inInclusiveRange(1, 3), reason: id);
        expect(
          guide.exercises.map((exercise) => exercise.focusLevel),
          everyElement(level),
        );
        expect(
          guide.relatedDictionaryTerms,
          everyElement(isIn(publishedTerms)),
        );
        expect(guide.relatedSkillIds, everyElement(isIn(byId.keys)));
      }
    },
  );

  test('approved Batch 11 meanings publish while drafts stay private', () {
    final seedEntries = _records('functions/dictionary_seed.json');
    final seedBySlug = {
      for (final entry in seedEntries) entry['slug'] as String: entry,
    };
    final drafts = _records('curriculum/dictionary/batch_11_drafts.json');
    expect(publishedTerms, hasLength(297));
    const expectedSlugs = {
      'driving-turnout',
      'footing',
      'reins',
      'rollback',
      'stride',
    };
    expect(drafts.map((draft) => draft['slug']).toSet(), expectedSlugs);
    for (final draft in drafts) {
      final slug = draft['slug'] as String;
      expect(draft['status'], 'draft');
      expect(draft['contextual'], slug == 'reins');
      expect(slug, isIn(publishedTerms));
      expect(draft['examples'], isNotEmpty);
      expect(draft['skillIds'], everyElement(isIn(byId.keys)));
      expect(draft['relatedTerms'], everyElement(isIn(publishedTerms)));
      expect(jsonEncode(draft).toLowerCase(), isNot(contains('learner')));

      final published = seedBySlug[slug]!;
      expect(published['status'], 'published');
      expect(published['contextual'], slug == 'reins');
      expect(published.containsKey('editorial'), isFalse);
      expect(published['examples'], isNotEmpty);
      expect(published['skillIds'], everyElement(isIn(byId.keys)));
      expect(published['relatedTerms'], everyElement(isIn(publishedTerms)));
    }
  });
}
