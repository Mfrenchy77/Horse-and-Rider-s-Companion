// ignore_for_file: lines_longer_than_80_chars

import 'dart:convert';
import 'dart:io';

import 'package:database_repository/database_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_matcher.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Integrated Trail and Hunter/Jumper curriculum has 146 skills, 301 standards, '
    'both approved new Trail skills, and all revised optional components',
    () async {
      final skills = await const AssetCurriculumV2Loader().loadSkills();
      expect(skills, hasLength(146));
      final totalStandards = skills.fold<int>(
        0,
        (sum, s) => sum + s.availableLevels.length,
      );
      expect(totalStandards, 301);

      CurriculumSkill byId(String id) => skills.firstWhere((s) => s.id == id);

      // Both newly approved Trail skills are active with 2 levels each.
      final horseGroup = byId('horse.mounted.riding_with_others');
      expect(horseGroup.name, 'Riding with Others');
      expect(horseGroup.availableLevels, [
        DifficultyState.Introductory,
        DifficultyState.Intermediate,
      ]);
      expect(
        horseGroup.relatedSkills.any(
          (r) =>
              r.skillId == 'rider.mounted.riding_with_others' &&
              r.relation == SkillRelationType.counterpart,
        ),
        isTrue,
      );
      final riderGroup = byId('rider.mounted.riding_with_others');
      expect(
        riderGroup.relatedSkills.any(
          (r) =>
              r.skillId == 'horse.mounted.riding_with_others' &&
              r.relation == SkillRelationType.counterpart,
        ),
        isTrue,
      );

      final trailNav = byId('rider.theory.trail_planning_navigation');
      expect(trailNav.name, 'Trail Planning & Navigation');
      expect(trailNav.familyId, 'rider.theory.rider_equipment');
      expect(trailNav.availableLevels, [
        DifficultyState.Introductory,
        DifficultyState.Intermediate,
      ]);

      // Revised Hunter/Jumper optional components preserve observable framing.
      final rJump = byId('rider.mounted.jumping');
      expect(
        rJump.levels[DifficultyState.Introductory]!.components.last.title,
        'Crest Release and Following the Neck (optional)',
      );
      expect(
        rJump.levels[DifficultyState.Intermediate]!.components.map(
          (c) => c.title,
        ),
        contains('Course Walk, Track, and Rhythm Between Fences (optional)'),
      );
      expect(
        rJump.levels[DifficultyState.Advanced]!.components.map((c) => c.title),
        containsAll([
          'Automatic Release and Stride Adjustments (optional)',
          'Understanding Hunter, Equitation, and Jumper Rounds (optional)',
        ]),
      );

      final hJump = byId('horse.mounted.jumping');
      expect(
        hJump.levels[DifficultyState.Introductory]!.components.map(
          (c) => c.title,
        ),
        contains('Bascule and Balance Over a Small Fence (optional)'),
      );
      expect(
        hJump.levels[DifficultyState.Intermediate]!.components.map(
          (c) => c.title,
        ),
        contains('Adjusting to Fence Types and Turns on Course (optional)'),
      );
      expect(
        hJump.levels[DifficultyState.Advanced]!.components.map((c) => c.title),
        contains('Balance in Gridwork and Rollback Turns (optional)'),
      );
    },
  );

  test(
    '560-entry Dictionary seed integrates Trail (45), Hunter/Jumper (27), '
    'and Ranch Riding (8), fixes Pace vs space search, and avoids false "in and out" auto-highlights',
    () {
      final rawSeed =
          (jsonDecode(File('functions/dictionary_seed.json').readAsStringSync())
                  as List<dynamic>)
              .cast<Map<String, dynamic>>();
      expect(rawSeed, hasLength(560));

      final entries = [for (final item in rawSeed) DictionaryEntry(item)];

      // Real 560-entry seed: searching "pace" returns ONLY Pace senses (and
      // entries whose definition genuinely uses the word "pace"), NEVER "space".
      final paceSearch = DictionaryRepository.search(entries, query: 'pace');
      expect(paceSearch.take(2).map((e) => e.id).toList(), [
        'pace-gait',
        'pace-speed',
      ]);
      for (final falseSpaceId in [
        'saddle-gullet',
        'trailer-divider',
        'wither-clearance',
        'interdental-space',
        'trailer-butt-bar',
        'trailer-chest-bar',
      ]) {
        expect(
          paceSearch.any((e) => e.id == falseSpaceId),
          isFalse,
          reason: '"pace" must not match "space" in $falseSpaceId',
        );
      }

      // Grouped Pace and Optimum Time resolution work cleanly against real seed.
      final paceGroup = dictionaryWordGroupForSlug('pace')!;
      final paceSenses = resolvePublishedGroupSenses(paceGroup, entries);
      expect(paceSenses.map((s) => s.spec.entryId).toList(), [
        'pace-speed',
        'pace-gait',
      ]);
      final optGroup = dictionaryWordGroupForSlug('optimum-time')!;
      final optSenses = resolvePublishedGroupSenses(optGroup, entries);
      expect(optSenses.map((s) => s.spec.entryId).toList(), [
        'optimum-time',
        'optimum-time-eventing',
      ]);

      // In-and-Out folded into jumping-combination without bare "in and out"
      // falsely auto-highlighting ordinary prose.
      final combo = DictionaryRepository.resolve(entries, 'in-and-out');
      expect(combo?.id, 'jumping-combination');
      final proseMatches = matchDictionaryTerms(
        'The horse stepped in and out calmly along the rail.',
        entries,
      );
      expect(
        proseMatches.any((m) => m.entry.id == 'jumping-combination'),
        isFalse,
      );

      // Private draft archives stay private and match all 72 new published IDs.
      final hjDrafts =
          (jsonDecode(
                    File(
                      'curriculum/dictionary/hj_new_dictionary_entries.json',
                    ).readAsStringSync(),
                  )
                  as List<dynamic>)
              .cast<Map<String, dynamic>>();
      final trailDrafts =
          (jsonDecode(
                    File(
                      'curriculum/dictionary/trail_new_dictionary_entries.json',
                    ).readAsStringSync(),
                  )
                  as List<dynamic>)
              .cast<Map<String, dynamic>>();
      expect(hjDrafts, hasLength(27));
      expect(trailDrafts, hasLength(45));

      final byId = {for (final item in rawSeed) item['id'] as String: item};
      for (final d in [...hjDrafts, ...trailDrafts]) {
        final id = d['id'] as String;
        expect(d['status'], 'draft', reason: id);
        expect(byId[id]?['status'], 'published', reason: id);
        expect(byId[id]?.containsKey('editorial'), isFalse, reason: id);
      }

      // Ranch Riding (8 entries), draped-rein nuance (contextual kept true),
      // extended-canter ranch usage note, and private draft archive parity.
      final ranchDrafts =
          (jsonDecode(
                    File(
                      'curriculum/dictionary/ranch_new_dictionary_entries.json',
                    ).readAsStringSync(),
                  )
                  as List<dynamic>)
              .cast<Map<String, dynamic>>();
      expect(ranchDrafts, hasLength(8));
      for (final d in ranchDrafts) {
        final id = d['id'] as String;
        expect(d['status'], 'draft', reason: id);
        expect(byId[id]?['status'], 'published', reason: id);
        expect(byId[id]?.containsKey('editorial'), isFalse, reason: id);
      }
      expect(byId['extended-trot']?['categories'], contains('Gaits'));
      expect(byId['draped-rein']?['contextual'], isTrue);
      expect(
        byId['draped-rein']?['definition'] as String,
        contains('distinct from a longer rein that still keeps light contact'),
      );
      expect(
        byId['extended-canter']?['usage'] as String,
        contains('extended lope'),
      );

      // Endurance (6 entries) and private draft archive parity.
      final enduranceDrafts =
          (jsonDecode(
                    File(
                      'curriculum/dictionary/endurance_new_dictionary_entries.json',
                    ).readAsStringSync(),
                  )
                  as List<dynamic>)
              .cast<Map<String, dynamic>>();
      expect(enduranceDrafts, hasLength(6));
      for (final d in enduranceDrafts) {
        final id = d['id'] as String;
        expect(d['status'], 'draft', reason: id);
        expect(byId[id]?['status'], 'published', reason: id);
        expect(byId[id]?.containsKey('editorial'), isFalse, reason: id);
      }
      expect(
        byId['cardiac-recovery-index']?['categories'],
        contains('Health'),
      );
    },
  );

  test(
    'Endurance optional teaching notes append cleanly without altering standards',
    () async {
      final skills = await const AssetCurriculumV2Loader().loadSkills();
      final byId = {for (final s in skills) s.id: s};

      final health = byId['rider.husbandry.health_monitoring']!;
      expect(
        health.levels[DifficultyState.Intermediate]!.components.any(
          (c) => c.title == 'Describe Recovery at a Ride Check (optional)',
        ),
        isTrue,
      );

      final trailNav = byId['rider.theory.trail_planning_navigation']!;
      expect(
        trailNav.levels[DifficultyState.Intermediate]!.components.any(
          (c) => c.title == 'Read a Distance Ride Briefing (optional)',
        ),
        isTrue,
      );

      // Barrel Racing (Intermediate) and Pole Bending (Advanced) optional notes.
      final riderSteering = byId['rider.mounted.steering_navigation']!;
      expect(
        riderSteering.levels[DifficultyState.Intermediate]!.components.any(
          (c) => c.title == 'Plan a Spacious Barrel Line (optional)',
        ),
        isTrue,
      );
      expect(
        riderSteering.levels[DifficultyState.Advanced]!.components.any(
          (c) => c.title == 'Follow a Spacious Weaving Line (optional)',
        ),
        isTrue,
      );
      final horseSteering = byId['horse.mounted.steering_navigation']!;
      expect(
        horseSteering.levels[DifficultyState.Intermediate]!.components.any(
          (c) => c.title == 'Follow a Spacious Barrel Line (optional)',
        ),
        isTrue,
      );
      expect(
        horseSteering.levels[DifficultyState.Advanced]!.components.any(
          (c) => c.title == 'Follow a Spacious Weaving Line (optional)',
        ),
        isTrue,
      );
    },
  );

  test(
    'Ranch Riding optional notes and Horse Trot Advanced all-discipline standardVersion 2',
    () async {
      final skills = await const AssetCurriculumV2Loader().loadSkills();
      final byId = {for (final s in skills) s.id: s};

      final riderTrot = byId['rider.mounted.trot']!;
      expect(
        riderTrot.levels[DifficultyState.Advanced]!.components.any(
          (c) => c.title == 'Compare Ranch Trot Strides (optional)',
        ),
        isTrue,
      );

      final riderTrans = byId['rider.mounted.transitions']!;
      expect(
        riderTrans.levels[DifficultyState.Intermediate]!.components.any(
          (c) => c.title == 'Read the Ranch Pattern Before Changing Gait (optional)',
        ),
        isTrue,
      );

      final horseTrot = byId['horse.mounted.trot']!;
      final horseTrotAdv = horseTrot.levels[DifficultyState.Advanced]!;
      expect(
        horseTrotAdv.components.any(
          (c) => c.title == 'Answer a Ranch Trot Adjustment (optional)',
        ),
        isTrue,
      );
      expect(horseTrotAdv.standardVersion, 2);
      expect(
        horseTrotAdv.proficient,
        contains('balanced self-carriage with a light forehand'),
      );
    },
  );
}
