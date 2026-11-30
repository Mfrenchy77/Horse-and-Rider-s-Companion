import 'dart:convert';
import 'dart:io';

import 'package:database_repository/database_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';

const _sensesId = 'rider.theory.senses_perception';
const _sleepId = 'rider.theory.sleep_rest';
const _preventionId = 'rider.husbandry.disease_prevention_planning';
const _newIds = {_sensesId, _sleepId, _preventionId};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, CurriculumSkill> catalogue;
  late List<CurriculumSkill> additions;
  late Map<String, SkillFamily> families;
  late Set<String> publishedMeanings;

  setUpAll(() async {
    const loader = AssetCurriculumV2Loader();
    catalogue = {
      for (final skill in await loader.loadSkills()) skill.id: skill,
    };
    additions = catalogue.values
        .where((skill) => _newIds.contains(skill.id))
        .toList();
    families = {
      for (final family in await loader.loadFamilies()) family.id: family,
    };
    final dictionary =
        jsonDecode(File('functions/dictionary_seed.json').readAsStringSync())
            as List<dynamic>;
    publishedMeanings = {
      for (final meaning in dictionary.cast<Map<String, dynamic>>())
        if (meaning['status'] == 'published') meaning['slug'] as String,
    };
  });

  test('three independent Rider capabilities add five level standards', () {
    expect(additions.map((skill) => skill.id).toSet(), _newIds);
    expect(additions.expand((skill) => skill.availableLevels), hasLength(5));
    for (final skill in additions) {
      expect(skill.subject, SkillSubject.rider);
      expect(skill.status, CurriculumSkillStatus.active);
      expect(skill.legacyIds, isEmpty);
      final family = families[skill.familyId]!;
      expect(family.subject, skill.subject);
      expect(family.realm, skill.realm);
      for (final level in skill.availableLevels) {
        expect(skill.levelDefinition(level)!.standardVersion, 1);
      }
    }
    for (final id in [_sensesId, _sleepId]) {
      final skill = catalogue[id]!;
      expect(skill.realm, SkillCategory.Other);
      expect(skill.familyId, 'rider.theory.behavior');
      expect(skill.availableLevels, [
        DifficultyState.Introductory,
        DifficultyState.Intermediate,
      ]);
    }
    final prevention = catalogue[_preventionId]!;
    expect(prevention.name, 'Disease Prevention Planning');
    expect(prevention.realm, SkillCategory.Husbandry);
    expect(prevention.familyId, 'rider.husbandry.health_first_aid');
    expect(prevention.availableLevels, [DifficultyState.Intermediate]);
  });

  test('validated topic aliases find the correct distinct capability', () {
    for (final (query, expectedId) in [
      ('HORSE VISION', _sensesId),
      ('Horse perception', _sensesId),
      ('Monocular vision', _sensesId),
      ('Binocular vision', _sensesId),
      ('Depth perception', _sensesId),
      ('Visual adaptation', _sensesId),
      ('REM sleep', _sleepId),
      ('Slow-wave sleep', _sleepId),
      ('Resting behavior', _sleepId),
      ('Biosecurity planning', _preventionId),
      ('Quarantine planning', _preventionId),
      ('Cross-contamination prevention', _preventionId),
    ]) {
      final matches = additions.where((skill) => skill.matchesQuery(query));
      expect(matches.map((skill) => skill.id), [expectedId], reason: query);
    }
    expect(
      catalogue[_sensesId]!.id,
      isNot(catalogue['rider.theory.equine_body_language']!.id),
    );
    expect(
      catalogue[_preventionId]!.id,
      isNot(catalogue['rider.husbandry.preventive_care_planning']!.id),
    );
  });

  test(
    'guides cover each level and link only published Dictionary meanings',
    () {
      final exerciseTitles = <String>{};
      for (final skill in additions) {
        final guide = skill.learningGuide!;
        expect(guide.hasContent, isTrue);
        expect(guide.exercises.length, inInclusiveRange(1, 3));
        expect(
          guide.exercises.map((exercise) => exercise.focusLevel).toSet(),
          skill.availableLevels.toSet(),
        );
        for (final exercise in guide.exercises) {
          expect(
            exerciseTitles.add(exercise.title),
            isTrue,
            reason: 'Exercise titles should stay distinct across the batch',
          );
        }
        expect(guide.commonDifficulties, hasLength(2));
        expect(guide.trainerInsight, isNotEmpty);
        expect(guide.welfareNote, isNotEmpty);
        expect(guide.relatedDictionaryTerms.length, inInclusiveRange(1, 4));
        for (final slug in guide.relatedDictionaryTerms) {
          expect(
            publishedMeanings,
            contains(slug),
            reason: '${skill.id}: $slug',
          );
        }
      }
    },
  );

  test(
    'advisory links resolve without depending on pending Driving content',
    () {
      for (final skill in additions) {
        expect(
          skill.relatedSkills.map((link) => link.relation),
          isNot(contains(SkillRelationType.counterpart)),
        );
        for (final related in skill.relatedSkills) {
          final target = catalogue[related.skillId];
          expect(target, isNotNull, reason: related.skillId);
          expect(target!.subject, SkillSubject.rider);
          expect(target.realm, isNot(SkillCategory.Driving));
          expect(_newIds, isNot(contains(target.id)));
          if (related.level != null) {
            expect(target.availableLevels, contains(related.level));
          }
        }
        for (final id in skill.learningGuide!.relatedSkillIds) {
          expect(catalogue[id], isNotNull);
          expect(catalogue[id]!.subject, SkillSubject.rider);
          expect(catalogue[id]!.realm, isNot(SkillCategory.Driving));
          expect(_newIds, isNot(contains(id)));
        }
      }
      final theoryLinks = catalogue[_preventionId]!.relatedSkills.where(
        (link) => link.relation == SkillRelationType.theory,
      );
      expect(theoryLinks, isNotEmpty);
      expect(
        theoryLinks.every(
          (link) => catalogue[link.skillId]!.realm == SkillCategory.Other,
        ),
        isTrue,
      );
    },
  );
}
