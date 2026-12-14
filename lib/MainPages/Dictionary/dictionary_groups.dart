import 'package:flutter/foundation.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_store.dart';

/// Current supported schema version for `DictionaryPublic/groups`.
const int kDictionaryWordGroupsSchemaVersion = 1;

final RegExp _groupIdPattern = RegExp(r'^grp_[a-z0-9_]{2,60}$');
final RegExp _slugPattern = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');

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

  Map<String, dynamic> toJson() => {
    'entryId': entryId,
    'label': label,
    'order': order,
  };
}

/// Curated grouping of distinct published Dictionary meanings that share a
/// single spoken headword (for example, Pace: 1. Speed, 2. Gait).
///
/// Grouping is strictly explicit and editorial—never inferred automatically
/// from substrings or parenthetical titles. Each group has a stable [groupId]
/// distinct from its mutable display [headword] and [slug] so community
/// conversations survive renames and regrouping.
class DictionaryWordGroup {
  const DictionaryWordGroup({
    required this.slug,
    required this.headword,
    required this.lookupKeys,
    required this.senses,
    String? groupId,
    this.routeAliases = const [],
  }) : explicitGroupId = groupId;

  final String? explicitGroupId;
  final String slug;
  final String headword;
  final List<String> lookupKeys;
  final List<String> routeAliases;
  final List<DictionarySenseSpec> senses;

  /// Stable group/conversation identity independent of display headword/slug.
  String get groupId => explicitGroupId ?? 'grp_${slug.replaceAll('-', '_')}';

  bool matchesQuery(String normalizedQuery) {
    if (normalizedQuery.isEmpty) return false;
    final head = headword.toLowerCase();
    if (head == normalizedQuery || slug == normalizedQuery) return true;
    if (routeAliases.any((alias) => alias == normalizedQuery)) return true;
    return lookupKeys.any((key) => key == normalizedQuery);
  }

  Map<String, dynamic> toJson() => {
    'groupId': groupId,
    'slug': slug,
    'headword': headword,
    'lookupKeys': lookupKeys,
    'routeAliases': routeAliases,
    'senses': [for (final s in senses) s.toJson()],
  };
}

/// Versioned server-published manifest (`DictionaryPublic/groups`) with strict
/// schema validation and explicit empty-group support.
class DictionaryWordGroupsManifest {
  const DictionaryWordGroupsManifest({
    required this.schemaVersion,
    required this.manifestVersion,
    required this.minCatalogueVersion,
    required this.groups,
    this.updatedAtMs,
    this.bundled = false,
  });

  final int schemaVersion;
  final int manifestVersion;
  final int minCatalogueVersion;
  final int? updatedAtMs;
  final List<DictionaryWordGroup> groups;
  final bool bundled;

  /// Validates and parses a raw manifest payload. Returns `null` on unsupported
  /// schema versions or malformed data so callers retain the last-known-good
  /// manifest. An explicitly valid empty `groups: []` returns a valid manifest.
  static DictionaryWordGroupsManifest? tryParse(
    Map<String, dynamic>? raw, {
    bool bundled = false,
  }) {
    if (raw == null) return null;
    final schemaVersion = (raw['schemaVersion'] as num?)?.toInt();
    if (schemaVersion != kDictionaryWordGroupsSchemaVersion) return null;

    final manifestVersion = (raw['manifestVersion'] as num?)?.toInt();
    if (manifestVersion == null || manifestVersion < 0) return null;

    final minCatalogueVersion =
        (raw['minCatalogueVersion'] as num?)?.toInt() ?? 0;
    if (minCatalogueVersion < 0) return null;

    final rawGroups = raw['groups'];
    if (rawGroups is! List) return null;
    if (rawGroups.length > 200) return null;

    final seenGroupIds = <String>{};
    final seenRoutes = <String>{};
    final seenLookupKeys = <String>{};
    final seenSenseEntryIds = <String>{};
    final parsedGroups = <DictionaryWordGroup>[];

    for (final item in rawGroups) {
      if (item is! Map) return null;
      final groupId = (item['groupId'] as String?)?.trim() ?? '';
      final slug = (item['slug'] as String?)?.trim().toLowerCase() ?? '';
      final headword = (item['headword'] as String?)?.trim() ?? '';
      if (!_groupIdPattern.hasMatch(groupId) ||
          !_slugPattern.hasMatch(slug) ||
          slug.length > 100 ||
          headword.isEmpty ||
          headword.length > 120) {
        return null;
      }
      if (!seenGroupIds.add(groupId) || !seenRoutes.add(slug)) {
        return null;
      }

      final rawAliases = item['routeAliases'];
      final routeAliases = <String>[];
      if (rawAliases != null) {
        if (rawAliases is! List || rawAliases.length > 20) return null;
        for (final rawAlias in rawAliases) {
          if (rawAlias is! String) return null;
          final alias = rawAlias.trim().toLowerCase();
          if (!_slugPattern.hasMatch(alias) ||
              alias.length > 100 ||
              !seenRoutes.add(alias)) {
            return null;
          }
          routeAliases.add(alias);
        }
      }

      final rawKeys = item['lookupKeys'];
      final lookupKeys = <String>[];
      if (rawKeys is! List || rawKeys.isEmpty || rawKeys.length > 20) {
        return null;
      }
      final groupLocalKeys = <String>{};
      for (final rawKey in rawKeys) {
        if (rawKey is! String) return null;
        final key = rawKey.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
        if (key.isEmpty || key.length > 120) return null;
        if (!groupLocalKeys.add(key)) continue;
        if (!seenLookupKeys.add(key)) return null;
        lookupKeys.add(key);
      }

      final rawSenses = item['senses'];
      if (rawSenses is! List || rawSenses.length < 2 || rawSenses.length > 12) {
        return null;
      }
      final senses = <DictionarySenseSpec>[];
      final seenOrders = <int>{};
      for (final rawSense in rawSenses) {
        if (rawSense is! Map) return null;
        final entryId =
            (rawSense['entryId'] as String?)?.trim().toLowerCase() ?? '';
        final label = (rawSense['label'] as String?)?.trim() ?? '';
        final order = (rawSense['order'] as num?)?.toInt();
        if (!_slugPattern.hasMatch(entryId) ||
            entryId.length > 100 ||
            label.isEmpty ||
            label.length > 60 ||
            order == null ||
            order < 1 ||
            order > 100) {
          return null;
        }
        if (!seenOrders.add(order) || !seenSenseEntryIds.add(entryId)) {
          return null;
        }
        senses.add(
          DictionarySenseSpec(entryId: entryId, label: label, order: order),
        );
      }
      senses.sort((a, b) => a.order.compareTo(b.order));

      parsedGroups.add(
        DictionaryWordGroup(
          groupId: groupId,
          slug: slug,
          headword: headword,
          lookupKeys: List<String>.unmodifiable(lookupKeys),
          routeAliases: List<String>.unmodifiable(routeAliases),
          senses: List<DictionarySenseSpec>.unmodifiable(senses),
        ),
      );
    }

    int? updatedAtMs;
    final rawUpdated = raw['updatedAtMs'] ?? raw['updatedAt'];
    if (rawUpdated is num) {
      updatedAtMs = rawUpdated.toInt();
    } else if (rawUpdated is DateTime) {
      updatedAtMs = rawUpdated.millisecondsSinceEpoch;
    } else if (rawUpdated is String) {
      updatedAtMs = DateTime.tryParse(rawUpdated)?.millisecondsSinceEpoch;
    } else if (rawUpdated != null) {
      try {
        updatedAtMs = ((rawUpdated as dynamic).toDate() as DateTime)
            .millisecondsSinceEpoch;
      } catch (_) {
        updatedAtMs = null;
      }
    }

    return DictionaryWordGroupsManifest(
      schemaVersion: kDictionaryWordGroupsSchemaVersion,
      manifestVersion: manifestVersion,
      minCatalogueVersion: minCatalogueVersion,
      updatedAtMs: updatedAtMs,
      groups: List<DictionaryWordGroup>.unmodifiable(parsedGroups),
      bundled: bundled,
    );
  }

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'manifestVersion': manifestVersion,
    'minCatalogueVersion': minCatalogueVersion,
    'updatedAtMs': updatedAtMs,
    'groups': [for (final g in groups) g.toJson()],
  };
}

/// A published [DictionaryEntry] paired with its stable numbered sense spec.
class ResolvedDictionarySense {
  const ResolvedDictionarySense({required this.spec, required this.entry});

  final DictionarySenseSpec spec;
  final DictionaryEntry entry;
}

/// Bundled fallback multi-meaning Dictionary headwords.
const List<DictionaryWordGroup> kDictionaryWordGroups = [
  DictionaryWordGroup(
    groupId: 'grp_pace',
    slug: 'pace',
    headword: 'Pace',
    lookupKeys: ['pace', 'pacing', 'paces'],
    senses: [
      DictionarySenseSpec(entryId: 'pace-speed', label: 'Speed', order: 1),
      DictionarySenseSpec(entryId: 'pace-gait', label: 'Gait', order: 2),
    ],
  ),
  DictionaryWordGroup(
    groupId: 'grp_optimum_time',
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
    groupId: 'grp_barrel',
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
    groupId: 'grp_right_of_way',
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

/// Bundled fallback manifest used before server groups are loaded or if no
/// server manifest exists yet.
const DictionaryWordGroupsManifest kBundledDictionaryWordGroupsManifest =
    DictionaryWordGroupsManifest(
      schemaVersion: kDictionaryWordGroupsSchemaVersion,
      manifestVersion: 0,
      minCatalogueVersion: 0,
      groups: kDictionaryWordGroups,
      bundled: true,
    );

/// Reactive runtime holder for the active validated word-group manifest.
class DictionaryWordGroupsRegistry {
  DictionaryWordGroupsRegistry._();

  static final ValueNotifier<DictionaryWordGroupsManifest> manifestNotifier =
      ValueNotifier<DictionaryWordGroupsManifest>(
        kBundledDictionaryWordGroupsManifest,
      );

  static final ValueNotifier<List<DictionaryWordGroup>> groupsNotifier =
      ValueNotifier<List<DictionaryWordGroup>>(kDictionaryWordGroups);

  /// Currently active validated manifest.
  static DictionaryWordGroupsManifest get activeManifest =>
      manifestNotifier.value;

  /// Currently active word groups (server-published when available & coherent,
  /// otherwise last-known-good or bundled fallback).
  static List<DictionaryWordGroup> get activeGroups => groupsNotifier.value;

  /// Returns `true` if [candidate] is allowed to replace [current] (or the
  /// currently active manifest) without regressing to a stale lower
  /// `manifestVersion`. Rollbacks on the server always publish under a new,
  /// strictly higher monotonic `manifestVersion`.
  static bool isNewerOrEqualManifest(
    DictionaryWordGroupsManifest candidate, {
    DictionaryWordGroupsManifest? current,
  }) {
    final active = current ?? activeManifest;
    if (active.bundled) return true;
    return candidate.manifestVersion >= active.manifestVersion;
  }

  /// Returns `true` if a known published [entries] catalogue is loaded,
  /// [catalogueVersion] explicitly satisfies any positive `minCatalogueVersion`
  /// (an unknown `null` version never satisfies a positive requirement), and
  /// every sense referenced by [manifest] exists as a published entry.
  static bool isManifestCoherentWithCatalogue(
    DictionaryWordGroupsManifest manifest, {
    required List<DictionaryEntry>? entries,
    int? catalogueVersion,
  }) {
    if (entries == null) return false;
    if (manifest.minCatalogueVersion > 0 &&
        (catalogueVersion == null ||
            catalogueVersion < manifest.minCatalogueVersion)) {
      return false;
    }
    if (manifest.groups.isEmpty) return true;
    final publishedIds = <String>{
      for (final entry in entries)
        if (entry.published) entry.id,
    };
    for (final group in manifest.groups) {
      for (final sense in group.senses) {
        if (!publishedIds.contains(sense.entryId)) {
          return false;
        }
      }
    }
    return true;
  }

  /// Activates [manifest] and notifies listeners.
  static void setActiveManifest(DictionaryWordGroupsManifest manifest) {
    manifestNotifier.value = manifest;
    groupsNotifier.value = manifest.groups;
  }

  /// Resets the active manifest back to the bundled fallback (for tests/cache
  /// invalidation).
  static void resetToBundled() {
    manifestNotifier.value = kBundledDictionaryWordGroupsManifest;
    groupsNotifier.value = kDictionaryWordGroups;
  }
}

/// Active word groups shared across browse, search, routing, and matcher.
List<DictionaryWordGroup> get activeDictionaryWordGroups =>
    DictionaryWordGroupsRegistry.activeGroups;

/// Returns the curated [DictionaryWordGroup] containing [entryId], if any.
DictionaryWordGroup? dictionaryWordGroupForEntryId(
  String entryId, {
  List<DictionaryWordGroup>? groups,
}) {
  final source = groups ?? activeDictionaryWordGroups;
  for (final group in source) {
    if (group.senses.any((sense) => sense.entryId == entryId)) {
      return group;
    }
  }
  return null;
}

/// Returns the curated [DictionaryWordGroup] matching [rawSlugOrQuery], if any.
DictionaryWordGroup? dictionaryWordGroupForSlug(
  String rawSlugOrQuery, {
  List<DictionaryWordGroup>? groups,
}) {
  final needle = rawSlugOrQuery.trim().toLowerCase();
  if (needle.isEmpty) return null;
  final source = groups ?? activeDictionaryWordGroups;
  for (final group in source) {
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
