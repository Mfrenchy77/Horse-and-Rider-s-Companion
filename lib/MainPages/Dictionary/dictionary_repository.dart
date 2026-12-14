import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_groups.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_local_cache.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_store.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/firebase_dictionary_store.dart';

export 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_groups.dart';
export 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_store.dart';

/// Provider-independent facade and reactive cache for the Equestrian
/// Dictionary.
///
/// Delegates persistence and server actions to a [DictionaryStore] (defaulting
/// to [FirebaseDictionaryStore] when no custom store is configured).
class DictionaryRepository {
  DictionaryRepository({
    DictionaryStore? store,
    FirebaseFirestore? firestore,
    AssetBundle? bundle,
  }) : firestore = firestore,
       bundle = bundle,
       _store =
           store ??
           (firestore == null && bundle == null && defaultStore != null
               ? defaultStore!
               : FirebaseDictionaryStore(firestore: firestore, bundle: bundle));

  /// Convenience constructor accepting an untyped legacy Firestore reference so
  /// UI screens do not need to import `cloud_firestore`.
  factory DictionaryRepository.withLegacyFirestore(
    Object? firestore, {
    AssetBundle? bundle,
  }) => DictionaryRepository(
    store: FirebaseDictionaryStore.fromLegacyFirestore(
      firestore,
      bundle: bundle,
    ),
  );

  final FirebaseFirestore? firestore;
  final AssetBundle? bundle;
  final DictionaryStore _store;

  /// Optional backend-neutral default store (e.g., an alternative backend
  /// adapter or [InMemoryDictionaryStore] in tests). When `null`, defaults to
  /// [FirebaseDictionaryStore].
  static DictionaryStore? defaultStore;

  static Future<List<DictionaryEntry>>? _cachedEntriesFuture;
  static Future<List<DictionaryEntry>>? _refreshingFuture;
  static List<DictionaryEntry>? _resolvedCachedEntries;
  static int? _cachedVersion;
  static int? _cachedUpdatedAtMs;
  static DateTime? _cachedAt;
  static Future<DictionaryWordGroupsManifest>? _groupsRefreshFuture;
  static DateTime? _groupsCachedAt;
  static bool _groupsLocalHydrated = false;

  /// How long cached published entries remain fresh before a single
  /// deduplicated background refresh runs on next access.
  static Duration cacheTtl = const Duration(minutes: 30);

  /// Bounded TTL for `DictionaryPublic/groups` before a deduplicated refresh
  /// runs on Dictionary entry/resume.
  static Duration groupsCacheTtl = const Duration(minutes: 15);

  /// Clock hook for deterministic TTL testing.
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  /// Reactive notifier updated whenever the shared published Dictionary
  /// catalogue is loaded or refreshed. Mounted `ContextualDictionaryText`
  /// widgets listen to this so already-open screens update without restart.
  static final ValueNotifier<List<DictionaryEntry>?> entriesNotifier =
      ValueNotifier<List<DictionaryEntry>?>(null);

  /// Reactive notifier updated whenever the active validated word-group
  /// manifest (`DictionaryPublic/groups`) changes.
  static ValueNotifier<List<DictionaryWordGroup>> get groupsNotifier =>
      DictionaryWordGroupsRegistry.groupsNotifier;

  /// Currently active validated word groups.
  static List<DictionaryWordGroup> get activeWordGroups =>
      DictionaryWordGroupsRegistry.activeGroups;

  /// Synchronously returns cached entries if already loaded in this session.
  static List<DictionaryEntry>? get peekCachedEntries => _resolvedCachedEntries;

  /// Whether this repository instance is backed by the shared default store
  /// (and should keep the global reactive cache synchronized).
  bool get usesDefaultBackend {
    if (defaultStore != null) {
      return identical(_store, defaultStore);
    }
    return _store is FirebaseDictionaryStore && _store.usesDefaultBackend;
  }

  /// Returns whether the in-memory cache is missing or past [cacheTtl].
  static bool get isCacheStale {
    final cachedAt = _cachedAt;
    if (_resolvedCachedEntries == null || cachedAt == null) return true;
    return clock().difference(cachedAt) >= cacheTtl;
  }

  static List<DictionaryEntry> _storeCache(
    List<DictionaryEntry> items, {
    int? version,
    int? updatedAtMs,
    bool persist = false,
  }) {
    final publishedOnly = List<DictionaryEntry>.unmodifiable(
      items.where((entry) => entry.published),
    );
    _resolvedCachedEntries = publishedOnly;
    if (version != null) _cachedVersion = version;
    if (updatedAtMs != null) _cachedUpdatedAtMs = updatedAtMs;
    _cachedAt = clock();
    entriesNotifier.value = publishedOnly;
    if (persist) {
      unawaited(
        DictionaryLocalCache.write(
          entries: publishedOnly,
          version: version,
          updatedAtMs: updatedAtMs,
        ),
      );
    }
    return publishedOnly;
  }

  Future<List<DictionaryEntry>> _loadVersionAware({
    bool forceServer = false,
  }) async {
    final store = _store;
    if (store is FirebaseDictionaryStore) {
      var seedEntries = _resolvedCachedEntries;
      var seedVersion = _cachedVersion;
      var seedUpdatedAtMs = _cachedUpdatedAtMs;
      if (!forceServer && seedEntries == null && usesDefaultBackend) {
        final local = await DictionaryLocalCache.read();
        if (local != null) {
          seedEntries = local.entries;
          seedVersion = local.version;
          seedUpdatedAtMs = local.updatedAtMs;
          _resolvedCachedEntries ??= local.entries;
          entriesNotifier.value ??= local.entries;
        }
      }
      final result = await store.loadPublishedEntriesVersioned(
        cachedEntries: seedEntries,
        cachedVersion: seedVersion,
        cachedUpdatedAtMs: seedUpdatedAtMs,
        forceServer: forceServer,
      );
      if (usesDefaultBackend) {
        final stored = _storeCache(
          result.entries,
          version: result.version,
          updatedAtMs: result.updatedAtMs,
          persist: result.version != null || result.updatedAtMs != null,
        );
        final remoteGroupsVersion = result.groupsVersion;
        if (remoteGroupsVersion != null &&
            remoteGroupsVersion !=
                DictionaryWordGroupsRegistry.activeManifest.manifestVersion) {
          unawaited(refreshWordGroups());
        }
        return stored;
      }
      return result.entries;
    }
    return load();
  }

  /// Returns published Dictionary entries cached in memory and persisted
  /// locally for contextual highlighting across Skill Tree, Dictionary, and
  /// Resources without repeated network or asset reads.
  ///
  /// Uses a stale-while-revalidate strategy: if cached entries are older than
  /// [cacheTtl], returns the current entries immediately while triggering one
  /// deduplicated background refresh that notifies [entriesNotifier].
  static Future<List<DictionaryEntry>> cachedEntries({
    DictionaryStore? store,
    FirebaseFirestore? firestore,
    AssetBundle? bundle,
    bool forceRefresh = false,
  }) {
    if (store != null || firestore != null || bundle != null) {
      return DictionaryRepository(
        store: store,
        firestore: firestore,
        bundle: bundle,
      ).load();
    }
    if (forceRefresh) {
      return refreshCachedEntries();
    }
    if (_resolvedCachedEntries != null) {
      if (isCacheStale) {
        unawaited(refreshCachedEntries());
      }
      return Future.value(_resolvedCachedEntries!);
    }
    return _cachedEntriesFuture ??= DictionaryRepository()
        ._loadVersionAware()
        .catchError((Object _) {
          _cachedEntriesFuture = null;
          return _resolvedCachedEntries ?? const <DictionaryEntry>[];
        });
  }

  /// Forces a single deduplicated reload of the published Dictionary catalogue
  /// and notifies all listening widgets via [entriesNotifier].
  ///
  /// Preserves existing cached entries if the refresh fails due to a transient
  /// network error.
  static Future<List<DictionaryEntry>> refreshCachedEntries({
    DictionaryStore? store,
    FirebaseFirestore? firestore,
    AssetBundle? bundle,
  }) {
    final repo = DictionaryRepository(
      store: store,
      firestore: firestore,
      bundle: bundle,
    );
    final loader = repo.usesDefaultBackend
        ? repo._loadVersionAware()
        : repo.load().then(_storeCache);
    return _refreshingFuture ??= loader
        .catchError((Object _) {
          return _resolvedCachedEntries ?? const <DictionaryEntry>[];
        })
        .whenComplete(() {
          _refreshingFuture = null;
        });
  }

  /// Returns whether the in-memory word-groups cache is missing or past
  /// [groupsCacheTtl].
  static bool get isGroupsCacheStale {
    final cachedAt = _groupsCachedAt;
    if (cachedAt == null) return true;
    return clock().difference(cachedAt) >= groupsCacheTtl;
  }

  /// Loads or refreshes the validated server word-group manifest
  /// (`DictionaryPublic/groups`) with scoped local caching, deduplicated
  /// background refresh, and coherent catalogue activation.
  static Future<DictionaryWordGroupsManifest> cachedWordGroups({
    DictionaryStore? store,
    FirebaseFirestore? firestore,
    AssetBundle? bundle,
    bool forceRefresh = false,
  }) {
    if (store != null || firestore != null || bundle != null) {
      return DictionaryRepository(
        store: store,
        firestore: firestore,
        bundle: bundle,
      ).loadWordGroups(forceRefresh: forceRefresh);
    }
    if (forceRefresh) {
      return refreshWordGroups();
    }
    if (_groupsCachedAt != null && !isGroupsCacheStale) {
      return Future.value(DictionaryWordGroupsRegistry.activeManifest);
    }
    return refreshWordGroups();
  }

  /// Forces a single deduplicated reload of `DictionaryPublic/groups`.
  static Future<DictionaryWordGroupsManifest> refreshWordGroups({
    DictionaryStore? store,
    FirebaseFirestore? firestore,
    AssetBundle? bundle,
  }) {
    final repo = DictionaryRepository(
      store: store,
      firestore: firestore,
      bundle: bundle,
    );
    return _groupsRefreshFuture ??= repo
        .loadWordGroups(forceRefresh: true)
        .catchError((Object _) => DictionaryWordGroupsRegistry.activeManifest)
        .whenComplete(() {
          _groupsRefreshFuture = null;
        });
  }

  /// Loads `DictionaryPublic/groups` through this repository's store,
  /// awaiting a known compatible published catalogue before activating either
  /// locally persisted or remote groups, rejecting stale lower manifest
  /// versions, and preserving last-known-good or bundled fallback on
  /// invalid/network/incoherent states.
  Future<DictionaryWordGroupsManifest> loadWordGroups({
    bool forceRefresh = false,
  }) async {
    final groupsStore = _store is DictionaryWordGroupsStore
        ? _store as DictionaryWordGroupsStore
        : null;
    if (groupsStore == null) {
      return DictionaryWordGroupsRegistry.activeManifest;
    }
    final scope = groupsStore.cacheScope;

    // Ensure a known published catalogue is available before activating any
    // persisted or remote word-group manifest (prevents cold-start mismatch).
    List<DictionaryEntry>? entries;
    int? catalogueVersion;
    if (usesDefaultBackend) {
      entries = _resolvedCachedEntries;
      catalogueVersion = _cachedVersion ?? groupsStore.knownCatalogueVersion;
      if (entries == null) {
        try {
          entries = await cachedEntries();
          catalogueVersion =
              _cachedVersion ?? groupsStore.knownCatalogueVersion;
        } catch (_) {
          entries = _resolvedCachedEntries;
        }
      }
    } else {
      try {
        entries = await load();
        catalogueVersion = groupsStore.knownCatalogueVersion;
      } catch (_) {
        entries = null;
      }
    }

    if (usesDefaultBackend && !_groupsLocalHydrated) {
      _groupsLocalHydrated = true;
      final localManifest = await DictionaryLocalCache.readWordGroups(
        scope: scope,
      );
      if (localManifest != null &&
          DictionaryWordGroupsRegistry.isNewerOrEqualManifest(localManifest) &&
          DictionaryWordGroupsRegistry.isManifestCoherentWithCatalogue(
            localManifest,
            entries: entries,
            catalogueVersion: catalogueVersion,
          )) {
        DictionaryWordGroupsRegistry.setActiveManifest(localManifest);
      }
    }

    final result = await groupsStore.loadPublishedWordGroupsManifest();
    switch (result.status) {
      case DictionaryWordGroupsFetchStatus.loaded:
        final manifest = result.manifest!;
        // Never replace a newer active server manifest with a stale lower one.
        if (!DictionaryWordGroupsRegistry.isNewerOrEqualManifest(manifest)) {
          return DictionaryWordGroupsRegistry.activeManifest;
        }
        if (!DictionaryWordGroupsRegistry.isManifestCoherentWithCatalogue(
          manifest,
          entries: entries,
          catalogueVersion: catalogueVersion,
        )) {
          // New manifest requires a newer catalogue or references entries not
          // yet present locally: refresh catalogue once before activating.
          try {
            entries = await _loadVersionAware(forceServer: true);
            catalogueVersion = usesDefaultBackend
                ? (_cachedVersion ?? groupsStore.knownCatalogueVersion)
                : groupsStore.knownCatalogueVersion;
          } catch (_) {
            // Keep prior coherent grouping when catalogue refresh fails.
            return DictionaryWordGroupsRegistry.activeManifest;
          }
          if (!DictionaryWordGroupsRegistry.isManifestCoherentWithCatalogue(
            manifest,
            entries: entries,
            catalogueVersion: catalogueVersion,
          )) {
            return DictionaryWordGroupsRegistry.activeManifest;
          }
        }
        DictionaryWordGroupsRegistry.setActiveManifest(manifest);
        if (usesDefaultBackend) {
          _groupsCachedAt = clock();
          unawaited(
            DictionaryLocalCache.writeWordGroups(manifest, scope: scope),
          );
        }
        return manifest;
      case DictionaryWordGroupsFetchStatus.notFound:
        if (usesDefaultBackend) {
          _groupsCachedAt = clock();
        }
        return DictionaryWordGroupsRegistry.activeManifest;
      case DictionaryWordGroupsFetchStatus.invalid:
      case DictionaryWordGroupsFetchStatus.error:
        // Retain last-known-good supported version or bundled fallback.
        return DictionaryWordGroupsRegistry.activeManifest;
    }
  }

  /// Clears the session cache (used after admin publication or in tests).
  static void invalidateCache() {
    _cachedEntriesFuture = null;
    _refreshingFuture = null;
    _resolvedCachedEntries = null;
    _cachedVersion = null;
    _cachedUpdatedAtMs = null;
    _cachedAt = null;
    _groupsRefreshFuture = null;
    _groupsCachedAt = null;
    _groupsLocalHydrated = false;
    entriesNotifier.value = null;
    DictionaryWordGroupsRegistry.resetToBundled();
    unawaited(DictionaryLocalCache.clear());
  }

  Future<Map<String, String>> skillLabels() => _store.loadSkillLabels();

  Future<List<DictionaryEntry>> load() async {
    final entries = await _store.loadPublishedEntries();
    if (usesDefaultBackend) {
      return _storeCache(entries);
    }
    return entries;
  }

  Future<void> call(String function, Map<String, dynamic> data) =>
      _store.executeAction(function, data);

  /// Pre-warms App Check / verification before contributor submission clicks.
  void warmUpSubmissionVerification() {
    final store = _store;
    if (store is FirebaseDictionaryStore) {
      store.warmUpSubmissionVerification();
    }
  }

  Future<void> approveAndPublishImages({
    required String suggestionId,
    required int expectedRevision,
    required List<Map<String, dynamic>> imageDecisions,
    String? heroImageId,
    String note = '',
  }) => _store.executeAction('editDictionary', {
    'action': 'approve_and_publish',
    'id': suggestionId,
    'expectedRevision': expectedRevision,
    'imageDecisions': imageDecisions,
    if (heroImageId != null && heroImageId.isNotEmpty)
      'heroImageId': heroImageId,
    'note': note,
  });

  Future<List<Map<String, dynamic>>> loadSuggestions({int limit = 100}) =>
      _store.loadSuggestions(limit: limit);

  Future<List<Map<String, dynamic>>> loadMySuggestions(
    String contributorUid, {
    int limit = 50,
  }) => _store.loadMySuggestions(contributorUid, limit: limit);

  Future<List<DictionaryEntry>> loadDrafts() => _store.loadDrafts();

  Future<DictionaryEntry?> loadDraft(String entryId) =>
      _store.loadDraft(entryId);

  Future<List<Map<String, dynamic>>> loadSuggestionHistory(
    String suggestionId, {
    int limit = 30,
  }) => _store.loadSuggestionHistory(suggestionId, limit: limit);

  Future<List<Map<String, dynamic>>> loadEntryRevisions(String entryId) =>
      _store.loadEntryRevisions(entryId);

  Future<Map<String, Map<String, dynamic>>> resolveContributorIdentities(
    List<String> uids,
  ) => _store.resolveContributorIdentities(uids);

  Future<Map<String, Map<String, dynamic>>> loadContributorModerationStatuses(
    List<String> uids,
  ) => _store.loadContributorModerationStatuses(uids);

  Future<List<Map<String, dynamic>>> loadContributorModerationHistory(
    String uid, {
    int limit = 30,
  }) => _store.loadContributorModerationHistory(uid, limit: limit);

  Future<void> suspendContributor({
    required String uid,
    required String reason,
  }) => _store.executeAction('editDictionary', {
    'action': 'suspend_contributor',
    'uid': uid,
    'reason': reason,
  });

  Future<void> restoreContributor({required String uid, String reason = ''}) =>
      _store.executeAction('editDictionary', {
        'action': 'restore_contributor',
        'uid': uid,
        'reason': reason,
      });

  static String _normalizeSearchPhrase(String raw) {
    return raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[\u2013\u2014\-]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  static RegExp _wordPrefixPattern(String normalizedQuery) {
    return RegExp(
      r'(?:^|[^\p{L}\p{N}])' + RegExp.escape(normalizedQuery),
      unicode: true,
      caseSensitive: false,
    );
  }

  static bool _matchesWordPrefix(String haystack, RegExp pattern) {
    if (haystack.trim().isEmpty) return false;
    return pattern.hasMatch(_normalizeSearchPhrase(haystack));
  }

  static DictionaryEntry? resolve(List<DictionaryEntry> entries, String value) {
    final needle = value.toLowerCase().trim();
    if (needle.isEmpty) return null;
    final published = entries.where((entry) => entry.published).toList();
    // 1. Exact ID or slug always resolves to its historical meaning.
    for (final entry in published) {
      if (entry.id == needle || entry.slug == needle) return entry;
    }
    // 2. Curated multi-meaning group lookup resolves to the first published
    // sense so the grouped card opens with all published senses visible.
    final group = dictionaryWordGroupForSlug(needle);
    if (group != null) {
      final senses = resolvePublishedGroupSenses(group, published);
      if (senses.isNotEmpty) return senses.first.entry;
    }
    // 3. Exact term or synonym match (including hyphen/space variants).
    final normalizedNeedle = _normalizeSearchPhrase(needle);
    final meanings = published
        .where(
          (entry) => [entry.term, ...entry.strings('synonyms')].any((name) {
            final lower = name.toLowerCase().trim();
            return lower == needle ||
                _normalizeSearchPhrase(lower) == normalizedNeedle;
          }),
        )
        .toList();
    if (meanings.length == 1) return meanings.single;
    return null;
  }

  static List<DictionaryEntry> search(
    List<DictionaryEntry> entries, {
    String query = '',
    String? category,
    String? letter,
  }) {
    final rawNeedle = query.trim().toLowerCase();
    final normalizedNeedle = _normalizeSearchPhrase(query);
    final pattern = normalizedNeedle.isEmpty
        ? null
        : _wordPrefixPattern(normalizedNeedle);

    final scored = <({DictionaryEntry entry, int rank, String sortKey})>[];
    for (final entry in entries) {
      if (!entry.published) continue;
      if (category != null && !entry.strings('categories').contains(category)) {
        continue;
      }
      final group = dictionaryWordGroupForEntryId(entry.id);
      final displayTitle = group != null ? group.headword : entry.term;
      if (letter != null &&
          !entry.term.toUpperCase().startsWith(letter) &&
          !displayTitle.toUpperCase().startsWith(letter)) {
        continue;
      }
      if (pattern == null) {
        scored.add((entry: entry, rank: 0, sortKey: entry.term.toLowerCase()));
        continue;
      }

      final rank = _searchRank(
        entry,
        group: group,
        rawNeedle: rawNeedle,
        normalizedNeedle: normalizedNeedle,
        pattern: pattern,
      );
      if (rank == null) continue;
      scored.add((entry: entry, rank: rank, sortKey: entry.term.toLowerCase()));
    }

    scored.sort((a, b) {
      final byRank = a.rank.compareTo(b.rank);
      if (byRank != 0) return byRank;
      return a.sortKey.compareTo(b.sortKey);
    });
    return [for (final item in scored) item.entry];
  }

  static int? _searchRank(
    DictionaryEntry entry, {
    required DictionaryWordGroup? group,
    required String rawNeedle,
    required String normalizedNeedle,
    required RegExp pattern,
  }) {
    final termLower = entry.term.toLowerCase().trim();
    final termNorm = _normalizeSearchPhrase(entry.term);
    if (entry.id == rawNeedle ||
        entry.slug == rawNeedle ||
        termLower == rawNeedle ||
        termNorm == normalizedNeedle ||
        (group != null &&
            (group.slug == rawNeedle ||
                group.headword.toLowerCase() == rawNeedle))) {
      return 0;
    }

    final synonyms = entry.strings('synonyms');
    if (synonyms.any((s) {
          final lower = s.toLowerCase().trim();
          return lower == rawNeedle ||
              _normalizeSearchPhrase(lower) == normalizedNeedle;
        }) ||
        (group != null && group.lookupKeys.contains(rawNeedle))) {
      return 1;
    }

    if (_matchesWordPrefix(entry.term, pattern) ||
        (group != null && _matchesWordPrefix(group.headword, pattern))) {
      return 2;
    }

    if (synonyms.any((s) => _matchesWordPrefix(s, pattern)) ||
        (group != null &&
            group.lookupKeys.any((k) => _matchesWordPrefix(k, pattern)))) {
      return 3;
    }

    if (_matchesWordPrefix(entry.definition, pattern)) {
      return 4;
    }
    return null;
  }

  static String newSubmissionId() {
    final random = Random.secure();
    return List.generate(
      24,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }
}
