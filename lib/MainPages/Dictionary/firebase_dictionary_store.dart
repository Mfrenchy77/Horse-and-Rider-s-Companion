import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:horseandriderscompanion/Initialization/firebase_emulators.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_groups.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_store.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/asset_curriculum_v2_loader.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/skill_tree_v2_helpers.dart';
import 'package:http/http.dart' as http;

/// Firebase (Cloud Firestore + Cloud Functions + App Check) adapter for
/// [DictionaryStore].
///
/// Isolates all Firebase SDK dependencies for the Equestrian Dictionary so
/// UI widgets, matcher logic, and reactive caching remain backend-neutral.
class FirebaseDictionaryStore
    implements DictionaryStore, DictionaryWordGroupsStore {
  FirebaseDictionaryStore({
    this.firestore,
    this.bundle,
    @visibleForTesting this.httpClient,
    @visibleForTesting this.isWebOverride,
    @visibleForTesting this.useEmulatorOverride,
    @visibleForTesting this.projectIdOverride,
    @visibleForTesting this.recaptchaSiteKeyOverride,
    @visibleForTesting this.webHostOverride,
    @visibleForTesting this.idTokenProvider,
    @visibleForTesting this.activateAppCheck,
    @visibleForTesting this.getAppCheckToken,
  });

  /// Convenience factory accepting an untyped legacy `FirebaseFirestore?`
  /// reference without forcing callers to import `cloud_firestore`.
  factory FirebaseDictionaryStore.fromLegacyFirestore(
    Object? firestore, {
    AssetBundle? bundle,
  }) => FirebaseDictionaryStore(
    firestore: firestore is FirebaseFirestore ? firestore : null,
    bundle: bundle,
  );

  static const String _productionProjectId = 'horse-and-riders-compani-d2bd4';
  static const String _defaultProductionWebRecaptchaSiteKey =
      '6LeFXhwpAAAAAFgd08o3AW1cnwkGryOd6zzX1cVl';

  final FirebaseFirestore? firestore;
  final AssetBundle? bundle;
  @visibleForTesting
  final http.Client? httpClient;
  @visibleForTesting
  final bool? isWebOverride;
  @visibleForTesting
  final bool? useEmulatorOverride;
  @visibleForTesting
  final String? projectIdOverride;
  @visibleForTesting
  final String? recaptchaSiteKeyOverride;
  @visibleForTesting
  final String? webHostOverride;
  @visibleForTesting
  final Future<String?> Function()? idTokenProvider;
  @visibleForTesting
  final Future<void> Function(String siteKey)? activateAppCheck;
  @visibleForTesting
  final Future<String?> Function()? getAppCheckToken;
  static bool _appCheckActivated = false;
  static Future<void>? _appCheckActivationFuture;
  static Future<void>? _appCheckTokenWarmUpFuture;

  /// Resolves the public reCAPTCHA v3 site key for web App Check.
  ///
  /// Uses `DICTIONARY_RECAPTCHA_SITE_KEY` when provided at build time, falling
  /// back to the committed production web site key only when running against
  /// the production Firebase project so unconfigured builds fail closed.
  static String resolveWebRecaptchaSiteKey({
    required String projectId,
    String? configuredSiteKey,
  }) {
    final configured =
        (configuredSiteKey ??
                const String.fromEnvironment('DICTIONARY_RECAPTCHA_SITE_KEY'))
            .trim();
    if (configured.isNotEmpty) return configured;
    if (projectId == _productionProjectId) {
      return _defaultProductionWebRecaptchaSiteKey;
    }
    return '';
  }

  /// Resets cached App Check activation state between unit tests.
  @visibleForTesting
  static void resetAppCheckForTesting() {
    _appCheckActivated = false;
    _appCheckActivationFuture = null;
    _appCheckTokenWarmUpFuture = null;
  }

  /// Pre-warms web App Check activation and an initial verification token while
  /// a contributor views a submission dialog so Submit does not stall.
  void warmUpSubmissionVerification() {
    final emulator = useEmulatorOverride ?? FirebaseEmulators.enabled;
    final isWeb = isWebOverride ?? kIsWeb;
    if (emulator || !isWeb || _isLocalWebHost(isWeb)) {
      return;
    }
    if (projectIdOverride == null && Firebase.apps.isEmpty) return;
    final projectId = projectIdOverride ?? Firebase.app().options.projectId;
    final siteKey = resolveWebRecaptchaSiteKey(
      projectId: projectId,
      configuredSiteKey: recaptchaSiteKeyOverride,
    );
    if (siteKey.isEmpty) return;
    unawaited(
      _warmUpActivationAndToken(
        siteKey: siteKey,
        isWeb: isWeb,
      ).catchError((Object _) {}),
    );
  }

  Future<void> _warmUpActivationAndToken({
    required String siteKey,
    required bool isWeb,
  }) async {
    await _ensureAppCheckActivated(
      siteKey: siteKey,
      isWeb: isWeb,
      activateAppCheck: activateAppCheck,
    );
    final pendingToken = _appCheckTokenWarmUpFuture ??= (() async {
      if (getAppCheckToken != null) {
        await getAppCheckToken!();
      } else {
        await FirebaseAppCheck.instance.getToken();
      }
    })();
    try {
      await pendingToken;
    } catch (_) {
      if (identical(_appCheckTokenWarmUpFuture, pendingToken)) {
        _appCheckTokenWarmUpFuture = null;
      }
      rethrow;
    }
  }

  static Future<void> _ensureAppCheckActivated({
    required String siteKey,
    required bool isWeb,
    Future<void> Function(String siteKey)? activateAppCheck,
  }) async {
    if (_appCheckActivated) return;
    final pending = _appCheckActivationFuture ??= (() async {
      if (activateAppCheck != null) {
        await activateAppCheck(siteKey);
      } else {
        await FirebaseAppCheck.instance.activate(
          providerWeb: isWeb ? ReCaptchaV3Provider(siteKey) : null,
        );
      }
      _appCheckActivated = true;
    })();
    try {
      await pending;
    } finally {
      if (identical(_appCheckActivationFuture, pending)) {
        _appCheckActivationFuture = null;
      }
    }
  }

  /// Activates App Check (Web reCAPTCHA v3 or native Play Integrity /
  /// DeviceCheck) on first use in a retry-safe manner and returns a token.
  static Future<String> obtainAppCheckToken({
    required String projectId,
    required bool isWeb,
    String? configuredSiteKey,
    String? webHostOverride,
    Future<void> Function(String siteKey)? activateAppCheck,
    Future<String?> Function()? getAppCheckToken,
  }) async {
    final siteKey = resolveWebRecaptchaSiteKey(
      projectId: projectId,
      configuredSiteKey: configuredSiteKey,
    );
    if (isWeb && siteKey.isEmpty) {
      throw StateError(
        'Dictionary submissions are awaiting verification setup. '
        'Please try again later.',
      );
    }
    final isLocalHost = _isLocalHost(isWeb, webHostOverride: webHostOverride);
    if (!_appCheckActivated) {
      try {
        await _ensureAppCheckActivated(
          siteKey: siteKey,
          isWeb: isWeb,
          activateAppCheck: activateAppCheck,
        );
      } catch (_) {
        throw _buildVerificationFailureError(isLocalHost: isLocalHost);
      }
    }
    final String? appCheck;
    try {
      appCheck = getAppCheckToken != null
          ? await getAppCheckToken()
          : await FirebaseAppCheck.instance.getToken();
    } catch (_) {
      throw _buildVerificationFailureError(isLocalHost: isLocalHost);
    }
    if (appCheck == null || appCheck.trim().isEmpty) {
      throw _buildVerificationFailureError(isLocalHost: isLocalHost);
    }
    return appCheck;
  }

  static bool _isLocalHost(bool isWeb, {String? webHostOverride}) {
    if (!isWeb) return false;
    final host = (webHostOverride ?? Uri.base.host).trim().toLowerCase();
    return host == 'localhost' ||
        host == '127.0.0.1' ||
        host == '::1' ||
        host == '[::1]';
  }

  static StateError _buildVerificationFailureError({
    required bool isLocalHost,
  }) {
    if (isLocalHost) {
      return StateError(
        'App verification is unavailable on localhost against production '
        'Firebase. Test on an authorized production domain or run with '
        'Firebase emulators.',
      );
    }
    return StateError(
      'Could not verify this submission right now. Check your connection or '
      'disable script blockers for this site, then try again.',
    );
  }

  FirebaseFirestore get _db => firestore ?? FirebaseFirestore.instance;

  bool get usesDefaultBackend => firestore == null && bundle == null;

  int? _lastKnownCatalogueVersion;

  @override
  int? get knownCatalogueVersion => _lastKnownCatalogueVersion;

  @override
  String get cacheScope {
    final emulator = useEmulatorOverride ?? FirebaseEmulators.enabled;
    final project =
        projectIdOverride ??
        (Firebase.apps.isNotEmpty
            ? Firebase.app().options.projectId
            : 'default');
    return '${emulator ? 'emu' : 'prod'}_$project';
  }

  @override
  Future<DictionaryWordGroupsFetchResult>
  loadPublishedWordGroupsManifest() async {
    if (firestore == null && Firebase.apps.isEmpty) {
      return const DictionaryWordGroupsFetchResult(
        status: DictionaryWordGroupsFetchStatus.notFound,
      );
    }
    try {
      final snap = await _db
          .collection('DictionaryPublic')
          .doc('groups')
          .get(const GetOptions(source: Source.server));
      if (!snap.exists) {
        return const DictionaryWordGroupsFetchResult(
          status: DictionaryWordGroupsFetchStatus.notFound,
        );
      }
      final parsed = DictionaryWordGroupsManifest.tryParse(snap.data());
      if (parsed == null) {
        return const DictionaryWordGroupsFetchResult(
          status: DictionaryWordGroupsFetchStatus.invalid,
        );
      }
      return DictionaryWordGroupsFetchResult(
        status: DictionaryWordGroupsFetchStatus.loaded,
        manifest: parsed,
      );
    } catch (_) {
      return const DictionaryWordGroupsFetchResult(
        status: DictionaryWordGroupsFetchStatus.error,
      );
    }
  }

  @override
  Future<Map<String, String>> loadSkillLabels() async {
    final skills = await AssetCurriculumV2Loader(bundle: bundle).loadSkills();
    return {
      for (final skill in skills)
        skill.id:
            '${skill.subject.name == 'horse' ? 'Horse' : 'Rider'} · '
            '${realmDisplayLabel(skill.realm)} · ${skill.name}',
    };
  }

  @override
  Future<List<DictionaryEntry>> loadPublishedEntries() async {
    final result = await loadPublishedEntriesVersioned();
    return result.entries;
  }

  /// Loads published Dictionary entries, checking `DictionaryPublic/catalogue`
  /// first so callers with a matching local [cachedVersion] or
  /// [cachedUpdatedAtMs] avoid scanning every doc in `DictionaryEntries`.
  Future<
    ({
      List<DictionaryEntry> entries,
      int? version,
      int? updatedAtMs,
      int? groupsVersion,
    })
  >
  loadPublishedEntriesVersioned({
    List<DictionaryEntry>? cachedEntries,
    int? cachedVersion,
    int? cachedUpdatedAtMs,
    bool forceServer = false,
  }) async {
    if (firestore != null || Firebase.apps.isNotEmpty) {
      final db = _db;
      final getOptions = forceServer
          ? const GetOptions(source: Source.server)
          : null;
      // A manifest distinguishes an intentionally empty catalogue from the
      // initial bundled collection before server publication begins, and tracks
      // catalogue version updates to avoid unnecessary collection scans.
      final DocumentSnapshot<Map<String, dynamic>> manifest;
      try {
        manifest = await db
            .collection('DictionaryPublic')
            .doc('catalogue')
            .get(const GetOptions(source: Source.server));
      } on FirebaseException catch (error) {
        // Before Dictionary rules are deployed, the existing default-deny
        // rules reject this new path. Only this initialization check may use
        // the approved bundle on denial; published-query failures must surface.
        if (error.code != 'permission-denied') rethrow;
        DocumentSnapshot<Map<String, dynamic>>? cachedManifest;
        try {
          cachedManifest = await db
              .collection('DictionaryPublic')
              .doc('catalogue')
              .get(const GetOptions(source: Source.cache));
        } on FirebaseException {
          // Older deployments have no cached Dictionary initialization record.
        }
        // A previously observed publication must never revert to starters when
        // access is subsequently denied.
        if (cachedManifest?.data()?['initialized'] == true) rethrow;
        return (
          entries: await _loadBundledEntries(),
          version: null,
          updatedAtMs: null,
          groupsVersion: null,
        );
      }
      final manifestData = manifest.data();
      if (manifestData?['initialized'] == true) {
        final remoteVersion = (manifestData?['version'] as num?)?.toInt();
        _lastKnownCatalogueVersion = remoteVersion;
        final remoteGroupsVersion = (manifestData?['groupsVersion'] as num?)
            ?.toInt();
        final remoteUpdatedAtMs = _sortTimestampMs(manifestData?['updatedAt']);
        final hasMatchingCache =
            !forceServer &&
            cachedEntries != null &&
            cachedEntries.isNotEmpty &&
            ((remoteVersion != null &&
                    remoteVersion > 0 &&
                    cachedVersion == remoteVersion) ||
                (remoteVersion == null &&
                    remoteUpdatedAtMs > 0 &&
                    cachedUpdatedAtMs == remoteUpdatedAtMs));
        if (hasMatchingCache) {
          return (
            entries: cachedEntries,
            version: remoteVersion,
            updatedAtMs: remoteUpdatedAtMs > 0 ? remoteUpdatedAtMs : null,
            groupsVersion: remoteGroupsVersion,
          );
        }

        final docs = await db
            .collection('DictionaryEntries')
            .where('status', isEqualTo: 'published')
            .get(getOptions);
        final loaded = docs.docs
            .map((doc) => DictionaryEntry(doc.data()))
            .where((entry) => entry.published)
            .toList();
        return (
          entries: loaded,
          version: remoteVersion,
          updatedAtMs: remoteUpdatedAtMs > 0 ? remoteUpdatedAtMs : null,
          groupsVersion: remoteGroupsVersion,
        );
      }
    }
    return (
      entries: await _loadBundledEntries(),
      version: null,
      updatedAtMs: null,
      groupsVersion: null,
    );
  }

  Future<List<DictionaryEntry>> _loadBundledEntries() async {
    final json = await (bundle ?? rootBundle).loadString(
      'functions/dictionary_seed.json',
    );
    return (jsonDecode(json) as List<dynamic>)
        .map(
          (item) => DictionaryEntry(
            (item as Map).cast<String, dynamic>(),
            bundled: true,
          ),
        )
        .where((entry) => entry.published)
        .toList();
  }

  bool _isLocalWebHost(bool isWeb) =>
      _isLocalHost(isWeb, webHostOverride: webHostOverride);

  /// Uses the same authenticated callable protocol as curriculum suggestions.
  Future<Map<String, dynamic>> _callCallable(
    String actionName,
    Map<String, dynamic> data,
  ) async {
    final emulator = useEmulatorOverride ?? FirebaseEmulators.enabled;
    final isWeb = isWebOverride ?? kIsWeb;
    final projectId = projectIdOverride ?? Firebase.app().options.projectId;
    final uri = emulator
        ? Uri.http(
            '127.0.0.1:5001',
            '/demo-horse-rules/us-central1/$actionName',
          )
        : Uri.https(
            'us-central1-$projectId.cloudfunctions.net',
            '/$actionName',
          );
    final token = idTokenProvider != null
        ? await idTokenProvider!()
        : await FirebaseAuth.instance.currentUser?.getIdToken();
    String? appCheck;
    if (!emulator && actionName == 'submitDictionarySuggestion') {
      appCheck = await obtainAppCheckToken(
        projectId: projectId,
        isWeb: isWeb,
        configuredSiteKey: recaptchaSiteKeyOverride,
        webHostOverride: webHostOverride,
        activateAppCheck: activateAppCheck,
        getAppCheckToken: getAppCheckToken,
      );
    }
    final headers = {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
      if (appCheck != null) 'X-Firebase-AppCheck': appCheck,
    };
    final body = jsonEncode({'data': data});
    final response =
        await (httpClient != null
                ? httpClient!.post(uri, headers: headers, body: body)
                : http.post(uri, headers: headers, body: body))
            .timeout(const Duration(seconds: 25));
    Map<String, dynamic>? result;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map) {
        result = decoded.cast<String, dynamic>();
      }
    } on FormatException {
      result = null;
    }
    if (result == null) {
      throw StateError('Could not complete the request. Please try again.');
    }
    if (response.statusCode != 200 || result['error'] != null) {
      final error = result['error'] is Map
          ? (result['error'] as Map).cast<String, dynamic>()
          : null;
      final message = (error?['message'] as String?)?.trim();
      if (actionName == 'submitDictionarySuggestion' &&
          response.statusCode == 401 &&
          (message == null ||
              message.isEmpty ||
              message.toLowerCase() == 'unauthorized')) {
        throw StateError(
          'App verification failed. Please reload the page and try again.',
        );
      }
      throw StateError(
        message != null && message.isNotEmpty
            ? message
            : 'Could not complete the request.',
      );
    }
    return (result['result'] as Map?)?.cast<String, dynamic>() ?? const {};
  }

  @override
  Future<void> executeAction(
    String actionName,
    Map<String, dynamic> data,
  ) async {
    await _callCallable(actionName, data);
  }

  @override
  Future<Map<String, Map<String, dynamic>>> resolveContributorIdentities(
    List<String> uids,
  ) async {
    final unique = <String>[];
    final seen = <String>{};
    for (final uid in uids) {
      final trimmed = uid.trim();
      if (trimmed.isEmpty || !seen.add(trimmed)) continue;
      unique.add(trimmed);
      if (unique.length >= 50) break;
    }
    if (unique.isEmpty) return const {};
    final payload = await _callCallable('editDictionary', {
      'action': 'resolve_contributors',
      'uids': unique,
    });
    final rawContributors = payload['contributors'];
    if (rawContributors is! Map) return const {};
    return {
      for (final entry in rawContributors.entries)
        if (entry.key is String && entry.value is Map)
          entry.key as String: (entry.value as Map).cast<String, dynamic>(),
    };
  }

  @override
  Future<Map<String, Map<String, dynamic>>> loadContributorModerationStatuses(
    List<String> uids,
  ) async {
    final unique = <String>[];
    final seen = <String>{};
    for (final uid in uids) {
      final trimmed = uid.trim();
      if (trimmed.isEmpty || !seen.add(trimmed)) continue;
      unique.add(trimmed);
    }
    if (unique.isEmpty) return const {};

    final result = <String, Map<String, dynamic>>{};
    for (var i = 0; i < unique.length; i += 30) {
      final chunk = unique.sublist(
        i,
        i + 30 > unique.length ? unique.length : i + 30,
      );
      final snap = await _db
          .collection('DictionaryContributorModeration')
          .where(FieldPath.documentId, whereIn: chunk)
          .get();
      for (final doc in snap.docs) {
        result[doc.id] = <String, dynamic>{...doc.data(), 'uid': doc.id};
      }
    }
    return result;
  }

  @override
  Future<List<Map<String, dynamic>>> loadContributorModerationHistory(
    String uid, {
    int limit = 30,
  }) async {
    final trimmed = uid.trim();
    if (trimmed.isEmpty) return const [];
    final snap = await _db
        .collection('DictionaryContributorModeration')
        .doc(trimmed)
        .collection('AuditEvents')
        .orderBy('at', descending: true)
        .limit(limit)
        .get();
    return snap.docs.map((doc) => doc.data()).toList();
  }

  @override
  Future<List<Map<String, dynamic>>> loadSuggestions({int limit = 100}) async {
    final snap = await _db
        .collection('DictionarySuggestions')
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .get();
    return snap.docs.map((doc) => {...doc.data(), 'id': doc.id}).toList();
  }

  @override
  Future<List<Map<String, dynamic>>> loadMySuggestions(
    String contributorUid, {
    int limit = 50,
  }) async {
    if (contributorUid.trim().isEmpty) return const [];
    final snap = await _db
        .collection('DictionarySuggestions')
        .where('contributorUid', isEqualTo: contributorUid)
        .limit(limit)
        .get();
    final items = snap.docs
        .map((doc) => <String, dynamic>{...doc.data(), 'id': doc.id})
        .toList();
    return items..sort(
      (a, b) => _sortTimestampMs(
        b['createdAt'],
      ).compareTo(_sortTimestampMs(a['createdAt'])),
    );
  }

  static int _sortTimestampMs(Object? value) {
    if (value is Timestamp) return value.millisecondsSinceEpoch;
    if (value is DateTime) return value.millisecondsSinceEpoch;
    if (value is String) {
      return DateTime.tryParse(value)?.millisecondsSinceEpoch ?? 0;
    }
    return 0;
  }

  @override
  Future<List<DictionaryEntry>> loadDrafts() async {
    final snap = await _db.collection('DictionaryDrafts').get();
    return snap.docs
        .map((doc) => DictionaryEntry({...doc.data(), 'id': doc.id}))
        .toList();
  }

  @override
  Future<DictionaryEntry?> loadDraft(String entryId) async {
    final snap = await _db.collection('DictionaryDrafts').doc(entryId).get();
    if (!snap.exists || snap.data() == null) return null;
    return DictionaryEntry({...snap.data()!, 'id': snap.id});
  }

  @override
  Future<List<Map<String, dynamic>>> loadSuggestionHistory(
    String suggestionId, {
    int limit = 30,
  }) async {
    final snap = await _db
        .collection('DictionarySuggestions')
        .doc(suggestionId)
        .collection('AuditEvents')
        .orderBy('at', descending: true)
        .limit(limit)
        .get();
    return snap.docs.map((doc) => doc.data()).toList();
  }

  @override
  Future<List<Map<String, dynamic>>> loadEntryRevisions(String entryId) async {
    final snap = await _db
        .collection('DictionaryDrafts')
        .doc(entryId)
        .collection('Revisions')
        .get();
    return snap.docs.map((doc) => doc.data()).toList()..sort(
      (a, b) => ((b['revision'] as int?) ?? 0).compareTo(
        (a['revision'] as int?) ?? 0,
      ),
    );
  }
}
