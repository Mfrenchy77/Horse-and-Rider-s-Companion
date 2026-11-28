import 'package:database_repository/database_repository.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';

/// Shared access and search/recommendation helpers backed by the published
/// Skill Tree 2.0 catalog without duplicating curriculum data.
class ResourceSkillCatalog {
  const ResourceSkillCatalog._();

  static final Expando<Future<List<CurriculumSkill>>> _inFlightByRepo =
      Expando<Future<List<CurriculumSkill>>>();
  static Future<List<CurriculumSkill>>? _bundledFallbackFuture;

  /// Loads active skills from [repository] (which reads Firestore V2 with
  /// bundled asset fallback), deduplicating concurrent reads per repository.
  static Future<List<CurriculumSkill>> loadActiveSkills({
    SkillTreeV2Repository? repository,
    Future<List<CurriculumSkill>> Function()? bundledLoader,
  }) async {
    Future<List<CurriculumSkill>> runLoad() async {
      var loaded = const <CurriculumSkill>[];
      if (repository != null) {
        try {
          loaded = await repository.fetchSkills();
        } catch (_) {
          loaded = const [];
        }
      }
      if (loaded.isEmpty) {
        loaded =
            await (bundledLoader?.call() ??
                const AssetCurriculumV2Loader().loadSkills());
      }
      final active =
          loaded.where((s) => s.status == CurriculumSkillStatus.active).toList()
            ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      return active;
    }

    if (bundledLoader != null) {
      return runLoad();
    }
    if (repository != null) {
      return _inFlightByRepo[repository] ??= runLoad();
    }
    return _bundledFallbackFuture ??= runLoad();
  }

  /// Adapts a canonical [CurriculumSkill] to the resource form's [Skill] view
  /// model while preserving the canonical V2 `id`.
  static Skill toLegacyCompatibleSkill(CurriculumSkill v2) {
    final firstLevel = v2.availableLevels.isNotEmpty
        ? v2.availableLevels.first
        : DifficultyState.Introductory;
    return Skill(
      id: v2.id,
      rider: v2.subject == SkillSubject.rider,
      position: v2.sortOrder,
      skillName: v2.name,
      lastEditBy: v2.updatedBy,
      description: v2.summary,
      lastEditDate: v2.updatedAt,
      category: v2.realm,
      difficulty: firstLevel,
      learningDescription: v2.levels[firstLevel]?.learning,
      proficientDescription: v2.levels[firstLevel]?.proficient,
    );
  }

  /// Returns an ordered list of UI-compatible [Skill]s from active V2 skills.
  static List<Skill> toSkillList(List<CurriculumSkill> v2Skills) =>
      v2Skills.map(toLegacyCompatibleSkill).toList(growable: false);

  /// Resolves stored [skillTreeIds] (both canonical V2 IDs and legacy IDs)
  /// against published [v2Skills], falling back to [legacySkills] when needed.
  static List<Skill> resolveSkillsForResource({
    required List<String> skillTreeIds,
    required List<CurriculumSkill> v2Skills,
    List<Skill?> legacySkills = const [],
  }) {
    if (skillTreeIds.isEmpty) return const [];
    final v2ByLookupId = <String, CurriculumSkill>{};
    for (final v2 in v2Skills) {
      for (final id in v2.allResourceLookupIds) {
        if (id.isNotEmpty) {
          v2ByLookupId.putIfAbsent(id, () => v2);
        }
      }
    }
    final legacyById = <String, Skill>{
      for (final skill in legacySkills.whereType<Skill>())
        if (skill.id.isNotEmpty) skill.id: skill,
    };

    final resolved = <Skill>[];
    final seenIds = <String>{};
    for (final rawId in skillTreeIds) {
      final id = rawId.trim();
      if (id.isEmpty) continue;
      final v2 = v2ByLookupId[id];
      if (v2 != null) {
        if (seenIds.add(v2.id)) {
          resolved.add(toLegacyCompatibleSkill(v2));
        }
        continue;
      }
      final legacy = legacyById[id];
      if (legacy != null && seenIds.add(legacy.id)) {
        resolved.add(legacy);
      }
    }
    return resolved;
  }

  /// Merges active V2 skills with any extra legacy skills already linked on an
  /// edited resource that are not represented by a V2 mapping.
  static List<Skill> mergeCatalogWithLegacySelection({
    required List<CurriculumSkill> v2Skills,
    required List<Skill?> legacySelection,
  }) {
    final v2LookupIds = <String>{
      for (final v2 in v2Skills) ...v2.allResourceLookupIds,
    };
    final result = toSkillList(v2Skills).toList();
    final seen = {for (final s in result) s.id};
    for (final skill in legacySelection.whereType<Skill>()) {
      if (skill.id.isEmpty || v2LookupIds.contains(skill.id)) continue;
      if (seen.add(skill.id)) {
        result.add(skill);
      }
    }
    return result;
  }

  /// Accent- and case-insensitive search over skill names, subjects, realms,
  /// V2 aliases, summaries, and component titles.
  static bool matchesSearch(
    Skill skill,
    String query, {
    Map<String, CurriculumSkill> v2ById = const {},
  }) {
    final q = normalizeSearchText(query);
    if (q.isEmpty) return true;
    if (normalizeSearchText(skill.skillName).contains(q)) return true;
    final subjectText = skill.rider ? 'rider' : 'horse';
    final realmText = normalizeSearchText(
      skill.category.name.replaceAll('_', ' '),
    );
    if (subjectText.contains(q) || realmText.contains(q)) return true;

    final v2 = v2ById[skill.id];
    if (v2 != null) {
      if (v2.matchesQuery(query)) return true;
      if (normalizeSearchText(v2.summary).contains(q)) return true;
    }
    return false;
  }

  static const Set<String> _stopwords = {
    'the',
    'and',
    'for',
    'with',
    'this',
    'that',
    'from',
    'when',
    'where',
    'how',
    'why',
    'what',
    'your',
    'you',
    'are',
    'into',
    'both',
    'course',
    'lesson',
    'video',
    'article',
    'guide',
    'page',
    'project',
    'brief',
    'horse',
    'horses',
    'rider',
    'riders',
    'riding',
    'equine',
    'equestrian',
    'http',
    'https',
    'www',
    'com',
    'org',
    'net',
    'html',
    'in',
    'on',
    'at',
    'to',
    'of',
    'a',
    'an',
  };

  static String _tokenizeForPhrase(String input) {
    final normalized = normalizeSearchText(input)
        .replaceAll(RegExp('[^a-z0-9]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return normalized;
  }

  static Set<String> _meaningfulWords(String phraseText) {
    if (phraseText.isEmpty) return const {};
    return phraseText
        .split(' ')
        .where((w) => w.length >= 3 && !_stopwords.contains(w))
        .toSet();
  }

  /// Recommends relevant genuine skills from [availableSkills] based on
  /// extracted/entered [title], [description], [url], and [siteName].
  ///
  /// Never invents skills or mutates selection automatically.
  static List<Skill> suggestRelatedSkills({
    required List<Skill> availableSkills,
    required Map<String, CurriculumSkill> v2ById,
    required Set<String> selectedSkillIds,
    required String title,
    required String description,
    required String url,
    String siteName = '',
    int limit = 4,
  }) {
    if (availableSkills.isEmpty) return const [];
    final titlePhrase = _tokenizeForPhrase(title);
    final combinedPhrase = _tokenizeForPhrase(
      '$title $description $url $siteName',
    );
    if (combinedPhrase.length < 3) return const [];
    final contentWords = _meaningfulWords(combinedPhrase);
    final paddedTitle = ' $titlePhrase ';
    final paddedCombined = ' $combinedPhrase ';

    final scored = <({Skill skill, int score})>[];
    for (final skill in availableSkills) {
      if (skill.id.isEmpty || selectedSkillIds.contains(skill.id)) continue;
      final v2 = v2ById[skill.id];
      final rawName = v2?.name ?? skill.skillName;
      final cleanNamePhrase = _tokenizeForPhrase(
        rawName.replaceAll(RegExp(r'\([^)]*\)'), ' '),
      );
      final nameWords = _meaningfulWords(cleanNamePhrase);
      final aliasPhrases = [
        for (final alias in v2?.aliases ?? const <String>[])
          _tokenizeForPhrase(alias.replaceAll(RegExp(r'\([^)]*\)'), ' ')),
      ]..removeWhere((p) => p.length < 3);

      var score = 0;
      if (cleanNamePhrase.length >= 4 &&
          paddedCombined.contains(' $cleanNamePhrase ')) {
        score += 12;
        if (paddedTitle.contains(' $cleanNamePhrase ')) {
          score += 5;
        }
      }

      for (final alias in aliasPhrases) {
        if (paddedCombined.contains(' $alias ')) {
          score += 9;
          if (paddedTitle.contains(' $alias ')) {
            score += 4;
          }
          break;
        }
      }

      for (final word in nameWords) {
        if (contentWords.contains(word)) {
          score += 4;
        }
      }

      for (final alias in aliasPhrases) {
        final aliasWords = _meaningfulWords(alias);
        var matchedAliasWords = 0;
        for (final word in aliasWords) {
          if (contentWords.contains(word)) matchedAliasWords++;
        }
        if (matchedAliasWords > 0) {
          score += matchedAliasWords * 2;
          break;
        }
      }

      if (score > 0 && v2 != null) {
        final summaryWords = _meaningfulWords(_tokenizeForPhrase(v2.summary));
        for (final word in contentWords) {
          if (summaryWords.contains(word)) score += 1;
        }
      }

      if (score >= 8) {
        scored.add((skill: skill, score: score));
      }
    }

    scored.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      if (a.skill.rider != b.skill.rider) return a.skill.rider ? -1 : 1;
      return a.skill.position.compareTo(b.skill.position);
    });

    return scored.take(limit).map((e) => e.skill).toList(growable: false);
  }
}
