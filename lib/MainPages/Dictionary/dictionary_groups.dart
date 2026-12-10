import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_store.dart';

/// One reviewed sense within a multi-meaning Dictionary headword.
class DictionarySenseSpec {
  const DictionarySenseSpec({
    required this.entryId,
    required this.label,
    required this.order,
  });

  final String entryId;
  final String label;
  final int order;
}

/// Curated grouping of distinct published Dictionary meanings that share a
/// single spoken headword (for example, Pace: 1. Speed, 2. Gait).
///
/// Grouping is strictly explicit and editorial—never inferred automatically
/// from substrings or parenthetical titles.
class DictionaryWordGroup {
  const DictionaryWordGroup({
    required this.slug,
    required this.headword,
    required this.lookupKeys,
    required this.senses,
  });

  final String slug;
  final String headword;
  final List<String> lookupKeys;
  final List<DictionarySenseSpec> senses;

  bool matchesQuery(String normalizedQuery) {
    if (normalizedQuery.isEmpty) return false;
    final head = headword.toLowerCase();
    if (head == normalizedQuery || slug == normalizedQuery) return true;
    return lookupKeys.any((key) => key == normalizedQuery);
  }
}

/// A published [DictionaryEntry] paired with its stable numbered sense spec.
class ResolvedDictionarySense {
  const ResolvedDictionarySense({required this.spec, required this.entry});

  final DictionarySenseSpec spec;
  final DictionaryEntry entry;
}

/// Explicitly curated multi-meaning Dictionary headwords.
const List<DictionaryWordGroup> kDictionaryWordGroups = [
  DictionaryWordGroup(
    slug: 'pace',
    headword: 'Pace',
    lookupKeys: ['pace', 'pacing', 'paces'],
    senses: [
      DictionarySenseSpec(entryId: 'pace-speed', label: 'Speed', order: 1),
      DictionarySenseSpec(entryId: 'pace-gait', label: 'Gait', order: 2),
    ],
  ),
  DictionaryWordGroup(
    slug: 'optimum-time',
    headword: 'Optimum Time',
    lookupKeys: ['optimum time', 'optimum-time'],
    senses: [
      DictionarySenseSpec(entryId: 'optimum-time', label: 'Jumping', order: 1),
      DictionarySenseSpec(
        entryId: 'optimum-time-eventing',
        label: 'Eventing',
        order: 2,
      ),
    ],
  ),
  DictionaryWordGroup(
    slug: 'barrel',
    headword: 'Barrel',
    lookupKeys: ['barrel', 'barrels'],
    senses: [
      DictionarySenseSpec(entryId: 'barrel-horse', label: 'Anatomy', order: 1),
      DictionarySenseSpec(
        entryId: 'barrel-pattern-marker',
        label: 'Pattern Marker',
        order: 2,
      ),
      DictionarySenseSpec(
        entryId: 'vaulting-barrel',
        label: 'Vaulting Apparatus',
        order: 3,
      ),
    ],
  ),
  DictionaryWordGroup(
    slug: 'right-of-way',
    headword: 'Right of Way',
    lookupKeys: ['right of way', 'right-of-way'],
    senses: [
      DictionarySenseSpec(
        entryId: 'right-of-way-trail',
        label: 'Trail',
        order: 1,
      ),
      DictionarySenseSpec(
        entryId: 'right-of-way-polo',
        label: 'Polo',
        order: 2,
      ),
    ],
  ),
];

/// Returns the curated [DictionaryWordGroup] containing [entryId], if any.
DictionaryWordGroup? dictionaryWordGroupForEntryId(String entryId) {
  for (final group in kDictionaryWordGroups) {
    if (group.senses.any((sense) => sense.entryId == entryId)) {
      return group;
    }
  }
  return null;
}

/// Returns the curated [DictionaryWordGroup] matching [rawSlugOrQuery], if any.
DictionaryWordGroup? dictionaryWordGroupForSlug(String rawSlugOrQuery) {
  final needle = rawSlugOrQuery.trim().toLowerCase();
  if (needle.isEmpty) return null;
  for (final group in kDictionaryWordGroups) {
    if (group.matchesQuery(needle)) return group;
  }
  return null;
}

/// Resolves all currently published meanings in [group] in stable sense order.
/// Unpublished drafts and missing offline records are excluded.
List<ResolvedDictionarySense> resolvePublishedGroupSenses(
  DictionaryWordGroup group,
  List<DictionaryEntry> entries,
) {
  final byId = <String, DictionaryEntry>{
    for (final entry in entries)
      if (entry.published) entry.id: entry,
  };
  final resolved = <ResolvedDictionarySense>[
    for (final spec in group.senses)
      if (byId[spec.entryId] case final entry?)
        ResolvedDictionarySense(spec: spec, entry: entry),
  ]..sort((a, b) => a.spec.order.compareTo(b.spec.order));
  return resolved;
}
