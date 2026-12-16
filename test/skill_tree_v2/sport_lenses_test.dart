// ignore_for_file: lines_longer_than_80_chars

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:database_repository/database_repository.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_page.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/term_of_the_week_repository.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/cubit/skill_tree_v2_cubit.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/cubit/skill_tree_v2_state.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/sport_lenses/sport_lens_calculator.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/sport_lenses/sport_lens_models.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/sport_lenses/sport_lens_repository.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/widgets/riding_mix_card.dart';
import 'package:horseandriderscompanion/Theme/theme.dart';

import '../support/app_test_harness.dart';

SkillProgressRecord _progressRecord(
  String skillId,
  SkillSubject subject,
  Map<DifficultyState, LevelState> levels,
) {
  return SkillProgressRecord(
    skillId: skillId,
    subject: subject,
    levels: {
      for (final entry in levels.entries)
        entry.key: LevelProgress(state: entry.value),
    },
  );
}

class _RawDeserializedStore extends InMemorySkillTreeV2Store {
  _RawDeserializedStore({
    required super.families,
    required super.skills,
    required this.rawDocsByProfile,
    this.saveCompleter,
  });

  final Map<String, Map<String, Map<String, dynamic>>> rawDocsByProfile;
  final Completer<void>? saveCompleter;

  @override
  Future<Map<String, SkillProgressRecord>> fetchProgress({
    required SkillSubject subject,
    required String profileDocId,
  }) async {
    final key = '${subject.name}:$profileDocId';
    final rawBySkill = rawDocsByProfile[key] ?? const {};
    return {
      for (final entry in rawBySkill.entries)
        entry.key: SkillProgressRecord.fromMap(entry.value),
    };
  }

  @override
  Future<void> setLevelProgress({
    required SkillSubject subject,
    required String profileDocId,
    required String skillId,
    required DifficultyState level,
    required LevelState? state,
    required String actorUid,
    String? actorName,
  }) async {
    if (saveCompleter != null) {
      await saveCompleter!.future;
    }
  }
}

class _SlowSwitchStore extends InMemorySkillTreeV2Store {
  _SlowSwitchStore({
    required this.profileACompleter,
    required this.profileAProgress,
    required this.profileBProgress,
    required this.failProfileId,
  });

  final Completer<void> profileACompleter;
  final Map<String, SkillProgressRecord> profileAProgress;
  final Map<String, SkillProgressRecord> profileBProgress;
  final String failProfileId;

  @override
  Future<Map<String, SkillProgressRecord>> fetchProgress({
    required SkillSubject subject,
    required String profileDocId,
  }) async {
    if (profileDocId == failProfileId) {
      throw StateError('permission-denied');
    }
    if (profileDocId == 'rider-a') {
      await profileACompleter.future;
      return profileAProgress;
    }
    if (profileDocId == 'rider-b') {
      return profileBProgress;
    }
    return const {};
  }
}

class _StubDictionaryRepo extends DictionaryRepository {
  _StubDictionaryRepo(this._entries, {super.firestore});

  final List<DictionaryEntry> _entries;

  @override
  Future<Map<String, String>> skillLabels() async => const {};

  @override
  Future<List<DictionaryEntry>> load() async => _entries;
}

class _EmptyTermOfTheWeekRepo extends TermOfTheWeekRepository {
  const _EmptyTermOfTheWeekRepo();

  @override
  Future<TermOfTheWeekEdition?> fetchCurrent() async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SportLensRegistry registry;
  late List<SkillFamily> families;
  late List<CurriculumSkill> skills;
  late List<DictionaryEntry> seedEntries;

  setUpAll(() async {
    SportLensRepository.resetCacheForTest();
    registry = await const SportLensRepository().load();
    families = await const AssetCurriculumV2Loader().loadFamilies();
    skills = await const AssetCurriculumV2Loader().loadSkills();
    final rawSeed =
        (jsonDecode(File('functions/dictionary_seed.json').readAsStringSync())
                as List<dynamic>)
            .cast<Map<String, dynamic>>();
    seedEntries = [for (final item in rawSeed) DictionaryEntry(item)];
  });

  group('Sport Lenses registry & Riding Mix pure calculations', () {
    test(
      'bundled assets/sport_lenses.json resolves cleanly against live curriculum and 463-entry seed',
      () {
        expect(registry.schemaVersion, 1);
        expect(registry.registryVersion, '1.0.0');
        expect(registry.activities.map((a) => a.id).toList(), [
          'trail_riding',
          'working_equitation',
          'hunter_jumper',
          'eventing',
          'reining',
          'working_cow_horse',
          'dressage',
          'driving',
        ]);

        final skillById = {for (final s in skills) s.id: s};
        final entryById = {for (final e in seedEntries) e.id: e};
        final categories = seedEntries
            .expand((e) => e.strings('categories'))
            .toSet();

        var totalItems = 0;
        for (final activity in registry.activities) {
          for (final subject in [SkillSubject.rider, SkillSubject.horse]) {
            for (final item in activity.itemsForSubject(subject)) {
              final skill = skillById[item.skillId];
              expect(skill, isNotNull, reason: '${activity.id}/${item.skillId}');
              expect(skill!.subject, subject);
              for (final level in item.creditedLevels) {
                expect(
                  skill.availableLevels,
                  contains(level),
                  reason: '${activity.id}/${item.skillId}/$level',
                );
              }
              totalItems += 1;
            }
          }
          for (final cat in [
            ...activity.dictionary.categories,
            ...activity.dictionary.excludeCategories,
          ]) {
            expect(categories, contains(cat), reason: '${activity.id}/$cat');
          }
          for (final termId in [
            ...activity.dictionary.termIds,
            ...activity.dictionary.excludeTermIds,
          ]) {
            expect(
              entryById[termId]?.published,
              isTrue,
              reason: '${activity.id}/$termId',
            );
          }
        }
        expect(totalItems, 587);
      },
    );

    test(
      'matches all seven synthetic Riding Mix profiles from verify_sport_lenses.cjs',
      () {
        RidingMixResult runRider(
          Map<String, SkillProgressRecord> progress, {
          String profileId = 'demo-rider',
        }) => computeRidingMix(
          registry: registry,
          subject: SkillSubject.rider,
          profileDocId: profileId,
          loadedProfileKey: 'rider:$profileId',
          loadStatus: SkillProfileLoadStatus.loaded,
          authorized: true,
          skills: skills,
          progressBySkillId: progress,
        );

        // 1. Brand-new beginner
        final beginner = runRider(const {});
        expect(beginner.state, RidingMixState.newProfile);
        expect(beginner.shares, isEmpty);

        // 2. Foundations only -> Everyday Horsemanship
        final foundations = runRider({
          'rider.mounted.walk': _progressRecord(
            'rider.mounted.walk',
            SkillSubject.rider,
            {DifficultyState.Introductory: LevelState.PROFICIENT},
          ),
          'rider.husbandry.grooming': _progressRecord(
            'rider.husbandry.grooming',
            SkillSubject.rider,
            {DifficultyState.Intermediate: LevelState.PROFICIENT},
          ),
          'rider.in_hand.leading': _progressRecord(
            'rider.in_hand.leading',
            SkillSubject.rider,
            {DifficultyState.Introductory: LevelState.LEARNING},
          ),
        });
        expect(foundations.state, RidingMixState.everydayHorsemanship);
        expect(foundations.shares, isEmpty);
        expect(foundations.foundationSkills, hasLength(3));

        // 3. Sliding Stop only -> 54.1 / 40.5 / 5.4 (early mix)
        final slidingStop = runRider({
          'rider.mounted.sliding_stop': _progressRecord(
            'rider.mounted.sliding_stop',
            SkillSubject.rider,
            {DifficultyState.Advanced: LevelState.PROFICIENT},
          ),
        });
        expect(slidingStop.state, RidingMixState.mix);
        expect(slidingStop.earlyMix, isTrue);
        expect(
          slidingStop.shares.map((s) => (s.activity.id, s.displayPercent)),
          [
            ('reining', '54.1%'),
            ('working_cow_horse', '40.5%'),
            ('working_equitation', '5.4%'),
          ],
        );

        // 4. Trail rider -> 77.7 / 14.2 / 8.1
        final trail = runRider({
          'rider.mounted.walk': _progressRecord(
            'rider.mounted.walk',
            SkillSubject.rider,
            {DifficultyState.Advanced: LevelState.PROFICIENT},
          ),
          'rider.mounted.terrain_obstacles': _progressRecord(
            'rider.mounted.terrain_obstacles',
            SkillSubject.rider,
            {DifficultyState.Intermediate: LevelState.PROFICIENT},
          ),
          'rider.mounted.riding_with_others': _progressRecord(
            'rider.mounted.riding_with_others',
            SkillSubject.rider,
            {DifficultyState.Intermediate: LevelState.LEARNING},
          ),
          'rider.theory.trail_planning_navigation': _progressRecord(
            'rider.theory.trail_planning_navigation',
            SkillSubject.rider,
            {DifficultyState.Intermediate: LevelState.PROFICIENT},
          ),
        });
        expect(trail.state, RidingMixState.mix);
        expect(trail.earlyMix, isFalse);
        expect(
          trail.shares.map((s) => (s.activity.id, s.displayPercent)),
          [
            ('trail_riding', '77.7%'),
            ('eventing', '14.2%'),
            ('working_equitation', '8.1%'),
          ],
        );

        // 5. Jumper -> 37.0 / 29.6 / 13.8 / 11.5 / 8.0 (early mix)
        final jumper = runRider({
          'rider.mounted.jumping': _progressRecord(
            'rider.mounted.jumping',
            SkillSubject.rider,
            {DifficultyState.Intermediate: LevelState.PROFICIENT},
          ),
          'rider.mounted.canter': _progressRecord(
            'rider.mounted.canter',
            SkillSubject.rider,
            {DifficultyState.Intermediate: LevelState.PROFICIENT},
          ),
          'rider.mounted.flying_lead_changes': _progressRecord(
            'rider.mounted.flying_lead_changes',
            SkillSubject.rider,
            {DifficultyState.Advanced: LevelState.LEARNING},
          ),
        });
        expect(jumper.state, RidingMixState.mix);
        expect(jumper.earlyMix, isTrue);
        expect(
          jumper.shares.map((s) => (s.activity.id, s.displayPercent)),
          [
            ('hunter_jumper', '37.0%'),
            ('eventing', '29.6%'),
            ('dressage', '13.8%'),
            ('reining', '11.5%'),
            ('working_cow_horse', '8.0%'),
          ],
        );

        // 6. All-arounder -> all 8 activities represented
        final allAround = runRider({
          'rider.mounted.jumping': _progressRecord(
            'rider.mounted.jumping',
            SkillSubject.rider,
            {DifficultyState.Intermediate: LevelState.PROFICIENT},
          ),
          'rider.mounted.sliding_stop': _progressRecord(
            'rider.mounted.sliding_stop',
            SkillSubject.rider,
            {DifficultyState.Advanced: LevelState.PROFICIENT},
          ),
          'rider.mounted.cattle_work': _progressRecord(
            'rider.mounted.cattle_work',
            SkillSubject.rider,
            {DifficultyState.Introductory: LevelState.LEARNING},
          ),
          'rider.mounted.shoulder_in': _progressRecord(
            'rider.mounted.shoulder_in',
            SkillSubject.rider,
            {DifficultyState.Intermediate: LevelState.PROFICIENT},
          ),
          'rider.mounted.object_handling': _progressRecord(
            'rider.mounted.object_handling',
            SkillSubject.rider,
            {DifficultyState.Intermediate: LevelState.PROFICIENT},
          ),
          'rider.driving.harnessing_hitching': _progressRecord(
            'rider.driving.harnessing_hitching',
            SkillSubject.rider,
            {DifficultyState.Introductory: LevelState.PROFICIENT},
          ),
          'rider.theory.trail_planning_navigation': _progressRecord(
            'rider.theory.trail_planning_navigation',
            SkillSubject.rider,
            {DifficultyState.Introductory: LevelState.PROFICIENT},
          ),
        });
        expect(allAround.state, RidingMixState.mix);
        expect(allAround.shares, hasLength(8));

        // 7. Explicit Horse profile -> 83.3 / 16.7 (early mix, Horse only)
        final horse = computeRidingMix(
          registry: registry,
          subject: SkillSubject.horse,
          profileDocId: 'horse-demo',
          loadedProfileKey: 'horse:horse-demo',
          loadStatus: SkillProfileLoadStatus.loaded,
          authorized: true,
          skills: skills,
          progressBySkillId: {
            'horse.mounted.cattle_work': _progressRecord(
              'horse.mounted.cattle_work',
              SkillSubject.horse,
              {DifficultyState.Intermediate: LevelState.PROFICIENT},
            ),
            'horse.mounted.rollback': _progressRecord(
              'horse.mounted.rollback',
              SkillSubject.horse,
              {DifficultyState.Advanced: LevelState.LEARNING},
            ),
            'horse.mounted.walk': _progressRecord(
              'horse.mounted.walk',
              SkillSubject.horse,
              {DifficultyState.Introductory: LevelState.PROFICIENT},
            ),
            // Rider skill must be ignored for Horse profile.
            'rider.mounted.jumping': _progressRecord(
              'rider.mounted.jumping',
              SkillSubject.rider,
              {DifficultyState.Advanced: LevelState.PROFICIENT},
            ),
          },
        );
        expect(horse.state, RidingMixState.mix);
        expect(horse.earlyMix, isTrue);
        expect(
          horse.shares.map((s) => (s.activity.id, s.displayPercent)),
          [
            ('working_cow_horse', '83.3%'),
            ('reining', '16.7%'),
          ],
        );
      },
    );

    test(
      'enforces strict isolation, unavailable states, malformed raw-state rejection, and single-skill mass',
      () {
        final sampleProgress = {
          'rider.mounted.sliding_stop': _progressRecord(
            'rider.mounted.sliding_stop',
            SkillSubject.rider,
            {DifficultyState.Advanced: LevelState.PROFICIENT},
          ),
        };

        // Loading / error / mismatched key / unauthorized / null horse -> unavailable
        expect(
          computeRidingMix(
            registry: registry,
            subject: SkillSubject.rider,
            profileDocId: 'p1',
            loadedProfileKey: 'rider:p1',
            loadStatus: SkillProfileLoadStatus.loading,
            authorized: true,
            skills: skills,
            progressBySkillId: sampleProgress,
          ).state,
          RidingMixState.unavailable,
        );
        expect(
          computeRidingMix(
            registry: registry,
            subject: SkillSubject.rider,
            profileDocId: 'p1',
            loadedProfileKey: 'rider:p1',
            loadStatus: SkillProfileLoadStatus.error,
            authorized: true,
            skills: skills,
            progressBySkillId: sampleProgress,
          ).state,
          RidingMixState.unavailable,
        );
        expect(
          computeRidingMix(
            registry: registry,
            subject: SkillSubject.rider,
            profileDocId: 'p2',
            loadedProfileKey: 'rider:p1',
            loadStatus: SkillProfileLoadStatus.loaded,
            authorized: true,
            skills: skills,
            progressBySkillId: sampleProgress,
          ).state,
          RidingMixState.unavailable,
        );
        expect(
          computeRidingMix(
            registry: registry,
            subject: SkillSubject.horse,
            profileDocId: null,
            loadedProfileKey: 'horse:none',
            loadStatus: SkillProfileLoadStatus.idle,
            authorized: false,
            skills: skills,
            progressBySkillId: sampleProgress,
          ).state,
          RidingMixState.unavailable,
        );

        // Malformed raw state does NOT manufacture LEARNING evidence.
        final strictParsed = extractStrictRawLevels({
          'levels': {
            'advanced': {'state': 'CORRUPTED_UNKNOWN_STATE'},
            'intermediate': {'state': 'NO_PROGRESS'},
          },
        });
        expect(strictParsed, isEmpty);
        final corruptedResult = computeRidingMix(
          registry: registry,
          subject: SkillSubject.rider,
          profileDocId: 'p1',
          loadedProfileKey: 'rider:p1',
          loadStatus: SkillProfileLoadStatus.loaded,
          authorized: true,
          skills: skills,
          progressBySkillId: sampleProgress,
          strictRawLevelsOverride: {'rider.mounted.sliding_stop': strictParsed},
        );
        expect(corruptedResult.state, RidingMixState.newProfile);

        // Single skill recorded at BOTH Intermediate Proficient (0.7) and
        // Advanced Learning (0.35) counts ONCE using greatest credit product (0.7).
        final multiLevel = computeRidingMix(
          registry: registry,
          subject: SkillSubject.rider,
          profileDocId: 'p1',
          loadedProfileKey: 'rider:p1',
          loadStatus: SkillProfileLoadStatus.loaded,
          authorized: true,
          skills: skills,
          progressBySkillId: {
            'rider.mounted.jumping': _progressRecord(
              'rider.mounted.jumping',
              SkillSubject.rider,
              {
                DifficultyState.Introductory: LevelState.PROFICIENT,
                DifficultyState.Intermediate: LevelState.PROFICIENT,
                DifficultyState.Advanced: LevelState.LEARNING,
              },
            ),
          },
        );
        expect(multiLevel.distinctiveSkillCount, 1);
        expect(multiLevel.totalEvidence, closeTo(0.7, 1e-9));
      },
    );

    test(
      'Dictionary published-first filtering separates About vs Shared and preserves grouped headwords',
      () {
        final hj = registry.activityById('hunter_jumper')!;
        final eventing = registry.activityById('eventing')!;
        final trail = registry.activityById('trail_riding')!;

        // Include a synthetic unpublished draft to verify drafts never leak.
        final withDraft = [
          ...seedEntries,
          DictionaryEntry({
            'id': 'draft-jump-secret',
            'slug': 'draft-jump-secret',
            'term': 'Draft Jump Secret',
            'definition': 'Private draft',
            'explanation': 'Private',
            'categories': ['Jumping'],
            'status': 'draft',
            'contextual': false,
          }),
        ];

        final hjFiltered = filterDictionaryForActivity(
          entries: withDraft,
          activity: hj,
        );
        expect(hjFiltered.eligibleIds, contains('optimum-time'));
        expect(hjFiltered.eligibleIds, isNot(contains('optimum-time-eventing')));
        expect(hjFiltered.eligibleIds, isNot(contains('coffin-jump')));
        expect(hjFiltered.eligibleIds, isNot(contains('draft-jump-secret')));

        final evFiltered = filterDictionaryForActivity(
          entries: seedEntries,
          activity: eventing,
        );
        expect(
          evFiltered.aboutActivity.any((e) => e.id == 'optimum-time-eventing'),
          isTrue,
        );
        expect(
          evFiltered.sharedSkills.any((e) => e.id == 'optimum-time'),
          isTrue,
        );

        final trailFiltered = filterDictionaryForActivity(
          entries: seedEntries,
          activity: trail,
        );
        expect(
          trailFiltered.aboutActivity.any((e) => e.id == 'pace-speed'),
          isTrue,
        );
        expect(trailFiltered.eligibleIds, isNot(contains('pace-gait')));
      },
    );
  });

  group('SkillTreeV2Cubit profile-switch race safety & activity navigation', () {
    test(
      'drops stale async profile completion on rapid switch and marks errors unavailable',
      () async {
        final slowA = Completer<void>();
        final store = _SlowSwitchStore(
          profileACompleter: slowA,
          profileAProgress: {
            'rider.mounted.sliding_stop': _progressRecord(
              'rider.mounted.sliding_stop',
              SkillSubject.rider,
              {DifficultyState.Advanced: LevelState.PROFICIENT},
            ),
          },
          profileBProgress: {
            'rider.mounted.jumping': _progressRecord(
              'rider.mounted.jumping',
              SkillSubject.rider,
              {DifficultyState.Intermediate: LevelState.PROFICIENT},
            ),
          },
          failProfileId: 'rider-denied',
        );
        final cubit = SkillTreeV2Cubit(
          repository: SkillTreeV2Repository(store: store),
        );
        addTearDown(cubit.close);

        await cubit.initialize(
          initialSubject: SkillSubject.rider,
        );

        // Start slow load for rider-a, immediately switch to rider-b.
        final loadA = cubit.syncProfile(
          subject: SkillSubject.rider,
          profileDocId: 'rider-a',
        );
        await cubit.syncProfile(
          subject: SkillSubject.rider,
          profileDocId: 'rider-b',
        );
        expect(cubit.state.loadedProfileKey, 'rider:rider-b');
        expect(cubit.state.profileLoadStatus, SkillProfileLoadStatus.loaded);
        expect(cubit.state.progressBySkillId.keys, ['rider.mounted.jumping']);

        // Late completion of rider-a MUST NOT overwrite rider-b.
        slowA.complete();
        await loadA;
        expect(cubit.state.loadedProfileKey, 'rider:rider-b');
        expect(cubit.state.progressBySkillId.keys, ['rider.mounted.jumping']);

        // Failed / denied load sets profileLoadStatus.error & clears key.
        await cubit.syncProfile(
          subject: SkillSubject.rider,
          profileDocId: 'rider-denied',
        );
        expect(cubit.state.profileLoadStatus, SkillProfileLoadStatus.error);
        expect(cubit.state.loadedProfileKey, isNull);
        expect(cubit.state.progressBySkillId, isEmpty);
      },
    );

    test(
      'clears activity filter when opening an explicit skill outside the activity',
      () async {
        final store = await const AssetCurriculumV2Loader().loadInMemoryStore();
        final cubit = SkillTreeV2Cubit(
          repository: SkillTreeV2Repository(store: store),
        );
        addTearDown(cubit.close);

        await cubit.initialize(
          initialSubject: SkillSubject.rider,
          initialActivityId: 'reining',
        );
        expect(cubit.state.selectedActivityId, 'reining');

        // Opening a Driving skill (outside Reining) clears the Reining filter
        // while preserving Subject and level.
        final drivingSkill = cubit.state.skills.firstWhere(
          (s) => s.id == 'rider.driving.harnessing_hitching',
        );
        cubit.openSkillInExplore(
          drivingSkill,
          level: DifficultyState.Introductory,
        );
        expect(cubit.state.selectedActivityId, isNull);
        expect(cubit.state.selectedSkillId, drivingSkill.id);
        expect(cubit.state.selectedLevel, DifficultyState.Introductory);
      },
    );

    test(
      'Search suspends Trail Riding, returns to results, then restores the filtered family',
      () async {
        final cubit = SkillTreeV2Cubit(
          repository: SkillTreeV2Repository(
            store: InMemorySkillTreeV2Store(families: families, skills: skills),
          ),
        );
        addTearDown(cubit.close);
        await cubit.initialize(initialActivityId: 'trail_riding');
        final walk = skills.firstWhere((s) => s.id == 'rider.mounted.walk');
        cubit
          ..selectRealm(SkillCategory.Mounted)
          ..toggleFamilyExpanded(walk.familyId);
        final before = cubit.state;
        expect(
          before.visibleSkills.map((s) => s.id),
          isNot(contains('rider.mounted.piaffe')),
        );

        cubit.setSearchQuery('Piaffe');
        expect(cubit.state.selectedActivityId, 'trail_riding');
        expect(cubit.state.selectedActivity, isNull);
        expect(
          cubit.state.visibleSkills.map((s) => s.id),
          contains('rider.mounted.piaffe'),
        );
        expect(
          cubit.state.visibleSkills.every(
            (s) => s.subject == SkillSubject.rider,
          ),
          isTrue,
        );
        expect(cubit.state.selectedSkill, isNull);
        final results = cubit.state;
        cubit
          ..selectActivity('dressage')
          ..selectSkill(
            'rider.mounted.piaffe',
            level: DifficultyState.Advanced,
          );
        expect(cubit.state.effectiveSelectedLevel, DifficultyState.Advanced);
        expect(cubit.state.selectedActivity, isNull);
        cubit.closeDirectSkill();
        expect(cubit.state, results);
        cubit.setSearchQuery('');
        expect(cubit.state, before);

        cubit.clearRealm();
        expect(cubit.state.selectedActivity?.id, 'trail_riding');
        // A fresh explicit skill request can intentionally leave the filter.
        cubit.selectSkill('rider.mounted.piaffe');
        expect(cubit.state.selectedActivityId, isNull);
        expect(cubit.state.selectedSkill?.id, 'rider.mounted.piaffe');
      },
    );

    test(
      'a filtered category cannot reopen a hidden family when resized',
      () async {
        final cubit = SkillTreeV2Cubit(
          repository: SkillTreeV2Repository(
            store: InMemorySkillTreeV2Store(families: families, skills: skills),
          ),
        );
        addTearDown(cubit.close);
        await cubit.initialize();
        const family = 'rider.mounted.lateral_movements';
        cubit
          ..selectRealm(SkillCategory.Mounted)
          ..toggleFamilyExpanded(family)
          ..clearRealm()
          ..selectActivity('trail_riding')
          ..selectRealm(SkillCategory.Mounted);
        expect(cubit.state.visibleSkills, isNotEmpty);
        expect(cubit.state.expandedFamilyIds, isEmpty);
        cubit
          ..clearRealm(clearActivity: true)
          ..selectRealm(SkillCategory.Mounted);
        expect(cubit.state.expandedFamilyIds, {family});
      },
    );

    test(
      'a late activity picker cannot replace an open lesson or its level',
      () async {
        final cubit = SkillTreeV2Cubit(
          repository: SkillTreeV2Repository(
            store: InMemorySkillTreeV2Store(families: families, skills: skills),
          ),
        );
        addTearDown(cubit.close);
        await cubit.initialize();
        final piaffe = skills.firstWhere((s) => s.id == 'rider.mounted.piaffe');
        cubit.openSkillInExplore(piaffe, level: DifficultyState.Advanced);
        final lesson = cubit.state;
        cubit.selectActivity('trail_riding');
        expect(cubit.state, lesson);
      },
    );

    for (final mode in [
      SkillTreeV2ViewMode.summary,
      SkillTreeV2ViewMode.matrix,
    ]) {
      test(
        '$mode restores Trail Riding after a lesson outside the activity and nested Search',
        () async {
          final cubit = SkillTreeV2Cubit(
            repository: SkillTreeV2Repository(
              store: InMemorySkillTreeV2Store(
                families: families,
                skills: skills,
              ),
            ),
          );
          addTearDown(cubit.close);
          await cubit.initialize(initialActivityId: 'trail_riding');
          final piaffe = skills.firstWhere(
            (s) => s.id == 'rider.mounted.piaffe',
          );
          final landing = cubit.state;
          cubit.setViewMode(mode);
          final profile = cubit.state;
          cubit.openSkillInExplore(piaffe, level: DifficultyState.Advanced);
          final lesson = cubit.state;
          expect(lesson.selectedActivity, isNull);
          expect(lesson.selectedSkillId, piaffe.id);
          expect(lesson.effectiveSelectedLevel, DifficultyState.Advanced);
          cubit
            ..setSearchQuery('walk')
            ..selectSkill('rider.mounted.walk')
            ..closeDirectSkill()
            ..setSearchQuery('');
          expect(cubit.state, lesson);
          cubit.closeDirectSkill();
          expect(cubit.state, profile);
          cubit.setViewMode(SkillTreeV2ViewMode.browse);
          expect(cubit.state, landing);

          // External links are new requests, even if opened over My Skills.
          cubit
            ..setViewMode(mode)
            ..openSkillInExplore(piaffe, externalLink: true)
            ..closeDirectSkill();
          expect(cubit.state.viewMode, SkillTreeV2ViewMode.browse);
          expect(cubit.state.selectedActivityId, isNull);
          expect(cubit.state.browseStep, SkillTreeV2BrowseStep.landing);
        },
      );
    }

    testWidgets(
      'raw persisted BOGUS/missing states fail closed through SkillProgressRecord.fromMap -> cubit -> cache re-entry -> RidingMixCard',
      (tester) async {
        final store = _RawDeserializedStore(
          families: families,
          skills: skills,
          rawDocsByProfile: {
            'rider:corrupt-rider': {
              'rider.mounted.sliding_stop': {
                'skillId': 'rider.mounted.sliding_stop',
                'subject': 'rider',
                'levels': {
                  'advanced': {'state': 'BOGUS'},
                },
              },
              'rider.mounted.jumping': {
                'skillId': 'rider.mounted.jumping',
                'subject': 'rider',
                'levels': {
                  'intermediate': <String, dynamic>{},
                },
              },
            },
            'rider:valid-rider': {
              'rider.mounted.sliding_stop': {
                'skillId': 'rider.mounted.sliding_stop',
                'subject': 'rider',
                'levels': {
                  'advanced': {'state': 'PROFICIENT'},
                },
              },
            },
          },
        );
        final cubit = SkillTreeV2Cubit(
          repository: SkillTreeV2Repository(store: store),
        );
        addTearDown(cubit.close);

        await cubit.initialize(
          initialSubject: SkillSubject.rider,
          profileDocId: 'corrupt-rider',
        );

        // Initial load: BOGUS and missing states must produce zero mix evidence.
        final initialMix = computeRidingMix(
          registry: registry,
          subject: SkillSubject.rider,
          profileDocId: 'corrupt-rider',
          loadedProfileKey: cubit.state.loadedProfileKey,
          loadStatus: cubit.state.profileLoadStatus,
          authorized: true,
          skills: cubit.state.skills,
          progressBySkillId: cubit.state.progressBySkillId,
        );
        expect(initialMix.state, RidingMixState.newProfile);
        expect(initialMix.shares, isEmpty);

        // Render RidingMixCard to confirm UI shows newProfile prompt, never mix.
        await tester.pumpWidget(
          MaterialApp(
            theme: mainThemeDark,
            home: Scaffold(
              body: RidingMixCard(
                subject: SkillSubject.rider,
                profileLabel: 'Corrupt',
                result: initialMix,
                activities: registry.discoveryActivities,
                onExploreActivity: (_) {},
                onOpenDictionaryForActivity: (_) {},
                onSelectSkill: (_, __) {},
              ),
            ),
          ),
        );
        expect(find.byKey(const Key('ridingMixNewProfile')), findsOneWidget);
        expect(find.byKey(const Key('ridingMixActive')), findsNothing);

        // Switch to valid-rider (earns credit), then re-enter corrupt-rider via cache.
        await cubit.syncProfile(
          subject: SkillSubject.rider,
          profileDocId: 'valid-rider',
        );
        final validMix = computeRidingMix(
          registry: registry,
          subject: SkillSubject.rider,
          profileDocId: 'valid-rider',
          loadedProfileKey: cubit.state.loadedProfileKey,
          loadStatus: cubit.state.profileLoadStatus,
          authorized: true,
          skills: cubit.state.skills,
          progressBySkillId: cubit.state.progressBySkillId,
        );
        expect(validMix.state, RidingMixState.mix);
        expect(validMix.shares.first.activity.id, 'reining');

        await cubit.syncProfile(
          subject: SkillSubject.rider,
          profileDocId: 'corrupt-rider',
        );
        final cachedCorruptMix = computeRidingMix(
          registry: registry,
          subject: SkillSubject.rider,
          profileDocId: 'corrupt-rider',
          loadedProfileKey: cubit.state.loadedProfileKey,
          loadStatus: cubit.state.profileLoadStatus,
          authorized: true,
          skills: cubit.state.skills,
          progressBySkillId: cubit.state.progressBySkillId,
        );
        expect(cachedCorruptMix.state, RidingMixState.newProfile);
        expect(cachedCorruptMix.shares, isEmpty);
      },
    );

    test(
      'save-in-flight during profile switch updates only the originating profile cache without bleeding into switched profile',
      () async {
        final saveGate = Completer<void>();
        final store = _RawDeserializedStore(
          families: families,
          skills: skills,
          saveCompleter: saveGate,
          rawDocsByProfile: const {
            'rider:rider-a': {},
            'horse:horse-b': {},
          },
        );
        final cubit = SkillTreeV2Cubit(
          repository: SkillTreeV2Repository(store: store),
        );
        addTearDown(cubit.close);

        await cubit.initialize(
          initialSubject: SkillSubject.rider,
          profileDocId: 'rider-a',
        );

        final inFlightSave = cubit.setSelfAssessment(
          skillId: 'rider.mounted.sliding_stop',
          level: DifficultyState.Advanced,
          levelState: LevelState.PROFICIENT,
          profileDocId: 'rider-a',
          actorUid: 'u1',
        );

        // Switch to Horse profile before save finishes.
        await cubit.switchProfileContext(
          subject: SkillSubject.horse,
          profileDocId: 'horse-b',
        );
        saveGate.complete();
        await inFlightSave;

        // Horse profile must stay completely clean (no Rider Sliding Stop bleed).
        expect(cubit.state.subject, SkillSubject.horse);
        expect(cubit.state.loadedProfileKey, 'horse:horse-b');
        expect(cubit.state.progressBySkillId, isEmpty);

        // Switching back to rider-a sees the saved Sliding Stop in its cache.
        await cubit.switchProfileContext(
          subject: SkillSubject.rider,
          profileDocId: 'rider-a',
        );
        expect(
          cubit.state.progressBySkillId['rider.mounted.sliding_stop']
              ?.levels[DifficultyState.Advanced]
              ?.state,
          LevelState.PROFICIENT,
        );
      },
    );
  });

  group('RidingMixCard & Dictionary Explore by Activity widgets', () {
    testWidgets(
      'RidingMixCard renders active mix, early notice, contributing skills, and Show all toggle',
      (tester) async {
        final mix = computeRidingMix(
          registry: registry,
          subject: SkillSubject.rider,
          profileDocId: 'demo',
          loadedProfileKey: 'rider:demo',
          loadStatus: SkillProfileLoadStatus.loaded,
          authorized: true,
          skills: skills,
          progressBySkillId: {
            'rider.mounted.jumping': _progressRecord(
              'rider.mounted.jumping',
              SkillSubject.rider,
              {DifficultyState.Intermediate: LevelState.PROFICIENT},
            ),
            'rider.mounted.flying_lead_changes': _progressRecord(
              'rider.mounted.flying_lead_changes',
              SkillSubject.rider,
              {DifficultyState.Advanced: LevelState.LEARNING},
            ),
          },
        );

        String? exploredId;
        String? dictionaryActivityId;
        await tester.pumpWidget(
          MaterialApp(
            theme: mainThemeDark,
            home: Scaffold(
              body: SingleChildScrollView(
                child: RidingMixCard(
                  subject: SkillSubject.rider,
                  profileLabel: 'Matt',
                  result: mix,
                  activities: registry.discoveryActivities,
                  onExploreActivity: (id) => exploredId = id,
                  onOpenDictionaryForActivity: (id) =>
                      dictionaryActivityId = id,
                  onSelectSkill: (_, __) {},
                ),
              ),
            ),
          ),
        );

        expect(find.text('Your Riding Mix'), findsOneWidget);
        expect(find.byKey(const Key('ridingMixEarlyNotice')), findsOneWidget);
        expect(
          find.byKey(const Key('ridingMixShare_hunter_jumper')),
          findsOneWidget,
        );
        expect(find.text('37.0%'), findsOneWidget);
        // Contributing skills are directly visible below the mix without expanding.
        expect(
          find.byKey(const Key('ridingMixEvidence_rider.mounted.jumping')),
          findsOneWidget,
        );
        expect(find.text('Jumping'), findsOneWidget);
        expect(find.text('Flying Lead Changes'), findsOneWidget);
        // Only top 3 visible initially; 4th & 5th behind toggle.
        expect(find.byKey(const Key('ridingMixShare_reining')), findsNothing);
        await tester.ensureVisible(
          find.byKey(const Key('ridingMixToggleAllButton')),
        );
        await tester.tap(find.byKey(const Key('ridingMixToggleAllButton')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('ridingMixShare_reining')), findsOneWidget);
        final evidenceExpansion = find.byKey(
          const Key('ridingMixEvidenceExpansion'),
        );
        await tester.ensureVisible(evidenceExpansion);
        await tester.tap(evidenceExpansion);
        await tester.pumpAndSettle();

        final exploreButton = find.byKey(
          const Key('ridingMixExplore_hunter_jumper'),
        );
        await tester.ensureVisible(exploreButton);
        await tester.tap(exploreButton);
        expect(exploredId, 'hunter_jumper');

        final dictionaryButton = find.byKey(
          const Key('ridingMixDictionary_hunter_jumper'),
        );
        await tester.ensureVisible(dictionaryButton);
        await tester.tap(dictionaryButton);
        expect(dictionaryActivityId, 'hunter_jumper');
      },
    );

    testWidgets(
      'F2 regression: grouped headwords stay one card across About and Shared (Optimum Time, Barrel, Right of Way, missing sense)',
      (tester) async {
        final harness = await AppTestHarness.create();
        addTearDown(harness.close);
        final repo = _StubDictionaryRepo(
          seedEntries,
          firestore: FakeFirebaseFirestore(),
        );

        await tester.pumpWidget(
          BlocProvider<AppCubit>.value(
            value: harness.cubit,
            child: MaterialApp(
              theme: mainThemeDark,
              home: DictionaryPage(
                repository: repo,
                termOfTheWeekRepository: const _EmptyTermOfTheWeekRepo(),
                initialActivityId: 'eventing',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).first, 'Optimum Time');
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Clear filters (2 meanings · 1 card)'),
          findsOneWidget,
        );
        expect(find.text('Includes shared'), findsOneWidget);

        final expansion = find.byKey(
          const Key('dictionarySharedSkillsExpansion'),
        );
        await tester.ensureVisible(expansion);
        await tester.tap(
          find
              .descendant(of: expansion, matching: find.byType(ExpansionTile))
              .first,
        );
        await tester.pumpAndSettle();
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is Text &&
                (w.data == 'Optimum Time' ||
                    w.data == 'Optimum Time (Eventing)'),
          ),
          findsOneWidget,
        );

        // Trail Riding: Right of Way has only 1 eligible sense (Trail); Polo
        // sense must not join filtered membership.
        final trailRepo = _StubDictionaryRepo(
          seedEntries
              .where((e) => e.id != 'vaulting-barrel')
              .toList(growable: false),
          firestore: FakeFirebaseFirestore(),
        );
        await tester.pumpWidget(
          BlocProvider<AppCubit>.value(
            value: harness.cubit,
            child: MaterialApp(
              theme: mainThemeDark,
              home: DictionaryPage(
                key: const ValueKey('trailRightOfWay'),
                repository: trailRepo,
                termOfTheWeekRepository: const _EmptyTermOfTheWeekRepo(),
                initialActivityId: 'trail_riding',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, 'Right of Way');
        await tester.pumpAndSettle();
        expect(find.text('Right of Way (Trail)'), findsOneWidget);
        expect(find.text('Right of Way (Polo)'), findsNothing);

        // Missing/unpublished sense in Barrel group: only published senses count.
        await tester.pumpWidget(
          BlocProvider<AppCubit>.value(
            value: harness.cubit,
            child: MaterialApp(
              theme: mainThemeDark,
              home: DictionaryPage(
                key: const ValueKey('barrelMissingSense'),
                repository: trailRepo,
                termOfTheWeekRepository: const _EmptyTermOfTheWeekRepo(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, 'Barrel');
        await tester.pumpAndSettle();
        expect(
          find.byWidgetPredicate((w) => w is Text && w.data == 'Barrel'),
          findsOneWidget,
        );
        expect(find.text('2 meanings'), findsOneWidget);
      },
    );

    testWidgets(
      'F3/F4 regression: multi-level and 1-level RidingMixCard evidence wraps cleanly at 390px, 320px, and 1.35x text scale without overflow',
      (tester) async {
        final mix = computeRidingMix(
          registry: registry,
          subject: SkillSubject.rider,
          profileDocId: 'mobile_audit',
          loadedProfileKey: 'rider:mobile_audit',
          loadStatus: SkillProfileLoadStatus.loaded,
          authorized: true,
          skills: skills,
          progressBySkillId: const {
            'rider.mounted.jumping': SkillProgressRecord(
              skillId: 'rider.mounted.jumping',
              subject: SkillSubject.rider,
              levels: {
                DifficultyState.Introductory: LevelProgress(
                  state: LevelState.PROFICIENT,
                ),
                DifficultyState.Intermediate: LevelProgress(
                  state: LevelState.PROFICIENT,
                ),
                DifficultyState.Advanced: LevelProgress(
                  state: LevelState.LEARNING,
                ),
              },
            ),
            'rider.mounted.flying_lead_changes': SkillProgressRecord(
              skillId: 'rider.mounted.flying_lead_changes',
              subject: SkillSubject.rider,
              levels: {
                DifficultyState.Advanced: LevelProgress(
                  state: LevelState.PROFICIENT,
                ),
              },
            ),
          },
        );

        for (final viewport in [
          (width: 390.0, scale: 1.0),
          (width: 320.0, scale: 1.35),
        ]) {
          await tester.binding.setSurfaceSize(Size(viewport.width, 844));
          String? tappedSkillId;
          String? dictionaryId;
          await tester.pumpWidget(
            MaterialApp(
              theme: mainThemeDark,
              home: MediaQuery(
                data: MediaQueryData(
                  size: Size(viewport.width, 844),
                  textScaler: TextScaler.linear(viewport.scale),
                ),
                child: Scaffold(
                  body: SingleChildScrollView(
                    child: RidingMixCard(
                      subject: SkillSubject.rider,
                      profileLabel: 'Audit',
                      result: mix,
                      activities: registry.discoveryActivities,
                      onExploreActivity: (_) {},
                      onOpenDictionaryForActivity: (id) => dictionaryId = id,
                      onSelectSkill: (skill, _) => tappedSkillId = skill.id,
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // Evidence directly visible without expanding.
          final jumpingTile = find.byKey(
            const Key('ridingMixEvidence_rider.mounted.jumping'),
          );
          expect(jumpingTile, findsOneWidget);
          await tester.ensureVisible(jumpingTile);
          await tester.tap(jumpingTile);
          expect(tappedSkillId, 'rider.mounted.jumping');

          final expansion = find.byKey(const Key('ridingMixEvidenceExpansion'));
          await tester.ensureVisible(expansion);
          await tester.tap(expansion);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          final dictButton = find.byKey(
            const Key('ridingMixDictionary_hunter_jumper'),
          );
          await tester.ensureVisible(dictButton);
          await tester.tap(dictButton);
          expect(dictionaryId, 'hunter_jumper');
        }
        await tester.binding.setSurfaceSize(null);
      },
    );

    testWidgets(
      'DictionaryPage Explore by Activity splits About vs Shared and labels Other meanings on grouped Optimum Time',
      (tester) async {
        final harness = await AppTestHarness.create();
        addTearDown(harness.close);
        final repo = _StubDictionaryRepo(
          seedEntries,
          firestore: FakeFirebaseFirestore(),
        );

        await tester.pumpWidget(
          BlocProvider<AppCubit>.value(
            value: harness.cubit,
            child: MaterialApp(
              theme: mainThemeDark,
              home: DictionaryPage(
                repository: repo,
                termOfTheWeekRepository: const _EmptyTermOfTheWeekRepo(),
                initialActivityId: 'hunter_jumper',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('dictionaryAboutActivityHeading')),
          findsOneWidget,
        );
        expect(find.textContaining('About Hunter / Jumper'), findsOneWidget);
        expect(
          find.byKey(const Key('dictionarySharedSkillsExpansion')),
          findsOneWidget,
        );
        // Coffin Jump (Eventing) must be excluded under Hunter / Jumper.
        expect(find.text('Coffin Jump'), findsNothing);

        // Opening Optimum Time with Hunter / Jumper active distinguishes
        // Jumping sense from Eventing sense under "Other meanings".
        await tester.pumpWidget(
          BlocProvider<AppCubit>.value(
            value: harness.cubit,
            child: MaterialApp(
              theme: mainThemeDark,
              home: DictionaryPage(
                slug: 'optimum-time',
                initialActivityId: 'hunter_jumper',
                repository: repo,
                termOfTheWeekRepository: const _EmptyTermOfTheWeekRepo(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('dictionaryGroupedSenses')), findsOneWidget);
        expect(
          find.byKey(const Key('dictionaryOtherMeaningsHeading')),
          findsOneWidget,
        );
        expect(find.text('1. Jumping'), findsOneWidget);
        expect(find.text('2. Eventing'), findsOneWidget);
      },
    );

    testWidgets(
      'Driving Dictionary activity filter surfaces Combined Driving terms without adding a ninth Riding Mix activity',
      (tester) async {
        expect(registry.discoveryActivities, hasLength(8));
        final harness = await AppTestHarness.create();
        addTearDown(harness.close);
        final repo = _StubDictionaryRepo(
          seedEntries,
          firestore: FakeFirebaseFirestore(),
        );
        await tester.pumpWidget(
          BlocProvider<AppCubit>.value(
            value: harness.cubit,
            child: MaterialApp(
              theme: mainThemeDark,
              home: DictionaryPage(
                repository: repo,
                termOfTheWeekRepository: const _EmptyTermOfTheWeekRepo(),
                initialActivityId: 'driving',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextField).first,
          'Combined Driving',
        );
        await tester.pumpAndSettle();
        expect(
          find.byWidgetPredicate(
            (w) => w is Text && w.data == 'Combined Driving',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('About Driving'), findsOneWidget);
      },
    );
  });
}
