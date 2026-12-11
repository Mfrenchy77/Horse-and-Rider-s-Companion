import 'package:database_repository/database_repository.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';

/// Shared access and search/recommendation helpers backed by the published
/// Skill Tree 2.0 catalog without duplicating curriculum data.
class ResourceSkillCatalog {
  const ResourceSkillCatalog._();

  static final Expando<Future<List<CurriculumSkill>>> _inFlightByRepo =
      Expando<Future<List<CurriculumSkill>>>();
  static final Expando<List<CurriculumSkill>> _resolvedByRepo =
      Expando<List<CurriculumSkill>>();
  static Future<List<CurriculumSkill>>? _bundledFallbackFuture;
  static List<CurriculumSkill>? _resolvedBundledFallback;

  /// Returns already-loaded active skills synchronously for [repository] so
  /// recycled list cards render their skill chips on the first frame without
  /// layout jumps while scrolling.
  static List<CurriculumSkill>? peekActiveSkills({
    SkillTreeV2Repository? repository,
  }) {
    if (repository != null) {
      return _resolvedByRepo[repository];
    }
    return _resolvedBundledFallback;
  }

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
      if (bundledLoader == null) {
        if (repository != null) {
          _resolvedByRepo[repository] = active;
        } else {
          _resolvedBundledFallback = active;
        }
      }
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
    if (matchesSearchPhrase(skill.skillName, query)) return true;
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
    // Generic verbs, connectors, and barn/site filler that must not trigger
    // isolated single-word skill recommendations.
    'contact',
    'training',
    'train',
    'skill',
    'skills',
    'exercise',
    'exercises',
    'tip',
    'tips',
    'help',
    'improve',
    'improving',
    'better',
    'good',
    'great',
    'best',
    'learn',
    'learning',
    'work',
    'working',
    'basic',
    'basics',
    'understanding',
    'post',
    'posts',
    'blog',
    'facebook',
    'instagram',
    'youtube',
    'watch',
    'read',
    'more',
    'about',
    'make',
    'making',
    'use',
    'using',
    'build',
    'building',
    'develop',
    'developing',
    'keep',
    'keeping',
    'move',
    'moving',
    'control',
    'position',
    'manner',
    'manners',
    'care',
    'daily',
    'check',
    'safe',
    'safety',
    'handle',
    'handling',
    'under',
    'saddle',
    'hand',
    'ground',
    'line',
    'body',
    'over',
    'through',
    'back',
    'turn',
    'time',
    'step',
    'steps',
    'way',
    'ways',
    'today',
    'new',
    'open',
    'house',
    'schedule',
    'tour',
    'camp',
    'barn',
    'farm',
    'photo',
    'pasture',
    'grazing',
    'cues',
    'longing',
  };

  /// Context qualifiers stripped only as disambiguators, never as concepts.
  static const Set<String> _contextQualifiers = {
    'under saddle',
    'mounted',
    'in hand',
    'from the ground',
    'horse',
    'rider',
  };

  /// Single-word skill names that are too common in everyday writing to fire on
  /// a lone passing mention in a description.
  static const Set<String> _genericSingleWordNames = {
    'walk',
    'trot',
    'canter',
    'leading',
    'feeding',
    'transitions',
    'grooming',
  };

  /// Unambiguous single-word aliases strong enough to recommend on their own.
  static const Set<String> _strongSingleWordAliases = {
    'lope',
    'jog',
    'footfalls',
    'habituation',
    'generalization',
    'shaping',
    'garrocha',
    'serpentine',
    'deworming',
    'mucking',
    'rugging',
    'reculer',
    'lunging',
    'tpr',
    'travers',
    'sidepass',
  };

  /// Concept phrases mapped strictly to existing canonical Skill Tree V2 IDs.
  /// Never invents new IDs; ignored unless the target skill exists in catalog.
  static const Map<String, List<String>> _curatedConceptPhrasesBySkillId = {
    'rider.theory.training_pyramid': [
      'contact and connection',
      'connection and contact',
      'elastic contact',
      'rein contact',
      'steady contact',
      'soft contact',
      'light contact',
      'honest contact',
      'on the bit',
      'throughness',
      'scales of training',
      'german training scale',
      'dressage training scale',
    ],
    'rider.theory.understanding_rider_aids': [
      'rein aids',
      'leg aids',
      'seat aids',
      'hand aids',
      'riding aids',
      'half halt aids',
    ],
    'rider.in_hand.longeing': ['lunge line', 'longe line', 'lungeing'],
    'horse.in_hand.longeing': ['lunge line', 'longe line', 'lungeing'],
  };

  static String _tokenizeForPhrase(String input) {
    final normalized = normalizeSearchText(input)
        .replaceAll(RegExp(r"['’]s\b"), ' ')
        .replaceAll(RegExp('[^a-z0-9]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return normalized.replaceAll('side pass', 'sidepass');
  }

  static String _stemToken(String word) {
    if (word == 'lungeing' ||
        word == 'lunging' ||
        word == 'longeing' ||
        word == 'lunge' ||
        word == 'longe') {
      return 'longe';
    }
    if (word == 'hooves') return 'hoof';
    if (word == 'bandaging') return 'bandage';
    if (word == 'blanketing') return 'blanket';
    if (word == 'grooming') return 'groom';
    if (word == 'mounting') return 'mount';
    if (word == 'dismounting') return 'dismount';
    if (word == 'loading') return 'load';
    if (word == 'leading') return 'lead';
    if (word == 'yielding') return 'yield';
    if (word == 'walking') return 'walk';
    if (word == 'trotting') return 'trot';
    if (word == 'cantering') return 'canter';
    if (word == 'jogging') return 'jog';
    if (word == 'halting') return 'halt';
    if (word == 'wrapping') return 'wrap';
    if (word == 'bending') return 'bend';
    if (word == 'flexing') return 'flex';
    if (word == 'steering') return 'steer';
    if (word == 'sidepassing') return 'sidepass';
    if (word == 'backing') return 'back';
    if (word == 'balancing') return 'balance';
    if (word == 'rebalancing') return 'rebalance';
    if (word.length >= 6 && word.endsWith('ing')) {
      final stem = word.substring(0, word.length - 3);
      if (stem.length >= 3 && stem[stem.length - 1] == stem[stem.length - 2]) {
        return stem.substring(0, stem.length - 1);
      }
      return stem;
    }
    if (word.length >= 5 && word.endsWith('ies')) {
      return '${word.substring(0, word.length - 3)}y';
    }
    if (word.length >= 4 &&
        word.endsWith('s') &&
        !word.endsWith('ss') &&
        !word.endsWith('us') &&
        !word.endsWith('is') &&
        word != 'this' &&
        word != 'does' &&
        word != 'goes') {
      return word.substring(0, word.length - 1);
    }
    return word;
  }

  static String _stemPhrase(String phrase) {
    if (phrase.isEmpty) return '';
    return phrase.split(' ').map(_stemToken).join(' ');
  }

  static String _urlSlugText(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return '';
    final parsed = Uri.tryParse(trimmed);
    if (parsed != null && parsed.hasScheme && parsed.pathSegments.isNotEmpty) {
      final parts = [...parsed.pathSegments, ...parsed.queryParameters.values];
      return _tokenizeForPhrase(parts.join(' '));
    }
    return _tokenizeForPhrase(trimmed);
  }

  static Set<String> _meaningfulWords(String phraseText) {
    if (phraseText.isEmpty) return const {};
    return phraseText
        .split(' ')
        .where((w) => w.length >= 3 && !_stopwords.contains(w))
        .toSet();
  }

  static Set<String> _stemmedMeaningfulWords(String phraseText) {
    if (phraseText.isEmpty) return const {};
    return _meaningfulWords(phraseText).map(_stemToken).toSet();
  }

  static bool _containsPhrase(
    String paddedExact,
    String paddedStemmed,
    String phrase,
  ) {
    if (phrase.isEmpty) return false;
    if (paddedExact.contains(' $phrase ')) return true;
    final stemmed = _stemPhrase(phrase);
    return stemmed.isNotEmpty && paddedStemmed.contains(' $stemmed ');
  }

  /// Recommends relevant existing Skill Tree V2 skills based on extracted or
  /// entered Resource metadata.
  ///
  /// Prioritizes:
  /// 1. Exact skill-name matches (supporting safe inflections/plurals)
  /// 2. Known Skill Tree V2 aliases and non-qualifier parentheticals
  /// 3. Compound skill-name concepts, component titles, and curated concept
  ///    phrases mapped strictly to existing V2 IDs
  /// 4. Weighted multi-keyword overlap (ignoring isolated common words)
  ///
  /// Never invents skill IDs or mutates selection automatically.
  static List<Skill> suggestRelatedSkills({
    required List<Skill> availableSkills,
    required Map<String, CurriculumSkill> v2ById,
    required Set<String> selectedSkillIds,
    required String title,
    required String description,
    required String url,
    String siteName = '',
    ResourceType? resourceType,
    String metadataTitle = '',
    String metadataDescription = '',
    String metadataSiteName = '',
    int limit = 5,
  }) {
    if (availableSkills.isEmpty || limit <= 0) return const [];

    final titlePhrase = _tokenizeForPhrase(title);
    final descPhrase = _tokenizeForPhrase(description);
    final urlPhrase = _urlSlugText(url);
    final sitePhrase = _tokenizeForPhrase(siteName);

    final metaTitlePhrase = _tokenizeForPhrase(metadataTitle);
    final effectiveMetaTitle = metaTitlePhrase == titlePhrase
        ? ''
        : metaTitlePhrase;
    final metaDescPhrase = _tokenizeForPhrase(metadataDescription);
    final effectiveMetaDesc = metaDescPhrase == descPhrase
        ? ''
        : metaDescPhrase;
    final metaSitePhrase = _tokenizeForPhrase(metadataSiteName);
    final effectiveMetaSite = metaSitePhrase == sitePhrase
        ? ''
        : metaSitePhrase;

    final primaryCombined = _tokenizeForPhrase(
      '$titlePhrase $descPhrase $urlPhrase '
      '$effectiveMetaTitle $effectiveMetaDesc',
    );
    if (primaryCombined.length < 3) return const [];

    final paddedTitle = ' $titlePhrase ';
    final paddedTitleStem = ' ${_stemPhrase(titlePhrase)} ';
    final paddedDesc = ' $descPhrase ';
    final paddedDescStem = ' ${_stemPhrase(descPhrase)} ';
    final paddedUrl = ' $urlPhrase ';
    final paddedUrlStem = ' ${_stemPhrase(urlPhrase)} ';
    final paddedMetaTitle = ' $effectiveMetaTitle ';
    final paddedMetaTitleStem = ' ${_stemPhrase(effectiveMetaTitle)} ';
    final paddedMetaDesc = ' $effectiveMetaDesc ';
    final paddedMetaDescStem = ' ${_stemPhrase(effectiveMetaDesc)} ';
    final paddedSite = ' $sitePhrase $effectiveMetaSite ';
    final paddedSiteStem = ' ${_stemPhrase('$sitePhrase $effectiveMetaSite')} ';

    final contentWords = _stemmedMeaningfulWords(
      '$titlePhrase $descPhrase $effectiveMetaTitle '
      '$effectiveMetaDesc $urlPhrase',
    );
    final titleWords = _stemmedMeaningfulWords(
      '$titlePhrase $effectiveMetaTitle',
    );

    // Subtle realm signal used strictly as a tie-breaker on positive matches.
    final fullTextPadded = ' $primaryCombined ';
    final mentionsInHand =
        fullTextPadded.contains(' in hand ') ||
        fullTextPadded.contains(' groundwork ') ||
        fullTextPadded.contains(' from the ground ') ||
        fullTextPadded.contains(' halter ') ||
        fullTextPadded.contains(' lead rope ') ||
        fullTextPadded.contains(' ground driving ');
    final mentionsMounted =
        fullTextPadded.contains(' under saddle ') ||
        fullTextPadded.contains(' mounted ') ||
        fullTextPadded.contains(' in the saddle ') ||
        fullTextPadded.contains(' posting trot ') ||
        fullTextPadded.contains(' sitting trot ') ||
        fullTextPadded.contains(' stirrups ');
    // Explicit vehicle work can coexist with ground preparation. Harness-only
    // wording needs more care because the same equipment is used on foot.
    final negatedVehicle = RegExp(
      r'\b(?:without|no) (?:a |an |any )?(?:driving )?'
      '(?:vehicle|cart|carriage|drawn load)'
      '(?: (?:or |and )?(?:a |an |any )?(?:driving )?'
      r'(?:vehicle|cart|carriage|drawn load))*\b',
    );
    final vehicleContext = fullTextPadded.replaceAll(negatedVehicle, ' ');
    final mentionsVehicleDriving =
        vehicleContext.contains(' carriage ') ||
        vehicleContext.contains(' cart ') ||
        vehicleContext.contains(' vehicle ') ||
        vehicleContext.contains(' drawn load ') ||
        vehicleContext.contains(' horse drawn ') ||
        fullTextPadded.contains(' hitching ') ||
        fullTextPadded.contains(' unhitching ') ||
        fullTextPadded.contains(' combined driving ') ||
        fullTextPadded.contains(' pleasure driving ');
    final mentionsNonVehiclePractice =
        fullTextPadded.contains(' ground driving ') ||
        fullTextPadded.contains(' long lining ') ||
        fullTextPadded.contains(' long reining ') ||
        fullTextPadded.contains(' unhitched ') ||
        negatedVehicle.hasMatch(fullTextPadded);
    final mentionsGroundPractice =
        mentionsNonVehiclePractice ||
        fullTextPadded.contains(' in hand ') ||
        fullTextPadded.contains(' on foot ') ||
        fullTextPadded.contains(' from the ground ');
    final hasHarnessOrVehicleContext =
        fullTextPadded.contains(' harness ') ||
        fullTextPadded.contains(' harnessing ') ||
        fullTextPadded.contains(' vehicle ') ||
        fullTextPadded.contains(' cart ');
    final mentionsDriving =
        mentionsVehicleDriving ||
        (!mentionsGroundPractice &&
            (fullTextPadded.contains(' harness driving ') ||
                fullTextPadded.contains(' in harness ') ||
                (hasHarnessOrVehicleContext &&
                    (fullTextPadded.contains(' putting to ') ||
                        fullTextPadded.contains(' taking out ')))));

    final scored = <({Skill skill, int score})>[];
    final seenSkillIds = <String>{};

    for (final skill in availableSkills) {
      if (skill.id.isEmpty ||
          selectedSkillIds.contains(skill.id) ||
          !seenSkillIds.add(skill.id)) {
        continue;
      }

      final v2 = v2ById[skill.id];
      final rawName = v2?.name ?? skill.skillName;
      // Shared gait/transition names need vehicle evidence for on-foot work.
      // Specific preparation skills can still match their own names or aliases.
      if (v2?.realm == SkillCategory.Driving &&
          !mentionsVehicleDriving &&
          (mentionsNonVehiclePractice ||
              (mentionsGroundPractice &&
                  _genericSingleWordNames.contains(
                    _tokenizeForPhrase(rawName),
                  )))) {
        continue;
      }

      // Preserve informative parenthetical concepts while separating context
      // qualifiers like "(Under Saddle)" or "(In-Hand)".
      final parentheticalAliases = <String>[];
      final parenMatches = RegExp(r'\(([^)]+)\)').allMatches(rawName);
      for (final match in parenMatches) {
        final rawGroup = match.group(1) ?? '';
        for (final piece in rawGroup.split(',')) {
          final tokenPiece = _tokenizeForPhrase(piece);
          if (tokenPiece.length >= 3 &&
              !_contextQualifiers.contains(tokenPiece)) {
            parentheticalAliases.add(tokenPiece);
          }
        }
      }

      final cleanNamePhrase = _tokenizeForPhrase(
        rawName.replaceAll(RegExp(r'\([^)]*\)'), ' '),
      );
      final nameTokens = cleanNamePhrase
          .split(' ')
          .where((w) => w.isNotEmpty)
          .toList(growable: false);
      final meaningfulNameWords = _stemmedMeaningfulWords(cleanNamePhrase);
      final isSingleWordName = nameTokens.length == 1;
      final isGenericSingleName =
          isSingleWordName && _genericSingleWordNames.contains(cleanNamePhrase);

      var score = 0;

      // 1. Exact skill-name match.
      if (cleanNamePhrase.length >= 3) {
        final inTitle = _containsPhrase(
          paddedTitle,
          paddedTitleStem,
          cleanNamePhrase,
        );
        final inDesc = _containsPhrase(
          paddedDesc,
          paddedDescStem,
          cleanNamePhrase,
        );
        final inUrl = _containsPhrase(
          paddedUrl,
          paddedUrlStem,
          cleanNamePhrase,
        );
        final inMetaTitle = _containsPhrase(
          paddedMetaTitle,
          paddedMetaTitleStem,
          cleanNamePhrase,
        );
        final inMetaDesc = _containsPhrase(
          paddedMetaDesc,
          paddedMetaDescStem,
          cleanNamePhrase,
        );

        if (!isSingleWordName) {
          if (inTitle) score += 24;
          if (inDesc) score += 16;
          if (inUrl) score += 10;
          if (inMetaTitle) score += 16;
          if (inMetaDesc) score += 10;
        } else if (!isGenericSingleName) {
          if (inTitle) score += 20;
          if (inDesc) score += 14;
          if (inUrl) score += 8;
          if (inMetaTitle) score += 14;
          if (inMetaDesc) score += 9;
        } else {
          // Common words like "walk" or "trot" require headline/URL focus,
          // multi-word aliases, or compound signals rather than a stray word.
          if (inTitle) score += 16;
          if (inUrl) score += 8;
          if (inMetaTitle) score += 13;
          if (inDesc) score += 5;
          if (inMetaDesc) score += 4;
        }
      }

      // 2. Known Skill Tree V2 aliases & non-qualifier parentheticals.
      final aliasPhrases =
          <String>[
                ...parentheticalAliases,
                for (final alias in v2?.aliases ?? const <String>[])
                  _tokenizeForPhrase(
                    alias.replaceAll(RegExp(r'\([^)]*\)'), ' '),
                  ),
              ]
              .where((p) => p.length >= 3 && p != cleanNamePhrase)
              .toSet()
              .toList(growable: false);

      var aliasBestScore = 0;
      var aliasHits = 0;
      for (final alias in aliasPhrases) {
        // These ordinary phrases name hitching tasks only in the right context.
        // Keep them searchable without recommending vehicle skills for errands.
        if (v2?.realm == SkillCategory.Driving &&
            (alias == 'putting to' || alias == 'taking out') &&
            !mentionsDriving) {
          continue;
        }
        final aliasMeaningful = _stemmedMeaningfulWords(alias);
        final aliasTokens = alias
            .split(' ')
            .where((w) => w.isNotEmpty)
            .toList(growable: false);

        // Long list-style aliases (e.g., Training Pyramid elements) match by
        // multiple distinct concept hits rather than exact ordered sentence.
        if (aliasMeaningful.length >= 5) {
          final hits = aliasMeaningful.intersection(contentWords).length;
          final compositeScore = hits >= 3 ? 18 : (hits == 2 ? 13 : 0);
          if (compositeScore > 0) {
            aliasHits++;
            if (compositeScore > aliasBestScore) {
              aliasBestScore = compositeScore;
            }
          }
          continue;
        }

        if (aliasTokens.length == 1 &&
            !_strongSingleWordAliases.contains(alias)) {
          continue;
        }

        final inTitle = _containsPhrase(paddedTitle, paddedTitleStem, alias);
        final inDesc = _containsPhrase(paddedDesc, paddedDescStem, alias);
        final inUrl = _containsPhrase(paddedUrl, paddedUrlStem, alias);
        final inMetaTitle = _containsPhrase(
          paddedMetaTitle,
          paddedMetaTitleStem,
          alias,
        );
        final inMetaDesc = _containsPhrase(
          paddedMetaDesc,
          paddedMetaDescStem,
          alias,
        );

        var thisScore = 0;
        final isSingle = aliasTokens.length == 1;
        if (inTitle) thisScore += isSingle ? 16 : 20;
        if (inDesc) thisScore += isSingle ? 12 : 14;
        if (inUrl) thisScore += isSingle ? 6 : 8;
        if (inMetaTitle) thisScore += isSingle ? 12 : 14;
        if (inMetaDesc) thisScore += isSingle ? 8 : 9;

        // If an alias contains generic framing (e.g. "Equine pain ethogram"),
        // match when every meaningful concept token is present together.
        if (thisScore == 0 &&
            aliasMeaningful.length >= 2 &&
            aliasMeaningful.length < 5 &&
            aliasMeaningful.every(contentWords.contains)) {
          thisScore = aliasMeaningful.every(titleWords.contains) ? 16 : 12;
        }

        if (thisScore > 0) {
          aliasHits++;
          if (thisScore > aliasBestScore) {
            aliasBestScore = thisScore;
          }
        }
      }
      // A previous title or spelling is another way to find the same skill.
      // It must not double the canonical-title score and bury newer contexts
      // such as Driving below older Mounted records with more naming history.
      if (aliasBestScore > score) score = aliasBestScore;
      if (aliasHits > 1) {
        score += 4;
      }

      // 3. Compound skill-name concepts, components, & curated concept map.
      final compoundParts = rawName
          .replaceAll(RegExp(r'\([^)]*\)'), ' ')
          .split(RegExp('[,&/]'))
          .map(_tokenizeForPhrase)
          .where((p) => p.length >= 3)
          .toList(growable: false);
      if (compoundParts.length >= 2) {
        var matchedParts = 0;
        var matchedInTitle = false;
        for (final part in compoundParts) {
          final partWords = _stemmedMeaningfulWords(part);
          if (partWords.isEmpty) continue;
          final partExactHit =
              partWords.length >= 2 &&
              (_containsPhrase(paddedTitle, paddedTitleStem, part) ||
                  _containsPhrase(paddedDesc, paddedDescStem, part) ||
                  _containsPhrase(paddedMetaTitle, paddedMetaTitleStem, part));
          final partWordHit = partWords.every(contentWords.contains);
          if (partExactHit || partWordHit) {
            matchedParts++;
            if (partWords.any(titleWords.contains)) {
              matchedInTitle = true;
            }
          }
        }
        if (matchedParts >= 2) {
          score += matchedInTitle ? 16 : 12;
        }
      }

      if (v2 != null && v2.levels.isNotEmpty) {
        var matchedComponent = false;
        for (final def in v2.levels.values) {
          for (final component in def.components) {
            final compPhrase = _tokenizeForPhrase(component.title);
            if (compPhrase.split(' ').length < 2) continue;
            if (_containsPhrase(paddedTitle, paddedTitleStem, compPhrase)) {
              score += 12;
              matchedComponent = true;
              break;
            }
            if (_containsPhrase(paddedDesc, paddedDescStem, compPhrase)) {
              score += 8;
              matchedComponent = true;
              break;
            }
          }
          if (matchedComponent) break;
        }
      }

      final curatedPhrases = _curatedConceptPhrasesBySkillId[skill.id];
      if (curatedPhrases != null) {
        var curatedBest = 0;
        for (final phrase in curatedPhrases) {
          var hitScore = 0;
          if (_containsPhrase(paddedTitle, paddedTitleStem, phrase)) {
            hitScore += 18;
          }
          if (_containsPhrase(paddedDesc, paddedDescStem, phrase)) {
            hitScore += 14;
          }
          if (_containsPhrase(paddedMetaTitle, paddedMetaTitleStem, phrase)) {
            hitScore += 14;
          }
          if (_containsPhrase(paddedMetaDesc, paddedMetaDescStem, phrase)) {
            hitScore += 10;
          }
          if (_containsPhrase(paddedUrl, paddedUrlStem, phrase)) {
            hitScore += 8;
          }
          if (hitScore > curatedBest) {
            curatedBest = hitScore;
          }
        }
        score += curatedBest;
      }

      // 4. Supporting multi-keyword overlap (never fires on 1 generic word).
      if (meaningfulNameWords.length >= 2) {
        final matchedNameWords = meaningfulNameWords
            .intersection(contentWords)
            .length;
        if (matchedNameWords >= 2) {
          score += (matchedNameWords * 3).clamp(0, 9);
        }
      }

      if (score > 0 && v2 != null) {
        final summaryWords = _stemmedMeaningfulWords(
          _tokenizeForPhrase(v2.summary),
        );
        final summaryHits = summaryWords.intersection(contentWords).length;
        if (summaryHits > 0) {
          score += summaryHits.clamp(0, 3);
        }

        // Publisher site name and resource realm offer gentle tie-breakers on
        // already positive candidates, never enough to invent a match alone.
        if (cleanNamePhrase.length >= 4 &&
            _containsPhrase(paddedSite, paddedSiteStem, cleanNamePhrase)) {
          score += 2;
        }
        if (mentionsDriving) {
          if (v2.realm == SkillCategory.Driving) {
            score += 4;
          } else if (v2.realm == SkillCategory.Mounted ||
              v2.realm == SkillCategory.In_Hand) {
            score -= 3;
          }
        } else if (mentionsInHand && !mentionsMounted) {
          if (v2.realm == SkillCategory.In_Hand) {
            score += 4;
          } else if (v2.realm == SkillCategory.Mounted) {
            score -= 3;
          }
        } else if (mentionsMounted && !mentionsInHand) {
          if (v2.realm == SkillCategory.Mounted) {
            score += 4;
          } else if (v2.realm == SkillCategory.In_Hand) {
            score -= 3;
          }
        }
        if (!mentionsDriving &&
            resourceType == ResourceType.video &&
            v2.realm == SkillCategory.Mounted) {
          score += 1;
        }
      }

      if (score >= 12) {
        scored.add((skill: skill, score: score));
      }
    }

    if (scored.isEmpty) return const [];

    scored.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      if (a.skill.rider != b.skill.rider) return a.skill.rider ? -1 : 1;
      return a.skill.position.compareTo(b.skill.position);
    });

    final topScore = scored.first.score;
    final minDominantScore = topScore >= 22
        ? (topScore * 0.45).floor().clamp(14, topScore)
        : 12;

    return scored
        .where((e) => e.score >= minDominantScore)
        .take(limit)
        .map((e) => e.skill)
        .toList(growable: false);
  }
}
