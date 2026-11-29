import 'dart:convert';
import 'dart:io';

import 'package:database_repository/database_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/cubit/skill_tree_v2_state.dart';

const _canonicalNames = {
  'rider.mounted.seat_balance': 'Independent Seat, Position & Balance',
  'rider.mounted.walk': 'Walk',
  'rider.theory.training_pyramid': 'Training Principles & the Training Pyramid',
  'rider.theory.understanding_rider_aids': 'Understanding Rider Aids',
};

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

  List<CurriculumSkill> search(
    String query, {
    SkillSubject subject = SkillSubject.rider,
  }) => SkillTreeV2State(
    skills: skills,
    subject: subject,
    searchQuery: query,
  ).visibleSkills;

  test('contact education belongs to existing skills with canonical names', () {
    for (final entry in _canonicalNames.entries) {
      final skill = byId[entry.key]!;
      expect(skill.name, entry.value);
      expect(skill.subject, SkillSubject.rider);
      expect(skill.status, CurriculumSkillStatus.active);
      expect(
        skill.realm,
        entry.key.startsWith('rider.mounted.')
            ? SkillCategory.Mounted
            : SkillCategory.Other,
      );
    }
    const standaloneTitles = {
      'contact',
      'connection',
      'contact/connection',
      'contact and connection',
    };
    expect(
      skills.where(
        (skill) => standaloneTitles.contains(normalizeSearchText(skill.name)),
      ),
      isEmpty,
      reason: 'These concepts are taught within existing capabilities.',
    );
  });

  test(
    'contact search finds practical and theory skills across Categories',
    () {
      final results = search('CONTACT');
      expect(results.map((s) => s.id), containsAll(_canonicalNames.keys));
      for (final result in results) {
        expect(result.subject, SkillSubject.rider);
        expect(result.matchesQuery('contact'), isTrue);
      }
      expect(
        search('rein contact').map((s) => s.id),
        containsAll(_canonicalNames.keys),
      );
      expect(
        search(
          'contact',
          subject: SkillSubject.horse,
        ).any((skill) => _canonicalNames.containsKey(skill.id)),
        isFalse,
        reason: 'Rider teaching content must not become Horse assessments.',
      );
    },
  );

  test('contact/connection searches retain the existing theory identity', () {
    for (final query in ['Contact/Connection', 'Contact and connection']) {
      final matches = search(query);
      expect(
        matches.map((s) => s.id),
        contains('rider.theory.training_pyramid'),
      );
      expect(
        matches
            .singleWhere((s) => s.id == 'rider.theory.training_pyramid')
            .name,
        _canonicalNames['rider.theory.training_pyramid'],
      );
    }
  });

  test('specific teaching searches lead to their parent skills', () {
    const teachingQueries = {
      'Following hands': 'rider.mounted.seat_balance',
      'Taking and giving rein': 'rider.mounted.walk',
      'Contact and connection': 'rider.theory.training_pyramid',
      'Draped rein communication': 'rider.theory.understanding_rider_aids',
    };
    for (final entry in teachingQueries.entries) {
      expect(
        search(entry.key).map((skill) => skill.id),
        contains(entry.value),
        reason: 'A teaching phrase should find its existing parent skill.',
      );
    }
  });

  test('elastic and soft contact find the existing independent Seat skill', () {
    for (final query in ['elastic contact', 'soft contact']) {
      final seat = search(query).singleWhere(
        (skill) => skill.id == 'rider.mounted.seat_balance',
      );
      expect(seat.name, _canonicalNames['rider.mounted.seat_balance']);
      expect(seat.subject, SkillSubject.rider);
      expect(seat.realm, SkillCategory.Mounted);
    }
  });

  test('rein guidance explicitly includes both contact and draped reins', () {
    for (final id in _canonicalNames.keys) {
      final components = byId[id]!.levels.values
          .expand((level) => level.components)
          .map((component) => component.description.toLowerCase())
          .toList();
      expect(
        components.any(
          (description) =>
              description.contains('contact') &&
              description.contains('light') &&
              description.contains('draped rein'),
        ),
        isTrue,
        reason: '$id must explain both legitimate approaches together.',
      );
    }
    final practicalGuide = byId['rider.mounted.seat_balance']!.learningGuide!;
    final firstExercise = practicalGuide.exercises.first;
    expect(firstExercise.focusLevel, DifficultyState.Introductory);
    expect(
      firstExercise.summary.toLowerCase(),
      contains('quiet, prepared horse'),
    );
    expect(firstExercise.summary.toLowerCase(), contains('rein drape'));
    expect(firstExercise.whatToNotice?.toLowerCase(), contains('balance'));
  });

  test(
    'all four guides link to the existing published Rein Contact meaning',
    () {
      final entries =
          jsonDecode(File('functions/dictionary_seed.json').readAsStringSync())
              as List<dynamic>;
      final reinContact = entries.cast<Map<String, dynamic>>().singleWhere(
        (entry) => entry['slug'] == 'rein-contact',
      );
      expect(reinContact['id'], 'rein-contact');
      expect(reinContact['status'], 'published');
      for (final id in _canonicalNames.keys) {
        expect(
          byId[id]!.learningGuide!.relatedDictionaryTerms,
          contains('rein-contact'),
          reason: '$id should link to the existing meaning, not a new term.',
        );
      }
    },
  );
}
