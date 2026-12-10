import 'package:database_repository/database_repository.dart';
import 'package:equatable/equatable.dart';

enum SportLensTier { signature, foundation }

enum RidingMixState {
  unavailable,
  newProfile,
  everydayHorsemanship,
  unmapped,
  mix,
}

enum SkillProfileLoadStatus { idle, loading, loaded, error }

class SportLensMixConfig extends Equatable {
  const SportLensMixConfig({
    required this.learningCredit,
    required this.proficientCredit,
    required this.levelCredit,
    required this.foundationCredit,
    required this.verificationCredit,
    required this.smallSampleMax,
  });

  factory SportLensMixConfig.fromJson(Map<String, dynamic> json) {
    final stateCredit =
        json['stateCredit'] as Map<dynamic, dynamic>? ?? const {};
    final rawLevelCredit =
        json['levelCredit'] as Map<dynamic, dynamic>? ?? const {};
    return SportLensMixConfig(
      learningCredit: (stateCredit['LEARNING'] as num?)?.toDouble() ?? 0.35,
      proficientCredit: (stateCredit['PROFICIENT'] as num?)?.toDouble() ?? 1.0,
      levelCredit: {
        for (final entry in rawLevelCredit.entries)
          if (parseOptionalDifficulty(entry.key as String?) case final level?)
            level: (entry.value as num).toDouble(),
      },
      foundationCredit: (json['foundationCredit'] as num?)?.toDouble() ?? 0.0,
      verificationCredit:
          (json['verificationCredit'] as num?)?.toDouble() ?? 0.0,
      smallSampleMax: (json['smallSampleMax'] as num?)?.toInt() ?? 2,
    );
  }

  final double learningCredit;
  final double proficientCredit;
  final Map<DifficultyState, double> levelCredit;
  final double foundationCredit;
  final double verificationCredit;
  final int smallSampleMax;

  double? creditForExplicitState(LevelState? state) => switch (state) {
    LevelState.LEARNING => learningCredit,
    LevelState.PROFICIENT => proficientCredit,
    _ => null,
  };

  @override
  List<Object?> get props => [
    learningCredit,
    proficientCredit,
    levelCredit,
    foundationCredit,
    verificationCredit,
    smallSampleMax,
  ];
}

class SportLensSkillItem extends Equatable {
  const SportLensSkillItem({
    required this.skillId,
    required this.creditedLevels,
    required this.tier,
    required this.affinityWeight,
    required this.reason,
  });

  factory SportLensSkillItem.fromJson(Map<String, dynamic> json) {
    final levels = <DifficultyState>[];
    for (final raw in json['creditedLevels'] as List<dynamic>? ?? const []) {
      final parsed = parseOptionalDifficulty(raw as String?);
      if (parsed != null) levels.add(parsed);
    }
    return SportLensSkillItem(
      skillId: json['skillId'] as String? ?? '',
      creditedLevels: List.unmodifiable(levels),
      tier: (json['tier'] as String?) == 'signature'
          ? SportLensTier.signature
          : SportLensTier.foundation,
      affinityWeight: (json['affinityWeight'] as num?)?.toDouble() ?? 0.0,
      reason: json['reason'] as String? ?? '',
    );
  }

  final String skillId;
  final List<DifficultyState> creditedLevels;
  final SportLensTier tier;
  final double affinityWeight;
  final String reason;

  @override
  List<Object?> get props => [
    skillId,
    creditedLevels,
    tier,
    affinityWeight,
    reason,
  ];
}

class SportLensDictionaryFilter extends Equatable {
  const SportLensDictionaryFilter({
    required this.categories,
    required this.skillIds,
    required this.termIds,
    required this.excludeCategories,
    required this.excludeTermIds,
  });

  factory SportLensDictionaryFilter.fromJson(Map<String, dynamic> json) {
    Set<String> strSet(String key) => {
      for (final item in json[key] as List<dynamic>? ?? const [])
        if (item is String && item.trim().isNotEmpty) item.trim(),
    };
    return SportLensDictionaryFilter(
      categories: Set.unmodifiable(strSet('categories')),
      skillIds: Set.unmodifiable(strSet('skillIds')),
      termIds: Set.unmodifiable(strSet('termIds')),
      excludeCategories: Set.unmodifiable(strSet('excludeCategories')),
      excludeTermIds: Set.unmodifiable(strSet('excludeTermIds')),
    );
  }

  final Set<String> categories;
  final Set<String> skillIds;
  final Set<String> termIds;
  final Set<String> excludeCategories;
  final Set<String> excludeTermIds;

  @override
  List<Object?> get props => [
    categories,
    skillIds,
    termIds,
    excludeCategories,
    excludeTermIds,
  ];
}

class SportLensActivity extends Equatable {
  const SportLensActivity({
    required this.id,
    required this.label,
    required this.discoveryEnabled,
    required this.mixEnabled,
    required this.coverageNote,
    required this.riderItems,
    required this.horseItems,
    required this.dictionary,
  });

  factory SportLensActivity.fromJson(Map<String, dynamic> json) {
    final subjects = json['subjects'] as Map<dynamic, dynamic>? ?? const {};
    List<SportLensSkillItem> parseSubject(String key) {
      final block = subjects[key] as Map<dynamic, dynamic>? ?? const {};
      final rawItems = block['items'] as List<dynamic>? ?? const [];
      return List.unmodifiable([
        for (final raw in rawItems.whereType<Map<dynamic, dynamic>>())
          SportLensSkillItem.fromJson(raw.cast<String, dynamic>()),
      ]);
    }

    final rawDict = json['dictionary'] as Map<dynamic, dynamic>? ?? const {};
    return SportLensActivity(
      id: json['id'] as String? ?? '',
      label: json['label'] as String? ?? '',
      discoveryEnabled: json['discoveryEnabled'] as bool? ?? true,
      mixEnabled: json['mixEnabled'] as bool? ?? true,
      coverageNote: json['coverageNote'] as String? ?? '',
      riderItems: parseSubject('rider'),
      horseItems: parseSubject('horse'),
      dictionary: SportLensDictionaryFilter.fromJson(
        rawDict.cast<String, dynamic>(),
      ),
    );
  }

  final String id;
  final String label;
  final bool discoveryEnabled;
  final bool mixEnabled;
  final String coverageNote;
  final List<SportLensSkillItem> riderItems;
  final List<SportLensSkillItem> horseItems;
  final SportLensDictionaryFilter dictionary;

  List<SportLensSkillItem> itemsForSubject(SkillSubject subject) =>
      subject == SkillSubject.horse ? horseItems : riderItems;

  SportLensSkillItem? itemForSkill(SkillSubject subject, String skillId) {
    for (final item in itemsForSubject(subject)) {
      if (item.skillId == skillId) return item;
    }
    return null;
  }

  @override
  List<Object?> get props => [
    id,
    label,
    discoveryEnabled,
    mixEnabled,
    coverageNote,
    riderItems,
    horseItems,
    dictionary,
  ];
}

class SportLensRegistry extends Equatable {
  const SportLensRegistry({
    required this.schemaVersion,
    required this.registryVersion,
    required this.mix,
    required this.activities,
  });

  factory SportLensRegistry.fromJson(Map<String, dynamic> json) {
    final rawActivities = json['activities'] as List<dynamic>? ?? const [];
    final rawMix = json['mix'] as Map<dynamic, dynamic>? ?? const {};
    return SportLensRegistry(
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
      registryVersion: json['registryVersion'] as String? ?? '1.0.0',
      mix: SportLensMixConfig.fromJson(rawMix.cast<String, dynamic>()),
      activities: List.unmodifiable([
        for (final raw in rawActivities.whereType<Map<dynamic, dynamic>>())
          SportLensActivity.fromJson(raw.cast<String, dynamic>()),
      ]),
    );
  }

  final int schemaVersion;
  final String registryVersion;
  final SportLensMixConfig mix;
  final List<SportLensActivity> activities;

  List<SportLensActivity> get discoveryActivities =>
      activities.where((a) => a.discoveryEnabled).toList(growable: false);

  List<SportLensActivity> get mixActivities =>
      activities.where((a) => a.mixEnabled).toList(growable: false);

  SportLensActivity? activityById(String? id) {
    if (id == null || id.trim().isEmpty) return null;
    for (final activity in activities) {
      if (activity.id == id) return activity;
    }
    return null;
  }

  @override
  List<Object?> get props => [schemaVersion, registryVersion, mix, activities];
}

class RidingMixLevelEvidence extends Equatable {
  const RidingMixLevelEvidence({required this.level, required this.state});

  final DifficultyState level;
  final LevelState state;

  @override
  List<Object?> get props => [level, state];
}

class RidingMixSkillEvidence extends Equatable {
  const RidingMixSkillEvidence({
    required this.skill,
    required this.levels,
    required this.mass,
    required this.activityIds,
  });

  final CurriculumSkill skill;
  final List<RidingMixLevelEvidence> levels;
  final double mass;
  final List<String> activityIds;

  @override
  List<Object?> get props => [skill.id, levels, mass, activityIds];
}

class RidingMixShare extends Equatable {
  const RidingMixShare({
    required this.activity,
    required this.evidence,
    required this.percent,
  });

  final SportLensActivity activity;
  final double evidence;

  /// Full-precision percentage in `(0, 100]`.
  final double percent;

  String get displayPercent {
    if (percent > 0 && percent < 0.5) return '<1%';
    final rounded = percent.toStringAsFixed(1);
    return '$rounded%';
  }

  @override
  List<Object?> get props => [activity.id, evidence, percent];
}

class RidingMixResult extends Equatable {
  const RidingMixResult({
    required this.state,
    required this.registryVersion,
    this.earlyMix = false,
    this.recordedSkillCount = 0,
    this.distinctiveSkillCount = 0,
    this.unmappedSkillCount = 0,
    this.totalEvidence = 0,
    this.shares = const [],
    this.evidence = const [],
    this.foundationSkills = const [],
    this.unmappedSkills = const [],
  });

  const RidingMixResult.unavailable({required String registryVersion})
    : this(
        state: RidingMixState.unavailable,
        registryVersion: registryVersion,
      );

  final RidingMixState state;
  final String registryVersion;
  final bool earlyMix;
  final int recordedSkillCount;
  final int distinctiveSkillCount;
  final int unmappedSkillCount;
  final double totalEvidence;
  final List<RidingMixShare> shares;
  final List<RidingMixSkillEvidence> evidence;
  final List<RidingMixSkillEvidence> foundationSkills;
  final List<RidingMixSkillEvidence> unmappedSkills;

  @override
  List<Object?> get props => [
    state,
    registryVersion,
    earlyMix,
    recordedSkillCount,
    distinctiveSkillCount,
    unmappedSkillCount,
    totalEvidence,
    shares,
    evidence,
    foundationSkills,
    unmappedSkills,
  ];
}
