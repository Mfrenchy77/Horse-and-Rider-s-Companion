import 'dart:convert';
import 'dart:io';

import 'package:database_repository/database_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/cubit/skill_tree_v2_state.dart';

const _groupDrivingId = 'rider.driving.driving_with_others';

const _pairedSkills = {
  'harnessing_hitching': 'harness_vehicle_confidence',
  'walk': 'walk',
  'trot': 'trot',
  'transitions': 'transitions',
  'steering_navigation': 'steering_navigation',
  'rein_back': 'rein_back',
  'terrain_obstacles': 'terrain_obstacles',
};

void main() {
  late List<CurriculumSkill> skills;
  late Map<String, CurriculumSkill> byId;
  late List<CurriculumSkill> driving;
  late Map<String, SkillFamily> families;

  setUpAll(() {
    skills = [
      for (final path in AssetCurriculumV2Loader.skillAssetPaths)
        for (final raw in jsonDecode(File(path).readAsStringSync()) as List)
          CurriculumSkill.fromMap(Map<String, dynamic>.from(raw as Map)),
    ];
    byId = {for (final skill in skills) skill.id: skill};
    driving = skills
        .where((skill) => skill.realm == SkillCategory.Driving)
        .toList();
    final rawFamilies =
        jsonDecode(File('curriculum/v2/families.json').readAsStringSync())
            as List;
    families = {
      for (final raw in rawFamilies)
        (raw as Map)['id'] as String: SkillFamily.fromMap(
          Map<String, dynamic>.from(raw),
        ),
    };
  });

  SkillTreeV2State state(
    SkillSubject subject, {
    String query = '',
    String? selected,
  }) => SkillTreeV2State(
    skills: skills,
    families: families.values.toList(),
    subject: subject,
    realm: SkillCategory.Driving,
    searchQuery: query,
    selectedSkillId: selected,
    selectedLevel: DifficultyState.Intermediate,
  );

  test(
    'Driving has independent subject families and bounded level choices',
    () {
      expect(driving, hasLength(17));
      expect(
        driving.where((skill) => skill.subject == SkillSubject.rider),
        hasLength(10),
      );
      expect(
        driving.where((skill) => skill.subject == SkillSubject.horse),
        hasLength(7),
      );
      final drivingFamilies = families.values
          .where((family) => family.realm == SkillCategory.Driving)
          .toList();
      expect(drivingFamilies, hasLength(6));
      for (final subject in SkillSubject.values) {
        expect(
          drivingFamilies
              .where((family) => family.subject == subject)
              .map((family) => family.name),
          unorderedEquals([
            'Harness & Vehicle Preparation',
            'Driving Control & Coordination',
            'Terrain & Outings',
          ]),
        );
      }
      for (final skill in driving) {
        expect(skill.status, CurriculumSkillStatus.active);
        expect(skill.legacyIds, isEmpty);
        final family = families[skill.familyId]!;
        expect(family.subject, skill.subject);
        expect(family.realm, SkillCategory.Driving);
        expect(skill.availableLevels, [
          if (!{
            _groupDrivingId,
            'rider.driving.road_driving_judgment',
          }.contains(skill.id))
            DifficultyState.Introductory,
          DifficultyState.Intermediate,
        ]);
        for (final definition in skill.levels.values) {
          expect(definition.standardVersion, 1);
        }
      }
    },
  );

  test('counterparts retain distinct IDs and human versus horse criteria', () {
    for (final pair in _pairedSkills.entries) {
      final rider = byId['rider.driving.${pair.key}']!;
      final horse = byId['horse.driving.${pair.value}']!;
      for (final subjects in [
        (source: rider, target: horse),
        (source: horse, target: rider),
      ]) {
        expect(
          subjects.source.relatedSkills.any(
            (link) =>
                link.relation == SkillRelationType.counterpart &&
                link.skillId == subjects.target.id,
          ),
          isTrue,
        );
      }
      expect(rider.id, isNot(horse.id));
      for (final level in rider.availableLevels) {
        expect(
          rider.levelDefinition(level)!.proficient,
          isNot(horse.levelDefinition(level)!.proficient),
          reason:
              'Human coordination and equine response are separate outcomes.',
        );
      }
      if (pair.key != 'harnessing_hitching') {
        expect(rider.name, horse.name);
      }
    }
    for (final id in [
      'rider.driving.driver_position_rein_handling',
      'rider.driving.road_driving_judgment',
      _groupDrivingId,
    ]) {
      expect(
        byId[id]!.relatedSkills.where(
          (link) => link.relation == SkillRelationType.counterpart,
        ),
        isEmpty,
        reason: 'Driver-only assessments do not have Horse counterparts.',
      );
    }
  });

  test('Driving browsing and same-name searches keep Category identities', () {
    for (final subject in SkillSubject.values) {
      final browsing = state(subject).visibleSkills;
      expect(browsing, isNotEmpty);
      expect(
        browsing.every(
          (skill) =>
              skill.subject == subject && skill.realm == SkillCategory.Driving,
        ),
        isTrue,
      );
      final results = state(subject, query: 'Walk').visibleSkills;
      final prefix = subject.name;
      expect(
        results.map((skill) => skill.id),
        containsAll(['$prefix.driving.walk', '$prefix.mounted.walk']),
      );
      expect(results.every((skill) => skill.subject == subject), isTrue);
      for (final category in ['driving', 'mounted']) {
        expect(byId['$prefix.$category.walk']!.name, 'Walk');
      }
      final selection = state(subject, selected: '$prefix.driving.walk');
      expect(selection.selectedSkill!.id, '$prefix.driving.walk');
      expect(selection.selectedSkill!.realm, SkillCategory.Driving);
      expect(selection.effectiveSelectedLevel, DifficultyState.Intermediate);
    }
  });

  test(
    'driving aliases route to canonical skills within the right subject',
    () {
      for (final query in ['putting to', 'taking-out']) {
        final results = state(SkillSubject.rider, query: query).visibleSkills;
        final match = results.singleWhere(
          (skill) => skill.id == 'rider.driving.harnessing_hitching',
        );
        expect(match.name, 'Harnessing & Hitching');
      }
      expect(
        state(
          SkillSubject.horse,
          query: 'harness acceptance',
        ).visibleSkills.map((skill) => skill.id),
        contains('horse.driving.harness_vehicle_confidence'),
      );
      for (final subject in SkillSubject.values) {
        final result = state(
          subject,
          query: 'backing a carriage',
        ).visibleSkills;
        expect(
          result
              .singleWhere(
                (skill) => skill.id == '${subject.name}.driving.rein_back',
              )
              .name,
          'Rein Back',
        );
      }
      expect(
        state(SkillSubject.horse, query: 'carriage roadcraft').visibleSkills,
        isEmpty,
      );
    },
  );

  test(
    'Ground Driving stays In-Hand and foundation levels remain available',
    () {
      for (final subject in SkillSubject.values) {
        final ground = byId['${subject.name}.in_hand.ground_driving']!;
        expect(ground.realm, SkillCategory.In_Hand);
        expect(ground.name, 'Ground Driving');
        expect(driving.map((skill) => skill.id), isNot(contains(ground.id)));
      }
      for (final skill in driving) {
        for (final link in skill.relatedSkills) {
          final target = byId[link.skillId];
          expect(target, isNotNull, reason: '${skill.id} -> ${link.skillId}');
          if (link.level != null) {
            expect(target!.availableLevels, contains(link.level));
          }
        }
      }
    },
  );

  test('every Driving level has practice and published Dictionary help', () {
    final seed =
        jsonDecode(File('functions/dictionary_seed.json').readAsStringSync())
            as List;
    final publicIds = {for (final raw in seed) (raw as Map)['id'] as String};
    final exerciseTitles = <String>{};
    final insights = <String>{};
    for (final skill in driving) {
      final guide = skill.learningGuide!;
      expect(guide.exercises.length, inInclusiveRange(1, 3));
      expect(
        guide.exercises.map((exercise) => exercise.focusLevel).toSet(),
        skill.availableLevels.toSet(),
      );
      expect(guide.relatedDictionaryTerms.length, inInclusiveRange(1, 4));
      expect(publicIds, containsAll(guide.relatedDictionaryTerms));
      expect(guide.relatedSkillIds, isNotEmpty);
      expect(byId.keys, containsAll(guide.relatedSkillIds));
      expect(insights.add(guide.trainerInsight!), isTrue);
      for (final exercise in guide.exercises) {
        expect(exerciseTitles.add(exercise.title), isTrue);
      }
    }
  });

  test('road judgment allows simulated evidence without a Horse checklist', () {
    final road = byId['rider.driving.road_driving_judgment']!;
    expect(road.name, 'Road Driving Judgment');
    expect(road.availableLevels, [DifficultyState.Intermediate]);
    final standard = road.levelDefinition(DifficultyState.Intermediate)!;
    expect(standard.proficient.toLowerCase(), contains('simulated'));
    expect(standard.proficient.toLowerCase(), contains('not required'));
    expect(byId.containsKey('horse.driving.road_driving_judgment'), isFalse);
    expect(
      state(
        SkillSubject.rider,
        query: 'carriage roadcraft',
      ).visibleSkills.map((skill) => skill.id),
      contains(road.id),
    );
  });

  test('group driving stays in the Rider tree and covers teams waiting', () {
    const alias = 'driving in company';
    final groupDriving = state(
      SkillSubject.rider,
      query: alias,
    ).visibleSkills.singleWhere((skill) => skill.id == _groupDrivingId);
    expect(groupDriving.name, 'Driving with Others');
    expect(groupDriving.familyId, 'rider.driving.control_coordination');
    expect(groupDriving.availableLevels, [DifficultyState.Intermediate]);
    expect(state(SkillSubject.horse, query: alias).visibleSkills, isEmpty);

    final standard = groupDriving.levelDefinition(
      DifficultyState.Intermediate,
    )!;
    expect(standard.overview, contains('supervised enclosed area'));
    expect(standard.proficient, contains('agrees a route and signals'));
    expect(standard.proficient, contains('each horse or team and its vehicle'));
    expect(
      standard.proficient,
      contains('waits or takes an agreed wider route'),
    );
  });
}
