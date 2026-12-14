import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';

/// A single matched span of a published Dictionary term within text.
class DictionaryMatch {
  const DictionaryMatch(this.start, this.end, this.entry);

  final int start;
  final int end;
  final DictionaryEntry entry;
}

/// Result of a manual user lookup for selected text against published
/// Dictionary entries.
class DictionaryLookupResult {
  const DictionaryLookupResult({
    required this.normalizedQuery,
    this.exactMatch,
    this.ambiguousMatches = const [],
  });

  final String normalizedQuery;
  final DictionaryEntry? exactMatch;
  final List<DictionaryEntry> ambiguousMatches;

  bool get hasMatch => exactMatch != null || ambiguousMatches.isNotEmpty;
}

class _CompiledDictionaryIndex {
  _CompiledDictionaryIndex(List<DictionaryEntry> entries, this.groups) {
    final published = entries.where((entry) => entry.published).toList();
    final meaningsByName = <String, Set<String>>{};
    final ambiguousGroupKeys = <String>{};

    for (final group in groups) {
      final resolvedSenses = resolvePublishedGroupSenses(group, published);
      if (resolvedSenses.length > 1) {
        for (final key in {
          group.headword,
          group.slug,
          ...group.routeAliases,
          ...group.lookupKeys,
        }) {
          final normalized = key.trim().toLowerCase();
          if (normalized.isNotEmpty) {
            ambiguousGroupKeys.add(normalized);
            if (_hasInternalHyphen(normalized)) {
              ambiguousGroupKeys.add(_normalizeHyphens(normalized));
            }
          }
        }
      }
    }

    for (final entry in published) {
      for (final rawKey in {
        entry.id,
        entry.slug,
        entry.term,
        ...entry.strings('synonyms'),
      }) {
        final key = rawKey.trim().toLowerCase();
        if (key.isEmpty) continue;
        _addLookup(key, entry);
        if (_hasInternalHyphen(key)) {
          final spaceKey = _normalizeHyphens(key);
          if (spaceKey != key) {
            _addLookup(spaceKey, entry);
          }
        }
      }
      for (final name in {entry.term, ...entry.strings('synonyms')}) {
        final normalized = name.trim().toLowerCase();
        if (normalized.isEmpty) continue;
        meaningsByName.putIfAbsent(normalized, () => <String>{}).add(entry.id);
      }
    }

    final contextualTerms = <String, DictionaryEntry>{};
    for (final entry in published.where((entry) => entry.contextual)) {
      for (final name in {entry.term, ...entry.strings('synonyms')}) {
        final trimmed = name.trim();
        if (trimmed.isEmpty) continue;
        final lower = trimmed.toLowerCase();
        if ((meaningsByName[lower]?.length ?? 0) > 1 ||
            ambiguousGroupKeys.contains(lower) ||
            (_hasInternalHyphen(lower) &&
                ambiguousGroupKeys.contains(_normalizeHyphens(lower)))) {
          continue;
        }
        contextualTerms.putIfAbsent(lower, () => entry);
      }
    }

    contextualEntriesByLower = contextualTerms;
    contextualRegex = _compileAlternation(contextualTerms.keys);
  }

  final List<DictionaryWordGroup> groups;
  late final RegExp? contextualRegex;
  late final Map<String, DictionaryEntry> contextualEntriesByLower;
  final Map<String, RegExp?> _excludedRegexCache = {};
  final Map<String, List<DictionaryEntry>> lookupByKey = {};

  static RegExp? _compileAlternation(Iterable<String> keys) {
    final sortedTerms = keys.toList()
      ..sort((a, b) {
        final byLength = b.length.compareTo(a.length);
        return byLength == 0 ? a.compareTo(b) : byLength;
      });
    if (sortedTerms.isEmpty) return null;
    // Longest-first alternation lets a single Unicode-aware regex pass
    // match multiword terms before their shorter sub-terms.
    final patternSource = sortedTerms.map(RegExp.escape).join('|');
    return RegExp(
      r'(?<![\p{L}\p{N}_])(?:' + patternSource + r')(?![\p{L}\p{N}_])',
      caseSensitive: false,
      unicode: true,
    );
  }

  RegExp? patternExcluding(String? excludeEntryId) {
    if (excludeEntryId == null || excludeEntryId.isEmpty) {
      return contextualRegex;
    }
    if (_excludedRegexCache.containsKey(excludeEntryId)) {
      return _excludedRegexCache[excludeEntryId];
    }
    final filtered = contextualEntriesByLower.entries
        .where((e) => e.value.id != excludeEntryId)
        .map((e) => e.key);
    return _excludedRegexCache[excludeEntryId] = _compileAlternation(filtered);
  }

  void _addLookup(String key, DictionaryEntry entry) {
    final list = lookupByKey.putIfAbsent(key, () => <DictionaryEntry>[]);
    if (!list.any((existing) => existing.id == entry.id)) {
      list.add(entry);
    }
  }
}

final Expando<_CompiledDictionaryIndex> _indexCache =
    Expando<_CompiledDictionaryIndex>('dictionaryIndex');

_CompiledDictionaryIndex _indexFor(List<DictionaryEntry> entries) {
  final groups = activeDictionaryWordGroups;
  var cached = _indexCache[entries];
  if (cached == null || !identical(cached.groups, groups)) {
    cached = _CompiledDictionaryIndex(entries, groups);
    _indexCache[entries] = cached;
  }
  return cached;
}

bool _hasInternalHyphen(String input) =>
    RegExp(r'[\p{L}\p{N}][-–—]+[\p{L}\p{N}]', unicode: true).hasMatch(input);

String _normalizeHyphens(String input) => input
    .replaceAll(RegExp('[-–—]+'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Strips surrounding punctuation and collapses internal whitespace from a
/// user's manual text selection.
String normalizeSelectedDictionaryText(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  final stripped = trimmed.replaceAll(
    RegExp(r'^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$', unicode: true),
    '',
  );
  return stripped.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Finds non-overlapping contextual matches in [text] for published,
/// contextually enabled Dictionary entries.
///
/// Prioritizes longer multiword expressions over shorter matches, honors
/// Unicode whole-word boundaries, is case-insensitive, skips ambiguous terms
/// shared across multiple published meanings, skips entries whose canonical
/// ID is in [knownTermIds], and highlights each remaining meaning at most once
/// up to [maxMatches].
List<DictionaryMatch> matchDictionaryTerms(
  String text,
  List<DictionaryEntry> entries, {
  int maxMatches = 6,
  String? excludeEntryId,
  Set<String> knownTermIds = const <String>{},
}) {
  if (text.isEmpty || entries.isEmpty || maxMatches <= 0) return const [];
  final index = _indexFor(entries);
  final pattern = index.patternExcluding(excludeEntryId);
  if (pattern == null) return const [];

  final candidates = <DictionaryMatch>[];
  for (final match in pattern.allMatches(text)) {
    final matched = match.group(0);
    if (matched == null) continue;
    final entry = index.contextualEntriesByLower[matched.toLowerCase()];
    if (entry == null) continue;
    candidates.add(DictionaryMatch(match.start, match.end, entry));
  }
  if (candidates.isEmpty) return const [];

  // Preserve longest-expression priority when multiple synonyms of the same
  // entry appear anywhere (e.g. 'lateral flexion' > 'sidepass').
  if (candidates.length > 1) {
    candidates.sort((a, b) {
      final length = (b.end - b.start).compareTo(a.end - a.start);
      return length == 0 ? a.start.compareTo(b.start) : length;
    });
  }

  final selected = <DictionaryMatch>[];
  final ids = <String>{};
  for (final match in candidates) {
    if (selected.length >= maxMatches) break;
    if (knownTermIds.contains(match.entry.id) ||
        ids.contains(match.entry.id) ||
        selected.any(
          (item) => match.start < item.end && match.end > item.start,
        )) {
      continue;
    }
    selected.add(match);
    ids.add(match.entry.id);
  }
  return selected..sort((a, b) => a.start.compareTo(b.start));
}

/// Looks up manually selected text against all published Dictionary entries
/// (including entries with `contextual: false`), matching terms, approved
/// synonyms, IDs, slugs, and hyphen/space variants.
///
/// Never matches unpublished/draft entries and performs no network or AI calls.
DictionaryLookupResult lookupSelectedDictionaryTerm(
  String selectedText,
  List<DictionaryEntry> entries,
) {
  final trimmed = selectedText.trim();
  final normalized = normalizeSelectedDictionaryText(selectedText);
  if (trimmed.isEmpty || entries.isEmpty) {
    return DictionaryLookupResult(normalizedQuery: normalized);
  }

  final index = _indexFor(entries);
  final rawLower = trimmed.toLowerCase();
  final normalizedLower = normalized.toLowerCase();

  final group =
      dictionaryWordGroupForSlug(rawLower) ??
      (normalizedLower.isEmpty
          ? null
          : dictionaryWordGroupForSlug(normalizedLower));
  if (group != null) {
    final senses = resolvePublishedGroupSenses(group, entries);
    if (senses.length > 1) {
      return DictionaryLookupResult(
        normalizedQuery: group.headword,
        ambiguousMatches: List<DictionaryEntry>.unmodifiable([
          for (final sense in senses) sense.entry,
        ]),
      );
    }
  }

  final matches =
      index.lookupByKey[rawLower] ??
      (normalizedLower.isEmpty ? null : index.lookupByKey[normalizedLower]) ??
      (_hasInternalHyphen(normalizedLower)
          ? index.lookupByKey[_normalizeHyphens(normalizedLower)]
          : null) ??
      const <DictionaryEntry>[];

  final displayQuery = index.lookupByKey.containsKey(rawLower)
      ? trimmed
      : normalized;

  if (matches.length == 1) {
    return DictionaryLookupResult(
      normalizedQuery: displayQuery,
      exactMatch: matches.single,
    );
  }
  if (matches.length > 1) {
    return DictionaryLookupResult(
      normalizedQuery: displayQuery,
      ambiguousMatches: List<DictionaryEntry>.unmodifiable(matches),
    );
  }
  return DictionaryLookupResult(normalizedQuery: normalized);
}
