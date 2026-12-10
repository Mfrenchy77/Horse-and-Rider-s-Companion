import 'package:database_repository/database_repository.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/sport_lenses/sport_lens_models.dart';

/// Strict raw self-assessment adapter so malformed/unknown state strings cannot
/// silently turn into `LEARNING` evidence.
LevelState? parseStrictMixLevelState(Object? raw) {
  if (raw is LevelState) {
    return raw == LevelState.LEARNING || raw == LevelState.PROFICIENT
        ? raw
        : null;
  }
  if (raw is String) {
    return switch (raw.trim().toUpperCase()) {
      'LEARNING' => LevelState.LEARNING,
      'PROFICIENT' => LevelState.PROFICIENT,
      _ => null,
    };
  }
  return null;
}

/// Validates a raw progress document map into strict `(level -> LevelState)`
/// entries, rejecting unknown levels, non-map values, and invalid states.
Map<DifficultyState, LevelState> extractStrictRawLevels(
  Map<String, dynamic> rawRecord,
) {
  final rawLevels = rawRecord['levels'];
  if (rawLevels is! Map) return const {};
  final validated = <DifficultyState, LevelState>{};
  for (final entry in rawLevels.entries) {
    final level = parseOptionalDifficulty(entry.key?.toString());
    if (level == null) continue;
    final value = entry.value;
    if (value is! Map) continue;
    final state = parseStrictMixLevelState(value['state']);
    if (state != null) {
      validated[level] = state;
    }
  }
  return validated;
}

/// Pure, deterministic Riding Mix derivation matching `Sport_Lenses_Design.md`.
///
/// - Enforces explicit profile loading, subject match, non-empty profile ID,
///   exact `loadedProfileKey == '${subject.name}:$profileDocId'`, and
///   authorization.
/// - Ignores instructor verification completely.
/// - Counts each recorded skill at most once (`mass = max(c[a,s])`,
///   distributed proportionally by `affinityWeight`).
/// - Foundations contribute `0` mix weight and never produce artificial slices.
RidingMixResult computeRidingMix({
  required SportLensRegistry registry,
  required SkillSubject subject,
  required String? profileDocId,
  required String? loadedProfileKey,
  required SkillProfileLoadStatus loadStatus,
  required bool authorized,
  required List<CurriculumSkill> skills,
  required Map<String, SkillProgressRecord> progressBySkillId,
  Map<String, Map<DifficultyState, LevelState>>? strictRawLevelsOverride,
}) {
  final trimmedId = profileDocId?.trim();
  final expectedKey = (trimmedId == null || trimmedId.isEmpty)
      ? null
      : '${subject.name}:$trimmedId';
  if (loadStatus != SkillProfileLoadStatus.loaded ||
      expectedKey == null ||
      loadedProfileKey != expectedKey ||
      !authorized) {
    return RidingMixResult.unavailable(
      registryVersion: registry.registryVersion,
    );
  }

  final skillById = {
    for (final skill in skills)
      if (skill.subject == subject &&
          skill.status == CurriculumSkillStatus.active)
        skill.id: skill,
  };

  final mixActivities = registry.mixActivities;
  final scores = <String, double>{
    for (final activity in mixActivities) activity.id: 0.0,
  };

  final foundationSkillIds = <String>{
    for (final activity in registry.activities)
      for (final item in activity.itemsForSubject(subject))
        if (item.tier == SportLensTier.foundation) item.skillId,
  };

  var recordedCount = 0;
  var foundationCount = 0;
  final evidence = <RidingMixSkillEvidence>[];
  final foundationSkills = <RidingMixSkillEvidence>[];
  final unmappedSkills = <RidingMixSkillEvidence>[];

  final recordIds = progressBySkillId.keys.toList()..sort();
  for (final skillId in recordIds) {
    final record = progressBySkillId[skillId];
    if (record == null) continue;
    final skill = skillById[skillId];
    if (skill == null ||
        record.subject != subject ||
        record.skillId != skillId) {
      continue;
    }

    final validLevels = <RidingMixLevelEvidence>[];
    for (final level in kOrderedDifficultyLevels) {
      if (!skill.levels.containsKey(level)) continue;
      final LevelState? explicitState;
      if (strictRawLevelsOverride != null) {
        // When an override map is supplied, missing entries fail closed rather
        // than falling back to lossily parsed records.
        explicitState = strictRawLevelsOverride[skillId]?[level];
      } else {
        final levelProgress = record.levels[level];
        explicitState =
            (levelProgress != null && levelProgress.hasExplicitValidState)
            ? parseStrictMixLevelState(levelProgress.state)
            : null;
      }
      if (explicitState != null) {
        validLevels.add(
          RidingMixLevelEvidence(level: level, state: explicitState),
        );
      }
    }
    if (validLevels.isEmpty) continue;

    recordedCount += 1;
    final isFoundation = foundationSkillIds.contains(skillId);
    if (isFoundation) {
      foundationCount += 1;
    }

    final links = <({String activityId, double credit, double raw})>[];
    for (final activity in mixActivities) {
      final item = activity.itemForSkill(subject, skillId);
      if (item == null || item.tier != SportLensTier.signature) continue;
      if (item.affinityWeight <= 0) continue;

      double? bestCredit;
      for (final levelEv in validLevels) {
        if (!item.creditedLevels.contains(levelEv.level)) continue;
        final levelWeight = registry.mix.levelCredit[levelEv.level];
        final stateWeight = registry.mix.creditForExplicitState(levelEv.state);
        if (levelWeight == null || stateWeight == null) continue;
        final product = levelWeight * stateWeight;
        if (bestCredit == null || product > bestCredit) {
          bestCredit = product;
        }
      }
      if (bestCredit == null || bestCredit <= 0) continue;
      links.add((
        activityId: activity.id,
        credit: bestCredit,
        raw: bestCredit * item.affinityWeight,
      ));
    }

    if (links.isEmpty) {
      final nonMixEvidence = RidingMixSkillEvidence(
        skill: skill,
        levels: List.unmodifiable(validLevels),
        mass: 0,
        activityIds: const [],
      );
      if (isFoundation) {
        foundationSkills.add(nonMixEvidence);
      } else {
        unmappedSkills.add(nonMixEvidence);
      }
      continue;
    }

    var mass = 0.0;
    var rawTotal = 0.0;
    for (final link in links) {
      if (link.credit > mass) mass = link.credit;
      rawTotal += link.raw;
    }
    if (rawTotal <= 0) continue;

    for (final link in links) {
      scores[link.activityId] =
          (scores[link.activityId] ?? 0.0) + mass * (link.raw / rawTotal);
    }

    evidence.add(
      RidingMixSkillEvidence(
        skill: skill,
        levels: List.unmodifiable(validLevels),
        mass: mass,
        activityIds: List.unmodifiable([
          for (final link in links) link.activityId,
        ]),
      ),
    );
  }

  if (evidence.isEmpty) {
    final RidingMixState emptyState;
    if (recordedCount == 0) {
      emptyState = RidingMixState.newProfile;
    } else if (foundationCount == recordedCount) {
      emptyState = RidingMixState.everydayHorsemanship;
    } else {
      emptyState = RidingMixState.unmapped;
    }
    return RidingMixResult(
      state: emptyState,
      registryVersion: registry.registryVersion,
      recordedSkillCount: recordedCount,
      unmappedSkillCount: unmappedSkills.length,
      foundationSkills: List.unmodifiable(foundationSkills),
      unmappedSkills: List.unmodifiable(unmappedSkills),
    );
  }

  final totalEvidence = scores.values.fold<double>(0, (a, b) => a + b);
  if (totalEvidence <= 0) {
    return RidingMixResult(
      state: RidingMixState.unmapped,
      registryVersion: registry.registryVersion,
      recordedSkillCount: recordedCount,
      unmappedSkillCount: unmappedSkills.length,
      foundationSkills: List.unmodifiable(foundationSkills),
      unmappedSkills: List.unmodifiable(unmappedSkills),
    );
  }

  final activityById = {for (final a in mixActivities) a.id: a};
  final shares = <RidingMixShare>[
    for (final entry in scores.entries)
      if (entry.value > 0 && activityById[entry.key] != null)
        RidingMixShare(
          activity: activityById[entry.key]!,
          evidence: entry.value,
          percent: 100.0 * entry.value / totalEvidence,
        ),
  ]..sort((a, b) => b.evidence.compareTo(a.evidence));

  evidence.sort((a, b) {
    final massCmp = b.mass.compareTo(a.mass);
    if (massCmp != 0) return massCmp;
    return a.skill.name.compareTo(b.skill.name);
  });

  return RidingMixResult(
    state: RidingMixState.mix,
    registryVersion: registry.registryVersion,
    earlyMix: evidence.length <= registry.mix.smallSampleMax,
    recordedSkillCount: recordedCount,
    distinctiveSkillCount: evidence.length,
    unmappedSkillCount: unmappedSkills.length,
    totalEvidence: totalEvidence,
    shares: List.unmodifiable(shares),
    evidence: List.unmodifiable(evidence),
    foundationSkills: List.unmodifiable(foundationSkills),
    unmappedSkills: List.unmodifiable(unmappedSkills),
  );
}

/// Public Skill Tree discovery filter for one activity and subject.
/// Requires zero profile reads.
List<CurriculumSkill> filterSkillsForActivity({
  required List<CurriculumSkill> skills,
  required SportLensActivity activity,
  required SkillSubject subject,
}) {
  final mappedIds = {
    for (final item in activity.itemsForSubject(subject)) item.skillId,
  };
  return skills
      .where(
        (s) =>
            s.subject == subject &&
            s.status == CurriculumSkillStatus.active &&
            mappedIds.contains(s.id),
      )
      .toList(growable: false);
}

/// Returns the mapped `creditedLevels` for a skill under an activity, or `null`
/// when the skill is not mapped for that activity.
List<DifficultyState>? creditedLevelsForActivitySkill({
  required SportLensActivity activity,
  required SkillSubject subject,
  required String skillId,
}) => activity.itemForSkill(subject, skillId)?.creditedLevels;

class ActivityDictionaryFilterResult {
  const ActivityDictionaryFilterResult({
    required this.aboutActivity,
    required this.sharedSkills,
  });

  final List<DictionaryEntry> aboutActivity;
  final List<DictionaryEntry> sharedSkills;

  Set<String> get eligibleIds => {
    for (final e in aboutActivity) e.id,
    for (final e in sharedSkills) e.id,
  };

  int get totalMeaningCount => aboutActivity.length + sharedSkills.length;
}

/// Filters **published meanings first**, before headword grouping.
///
/// - Exclusions (`excludeTermIds`, `excludeCategories`) always win.
/// - Category or explicit `termIds` matches go to `aboutActivity`.
/// - Skill-link-only matches go to `sharedSkills`.
/// - Unpublished drafts are always excluded.
ActivityDictionaryFilterResult filterDictionaryForActivity({
  required List<DictionaryEntry> entries,
  required SportLensActivity activity,
}) {
  final filter = activity.dictionary;
  final aboutActivity = <DictionaryEntry>[];
  final sharedSkills = <DictionaryEntry>[];
  final seen = <String>{};

  for (final entry in entries) {
    if (!entry.published) continue;
    if (!seen.add(entry.id)) continue;
    if (filter.excludeTermIds.contains(entry.id)) continue;
    final entryCategories = entry.strings('categories');
    if (entryCategories.any(filter.excludeCategories.contains)) continue;

    final isPrimary =
        filter.termIds.contains(entry.id) ||
        entryCategories.any(filter.categories.contains);
    if (isPrimary) {
      aboutActivity.add(entry);
      continue;
    }

    final entrySkillIds = entry.strings('skillIds');
    if (entrySkillIds.any(filter.skillIds.contains)) {
      sharedSkills.add(entry);
    }
  }

  return ActivityDictionaryFilterResult(
    aboutActivity: List.unmodifiable(aboutActivity),
    sharedSkills: List.unmodifiable(sharedSkills),
  );
}
