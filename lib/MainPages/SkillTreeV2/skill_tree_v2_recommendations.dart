import 'package:database_repository/database_repository.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_helpers.dart';

enum SkillTreeLandingMode { start, continuePracticing, tryNext }

typedef SkillTreeLandingSuggestion = ({
  CurriculumSkill skill,
  DifficultyState level,
  String cue,
});

class SkillTreeLandingSuggestions {
  const SkillTreeLandingSuggestions({
    required this.mode,
    this.primary,
    this.discovery = const [],
  });

  final SkillTreeLandingMode mode;
  final SkillTreeLandingSuggestion? primary;
  final List<SkillTreeLandingSuggestion> discovery;
}

typedef _RecordedLevel = ({
  CurriculumSkill skill,
  DifficultyState level,
  DateTime? skillUpdatedAt,
  DateTime? levelUpdatedAt,
});

/// Selects relevant, available skill levels from the active profile's data.
SkillTreeLandingSuggestions buildSkillTreeLandingSuggestions({
  required SkillSubject subject,
  required List<CurriculumSkill> skills,
  required Map<String, SkillProgressRecord> progressBySkillId,
  required Map<String, SkillVerificationRecord> verificationsBySkillId,
  required int Function(CurriculumSkill) linkedResourceCount,
}) {
  final realms = realmsForSubject(subject);
  final availableSkills = skills.where((skill) {
    return skill.subject == subject &&
        skill.status == CurriculumSkillStatus.active &&
        realms.contains(skill.realm) &&
        kOrderedDifficultyLevels.any(skill.hasLevel);
  }).toList()..sort(_compareSkills);

  final learning = <_RecordedLevel>[];
  final completed = <_RecordedLevel>[];
  for (final skill in availableSkills) {
    final record = progressBySkillId[skill.id];
    final progress = record?.subject == subject ? record : null;
    final verification = verificationsBySkillId[skill.id];
    for (final level in kOrderedDifficultyLevels.where(skill.hasLevel)) {
      final self = progress?.levels[level];
      final verified = verification?.levels[level];
      if (verified != null ||
          self?.state == LevelState.PROFICIENT ||
          self?.state == LevelState.VERIFIED) {
        completed.add((
          skill: skill,
          level: level,
          skillUpdatedAt: progress?.updatedAt ?? verification?.updatedAt,
          levelUpdatedAt: self?.updatedAt ?? verified?.verifiedAt,
        ));
      } else if (self?.state == LevelState.LEARNING) {
        learning.add((
          skill: skill,
          level: level,
          skillUpdatedAt: progress?.updatedAt,
          levelUpdatedAt: self?.updatedAt,
        ));
      }
    }
  }

  if (learning.isNotEmpty) {
    learning.sort(_compareRecordedLevels);
    final latest = learning.first;
    return SkillTreeLandingSuggestions(
      mode: SkillTreeLandingMode.continuePracticing,
      primary: (
        skill: latest.skill,
        level: latest.level,
        cue: 'This level is marked Learning.',
      ),
    );
  }

  if (completed.isEmpty) {
    return SkillTreeLandingSuggestions(
      mode: SkillTreeLandingMode.start,
      primary: _starter(subject, availableSkills),
      discovery: _discoverySkills(realms, availableSkills),
    );
  }

  completed.sort(_compareRecordedLevels);
  return SkillTreeLandingSuggestions(
    mode: SkillTreeLandingMode.tryNext,
    primary: _nextStep(availableSkills, completed, linkedResourceCount),
  );
}

SkillTreeLandingSuggestion? _starter(
  SkillSubject subject,
  List<CurriculumSkill> skills,
) {
  final id = subject == SkillSubject.rider
      ? 'rider.husbandry.health_monitoring'
      : 'horse.in_hand.standing_quietly';
  final introductorySkills = skills.where(
    (skill) => skill.hasLevel(DifficultyState.Introductory),
  );
  final preferred = introductorySkills.where((skill) => skill.id == id);
  final skill =
      preferred.firstOrNull ??
      introductorySkills.firstOrNull ??
      skills.firstOrNull;
  if (skill == null) return null;

  return (
    skill: skill,
    level: kOrderedDifficultyLevels.firstWhere(skill.hasLevel),
    cue: skill.id == id
        ? switch (subject) {
            SkillSubject.rider =>
              'Get to know how your horse usually eats, moves, and behaves.',
            SkillSubject.horse =>
              'Practice standing calmly for everyday handling and care.',
          }
        : skill.summary,
  );
}

List<SkillTreeLandingSuggestion> _discoverySkills(
  List<SkillCategory> realms,
  List<CurriculumSkill> skills,
) {
  final byRealm = <SkillCategory, List<SkillTreeLandingSuggestion>>{};
  var longestList = 0;
  for (final skill in skills) {
    final level = kOrderedDifficultyLevels.reversed
        .where((level) => level != DifficultyState.Introductory)
        .where(skill.hasLevel)
        .firstOrNull;
    if (level == null) continue;
    final list = byRealm.putIfAbsent(skill.realm, () => [])
      ..add((skill: skill, level: level, cue: skill.summary));
    if (list.length > longestList) longestList = list.length;
  }

  // Rotate categories between suggestions so the first few choices are varied.
  return [
    for (var index = 0; index < longestList; index++)
      for (final realm in realms)
        if (index < (byRealm[realm]?.length ?? 0)) byRealm[realm]![index],
  ];
}

SkillTreeLandingSuggestion? _nextStep(
  List<CurriculumSkill> skills,
  List<_RecordedLevel> completed,
  int Function(CurriculumSkill) linkedResourceCount,
) {
  final highestBySkill = <String, DifficultyState>{};
  for (final entry in completed) {
    final current = highestBySkill[entry.skill.id];
    if (current == null || entry.level.index > current.index) {
      highestBySkill[entry.skill.id] = entry.level;
    }
  }
  for (final entry in completed) {
    final highest = highestBySkill[entry.skill.id]!;
    final nextLevel = kOrderedDifficultyLevels
        .skip(kOrderedDifficultyLevels.indexOf(highest) + 1)
        .where(entry.skill.hasLevel)
        .firstOrNull;
    if (nextLevel != null) {
      return (
        skill: entry.skill,
        level: nextLevel,
        cue:
            'Next level after ${entry.skill.name} · '
            '${difficultyDisplayLabel(highest)}',
      );
    }
  }

  final unstarted = skills
      .where((skill) => !highestBySkill.containsKey(skill.id))
      .toList();
  final relatedSources = <String, String>{};
  for (final entry in completed) {
    final relatedIds = {
      ...?entry.skill.learningGuide?.relatedSkillIds,
      for (final link in entry.skill.relatedSkills) link.skillId,
    };
    for (final id in relatedIds) {
      relatedSources.putIfAbsent(id, () => entry.skill.name);
    }
  }
  final related = unstarted
      .where((skill) => relatedSources.containsKey(skill.id))
      .toList();
  final resourceCounts = {
    for (final skill in related) skill.id: linkedResourceCount(skill),
  };
  related.sort((a, b) {
    final introOrder = _preferTrue(
      a.hasLevel(DifficultyState.Introductory),
      b.hasLevel(DifficultyState.Introductory),
    );
    if (introOrder != 0) return introOrder;
    final resourceOrder = _preferTrue(
      resourceCounts[a.id]! > 0,
      resourceCounts[b.id]! > 0,
    );
    return resourceOrder != 0 ? resourceOrder : _compareSkills(a, b);
  });

  final skill = related.firstOrNull ?? unstarted.firstOrNull;
  if (skill == null) return null;
  final source = relatedSources[skill.id];
  return (
    skill: skill,
    level: kOrderedDifficultyLevels.firstWhere(skill.hasLevel),
    cue: source == null
        ? 'Another skill you can explore when it suits you.'
        : 'Pairs well with $source',
  );
}

int _compareSkills(CurriculumSkill a, CurriculumSkill b) {
  final bySortOrder = a.sortOrder.compareTo(b.sortOrder);
  return bySortOrder != 0 ? bySortOrder : a.id.compareTo(b.id);
}

int _preferTrue(bool a, bool b) => a == b ? 0 : (a ? -1 : 1);

int _newestFirst(DateTime? a, DateTime? b) {
  if (a == null) return b == null ? 0 : 1;
  return b == null ? -1 : b.compareTo(a);
}

int _compareRecordedLevels(_RecordedLevel a, _RecordedLevel b) {
  final bySkillDate = _newestFirst(
    a.skillUpdatedAt ?? a.levelUpdatedAt,
    b.skillUpdatedAt ?? b.levelUpdatedAt,
  );
  if (bySkillDate != 0) return bySkillDate;
  final byLevelDate = _newestFirst(a.levelUpdatedAt, b.levelUpdatedAt);
  if (byLevelDate != 0) return byLevelDate;
  final bySkill = _compareSkills(a.skill, b.skill);
  return bySkill != 0 ? bySkill : a.level.index.compareTo(b.level.index);
}
