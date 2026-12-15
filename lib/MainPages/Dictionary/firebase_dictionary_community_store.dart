// ignore_for_file: lines_longer_than_80_chars

import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:horseandriderscompanion/Initialization/firebase_emulators.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_models.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_groups.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/firebase_dictionary_store.dart';
import 'package:http/http.dart' as http;

/// Firebase implementation of [DictionaryCommunityStore] reading public
/// Firestore collections and executing verified writes through
/// `dictionaryCommunity` and `moderateDictionaryCommunity`.
class FirebaseDictionaryCommunityStore implements DictionaryCommunityStore {
  FirebaseDictionaryCommunityStore({
    this.firestore,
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

  final FirebaseFirestore? firestore;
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

  FirebaseFirestore? get _maybeDb {
    if (firestore != null) return firestore;
    if (Firebase.apps.isEmpty) return null;
    return FirebaseFirestore.instance;
  }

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

  Future<Map<String, dynamic>> _callCallable(
    String functionName,
    Map<String, dynamic> data,
  ) async {
    final emulator = useEmulatorOverride ?? FirebaseEmulators.enabled;
    final projectId = projectIdOverride ?? Firebase.app().options.projectId;
    final uri = emulator
        ? Uri.http(
            '127.0.0.1:5001',
            '/demo-horse-rules/us-central1/$functionName',
          )
        : Uri.https(
            'us-central1-$projectId.cloudfunctions.net',
            '/$functionName',
          );
    final token = idTokenProvider != null
        ? await idTokenProvider!()
        : await FirebaseAuth.instance.currentUser?.getIdToken();
    String? appCheck;
    if (!emulator && functionName == 'dictionaryCommunity') {
      appCheck = await FirebaseDictionaryStore.obtainAppCheckToken(
        projectId: projectId,
        isWeb: isWebOverride ?? kIsWeb,
        configuredSiteKey: recaptchaSiteKeyOverride,
        webHostOverride: webHostOverride,
        activateAppCheck: activateAppCheck,
        getAppCheckToken: getAppCheckToken,
      );
    }
    final headers = {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
      if (appCheck != null && appCheck.isNotEmpty)
        'X-Firebase-AppCheck': appCheck,
    };
    final response =
        await (httpClient != null
                ? httpClient!.post(
                    uri,
                    headers: headers,
                    body: jsonEncode({'data': data}),
                  )
                : http.post(
                    uri,
                    headers: headers,
                    body: jsonEncode({'data': data}),
                  ))
            .timeout(const Duration(seconds: 25));

    Map<String, dynamic>? decoded;
    try {
      final raw = jsonDecode(response.body);
      if (raw is Map) decoded = raw.cast<String, dynamic>();
    } on FormatException {
      decoded = null;
    }
    if (decoded == null) {
      throw StateError('Could not complete the request. Please try again.');
    }
    if (response.statusCode != 200 || decoded['error'] != null) {
      final err = (decoded['error'] as Map?)?.cast<String, dynamic>();
      final message = (err?['message'] as String?)?.trim();
      throw StateError(
        message != null && message.isNotEmpty
            ? message
            : 'Could not complete the request.',
      );
    }
    return (decoded['result'] as Map?)?.cast<String, dynamic>() ?? const {};
  }

  static bool _isConnectivityFailure(Object error) {
    if (error is TimeoutException) return true;
    if (error is FirebaseException) {
      final code = error.code.toLowerCase();
      return code == 'unavailable' ||
          code == 'deadline-exceeded' ||
          code == 'network-request-failed';
    }
    return false;
  }

  Future<DictionaryCommunityConfig> _fetchConfigServer(
    FirebaseFirestore db,
  ) async {
    final snap = await db
        .collection('DictionaryConfig')
        .doc('community')
        .get(const GetOptions(source: Source.server));
    if (!snap.exists) return const DictionaryCommunityConfig();
    return DictionaryCommunityConfig.fromJson(snap.data());
  }

  @override
  Future<DictionaryCommunityConfig> loadConfig() async {
    final db = _maybeDb;
    if (db == null) return const DictionaryCommunityConfig();
    try {
      return await _fetchConfigServer(db);
    } catch (_) {
      return const DictionaryCommunityConfig();
    }
  }

  @override
  Stream<DictionaryCommunityConfig> watchConfig() {
    final db = _maybeDb;
    if (db == null) return Stream.value(const DictionaryCommunityConfig());
    return db
        .collection('DictionaryConfig')
        .doc('community')
        .snapshots(includeMetadataChanges: true)
        .map(
          (snap) => snap.exists
              ? DictionaryCommunityConfig.fromJson(snap.data())
              : const DictionaryCommunityConfig(),
        )
        .handleError((_) {});
  }

  @override
  Future<ResolvedPrimaryDefinition> loadPrimaryForMeaning(
    String meaningId, {
    DictionaryCommunityConfig? config,
  }) async {
    final db = _maybeDb;
    if (db == null) {
      return const ResolvedPrimaryDefinition(
        source: PrimaryDefinitionSource.baseline,
      );
    }
    try {
      final liveConfig = config ?? await _fetchConfigServer(db);
      if (!liveConfig.enabled) {
        await DictionaryCommunityOfflineCache.clearPrimary(
          cacheScope: cacheScope,
          meaningId: meaningId,
        );
        return const ResolvedPrimaryDefinition(
          source: PrimaryDefinitionSource.baseline,
        );
      }
      final summarySnap = await db
          .collection('DictionaryCommunitySummary')
          .doc(meaningId)
          .get(const GetOptions(source: Source.server));
      if (!summarySnap.exists) {
        await DictionaryCommunityOfflineCache.clearPrimary(
          cacheScope: cacheScope,
          meaningId: meaningId,
        );
        return const ResolvedPrimaryDefinition(
          source: PrimaryDefinitionSource.baseline,
        );
      }
      final summary = DictionaryCommunitySummary.fromJson(
        summarySnap.data()!,
        docId: meaningId,
      );
      if (!summary.matchesConfig(liveConfig)) {
        await DictionaryCommunityOfflineCache.clearPrimary(
          cacheScope: cacheScope,
          meaningId: meaningId,
        );
        return ResolvedPrimaryDefinition(
          source: PrimaryDefinitionSource.baseline,
          summary: summary,
          staleConfigWarning: true,
        );
      }
      if (summary.primaryOverride.mode == 'pin_baseline') {
        await DictionaryCommunityOfflineCache.clearPrimary(
          cacheScope: cacheScope,
          meaningId: meaningId,
        );
        return ResolvedPrimaryDefinition(
          source: PrimaryDefinitionSource.adminPinnedBaseline,
          summary: summary,
          publicReason: summary.primaryOverride.publicReason,
        );
      }
      final activePostId = summary.activePrimaryPostId;
      if (activePostId == null || activePostId.isEmpty) {
        await DictionaryCommunityOfflineCache.clearPrimary(
          cacheScope: cacheScope,
          meaningId: meaningId,
        );
        return ResolvedPrimaryDefinition(
          source: PrimaryDefinitionSource.baseline,
          summary: summary,
        );
      }
      final postSnap = await db
          .collection('DictionaryCommunityPosts')
          .doc(activePostId)
          .get(const GetOptions(source: Source.server));
      if (!postSnap.exists) {
        await DictionaryCommunityOfflineCache.clearPrimary(
          cacheScope: cacheScope,
          meaningId: meaningId,
        );
        return ResolvedPrimaryDefinition(
          source: PrimaryDefinitionSource.baseline,
          summary: summary,
        );
      }
      final post = DictionaryCommunityPost.fromJson(
        postSnap.data()!,
        docId: postSnap.id,
      );
      if (!post.isVisible ||
          !post.isDefinition ||
          post.meaningId != meaningId ||
          post.contentRevision != summary.activePrimaryPostRevision) {
        await DictionaryCommunityOfflineCache.clearPrimary(
          cacheScope: cacheScope,
          meaningId: meaningId,
        );
        return ResolvedPrimaryDefinition(
          source: PrimaryDefinitionSource.baseline,
          summary: summary,
        );
      }

      unawaited(
        DictionaryCommunityOfflineCache.savePrimary(
          cacheScope: cacheScope,
          meaningId: meaningId,
          summary: summary,
          post: post,
        ),
      );
      return ResolvedPrimaryDefinition(
        source: summary.primaryOverride.mode == 'pin_post'
            ? PrimaryDefinitionSource.adminPinnedPost
            : PrimaryDefinitionSource.communityTop,
        post: post,
        summary: summary,
        publicReason: summary.primaryOverride.publicReason,
      );
    } catch (err) {
      if (!_isConnectivityFailure(err)) {
        await DictionaryCommunityOfflineCache.clearPrimary(
          cacheScope: cacheScope,
          meaningId: meaningId,
        );
        return const ResolvedPrimaryDefinition(
          source: PrimaryDefinitionSource.baseline,
        );
      }
      final cached = await DictionaryCommunityOfflineCache.readPrimary(
        cacheScope: cacheScope,
        meaningId: meaningId,
      );
      if (cached != null) {
        if (config != null &&
            (!config.enabled ||
                cached.summary == null ||
                !cached.summary!.matchesConfig(config))) {
          await DictionaryCommunityOfflineCache.clearPrimary(
            cacheScope: cacheScope,
            meaningId: meaningId,
          );
          if (!config.enabled) {
            return const ResolvedPrimaryDefinition(
              source: PrimaryDefinitionSource.baseline,
              isOfflineCached: true,
            );
          }
          return ResolvedPrimaryDefinition(
            source: PrimaryDefinitionSource.baseline,
            summary: cached.summary,
            staleConfigWarning: cached.summary != null,
            isOfflineCached: true,
          );
        }
        return cached;
      }
      return const ResolvedPrimaryDefinition(
        source: PrimaryDefinitionSource.baseline,
        isOfflineCached: true,
      );
    }
  }

  @override
  Stream<ResolvedPrimaryDefinition> watchPrimaryForMeaning(String meaningId) {
    final db = _maybeDb;
    if (db == null) {
      return Stream.value(
        const ResolvedPrimaryDefinition(
          source: PrimaryDefinitionSource.baseline,
        ),
      );
    }
    return Stream<ResolvedPrimaryDefinition>.multi((controller) {
      var active = true;
      var requestGen = 0;
      var latestConfig = const DictionaryCommunityConfig();
      DocumentSnapshot<Map<String, dynamic>>? latestSummarySnap;
      var hasConfigSnap = false;
      var hasSummarySnap = false;
      String? watchedPostId;
      DocumentSnapshot<Map<String, dynamic>>? latestPostSnap;
      var hasPostSnap = false;
      var postDeniedOrInvalid = false;

      StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? configSub;
      StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? summarySub;
      StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? postSub;

      void emit(int gen, ResolvedPrimaryDefinition value) {
        if (active && !controller.isClosed && gen == requestGen) {
          controller.add(value);
        }
      }

      Future<void> clearCache(int gen) async {
        await DictionaryCommunityOfflineCache.clearPrimary(
          cacheScope: cacheScope,
          meaningId: meaningId,
        );
        if (gen != requestGen || !active) return;
      }

      Future<ResolvedPrimaryDefinition?> readCompatibleCache(int gen) async {
        final cached = await DictionaryCommunityOfflineCache.readPrimary(
          cacheScope: cacheScope,
          meaningId: meaningId,
        );
        if (!active || gen != requestGen || cached == null) return null;
        if (hasConfigSnap) {
          if (!latestConfig.enabled) {
            await clearCache(gen);
            return const ResolvedPrimaryDefinition(
              source: PrimaryDefinitionSource.baseline,
              isOfflineCached: true,
            );
          }
          if (cached.summary == null ||
              !cached.summary!.matchesConfig(latestConfig)) {
            await clearCache(gen);
            return ResolvedPrimaryDefinition(
              source: PrimaryDefinitionSource.baseline,
              summary: cached.summary,
              staleConfigWarning: cached.summary != null,
              isOfflineCached: true,
            );
          }
        }
        return cached;
      }

      Future<void> handleConnectivityError() async {
        final gen = ++requestGen;
        final cached = await readCompatibleCache(gen);
        if (!active || gen != requestGen) return;
        if (cached != null) {
          emit(gen, cached);
          return;
        }
        emit(
          gen,
          const ResolvedPrimaryDefinition(
            source: PrimaryDefinitionSource.baseline,
            isOfflineCached: true,
          ),
        );
      }

      Future<void> evaluate() async {
        if (!active || !hasConfigSnap || !hasSummarySnap) return;
        final gen = ++requestGen;
        if (!latestConfig.enabled) {
          await postSub?.cancel();
          postSub = null;
          watchedPostId = null;
          latestPostSnap = null;
          hasPostSnap = false;
          await clearCache(gen);
          emit(
            gen,
            const ResolvedPrimaryDefinition(
              source: PrimaryDefinitionSource.baseline,
            ),
          );
          return;
        }
        final summarySnap = latestSummarySnap!;
        final fromCache = summarySnap.metadata.isFromCache;

        if (!summarySnap.exists || summarySnap.data() == null) {
          if (fromCache) {
            final cached = await readCompatibleCache(gen);
            if (!active || gen != requestGen) return;
            if (cached != null) {
              emit(gen, cached);
              return;
            }
          } else {
            await clearCache(gen);
          }
          emit(
            gen,
            const ResolvedPrimaryDefinition(
              source: PrimaryDefinitionSource.baseline,
            ),
          );
          return;
        }

        final summary = DictionaryCommunitySummary.fromJson(
          summarySnap.data()!,
          docId: meaningId,
        );
        if (!summary.matchesConfig(latestConfig)) {
          await postSub?.cancel();
          postSub = null;
          watchedPostId = null;
          latestPostSnap = null;
          hasPostSnap = false;
          await clearCache(gen);
          emit(
            gen,
            ResolvedPrimaryDefinition(
              source: PrimaryDefinitionSource.baseline,
              summary: summary,
              staleConfigWarning: true,
            ),
          );
          return;
        }
        if (summary.primaryOverride.mode == 'pin_baseline') {
          await postSub?.cancel();
          postSub = null;
          watchedPostId = null;
          await clearCache(gen);
          emit(
            gen,
            ResolvedPrimaryDefinition(
              source: PrimaryDefinitionSource.adminPinnedBaseline,
              summary: summary,
              publicReason: summary.primaryOverride.publicReason,
            ),
          );
          return;
        }

        final targetPostId = summary.activePrimaryPostId;
        if (targetPostId == null || targetPostId.isEmpty) {
          await postSub?.cancel();
          postSub = null;
          watchedPostId = null;
          latestPostSnap = null;
          hasPostSnap = false;
          if (!fromCache) {
            await clearCache(gen);
          }
          emit(
            gen,
            ResolvedPrimaryDefinition(
              source: PrimaryDefinitionSource.baseline,
              summary: summary,
            ),
          );
          return;
        }

        if (watchedPostId != targetPostId) {
          await postSub?.cancel();
          watchedPostId = targetPostId;
          latestPostSnap = null;
          hasPostSnap = false;
          postDeniedOrInvalid = false;
          postSub = db
              .collection('DictionaryCommunityPosts')
              .doc(targetPostId)
              .snapshots(includeMetadataChanges: true)
              .listen(
                (snap) {
                  latestPostSnap = snap;
                  hasPostSnap = true;
                  postDeniedOrInvalid = false;
                  unawaited(evaluate());
                },
                onError: (Object err) {
                  if (_isConnectivityFailure(err)) {
                    unawaited(handleConnectivityError());
                  } else {
                    postDeniedOrInvalid = true;
                    hasPostSnap = true;
                    latestPostSnap = null;
                    unawaited(evaluate());
                  }
                },
              );
          return;
        }

        if (!hasPostSnap) return;
        if (postDeniedOrInvalid ||
            latestPostSnap == null ||
            !latestPostSnap!.exists ||
            latestPostSnap!.data() == null) {
          await clearCache(gen);
          emit(
            gen,
            ResolvedPrimaryDefinition(
              source: PrimaryDefinitionSource.baseline,
              summary: summary,
            ),
          );
          return;
        }

        final postSnap = latestPostSnap!;
        final post = DictionaryCommunityPost.fromJson(
          postSnap.data()!,
          docId: postSnap.id,
        );
        if (!post.isVisible ||
            !post.isDefinition ||
            post.meaningId != meaningId ||
            post.contentRevision != summary.activePrimaryPostRevision) {
          await clearCache(gen);
          emit(
            gen,
            ResolvedPrimaryDefinition(
              source: PrimaryDefinitionSource.baseline,
              summary: summary,
            ),
          );
          return;
        }

        final anyCached = fromCache || postSnap.metadata.isFromCache;
        if (!anyCached) {
          unawaited(
            DictionaryCommunityOfflineCache.savePrimary(
              cacheScope: cacheScope,
              meaningId: meaningId,
              summary: summary,
              post: post,
            ),
          );
        }
        emit(
          gen,
          ResolvedPrimaryDefinition(
            source: summary.primaryOverride.mode == 'pin_post'
                ? PrimaryDefinitionSource.adminPinnedPost
                : PrimaryDefinitionSource.communityTop,
            post: post,
            summary: summary,
            isOfflineCached: anyCached,
            publicReason: summary.primaryOverride.publicReason,
          ),
        );
      }

      configSub = db
          .collection('DictionaryConfig')
          .doc('community')
          .snapshots(includeMetadataChanges: true)
          .listen(
            (snap) {
              hasConfigSnap = true;
              latestConfig = snap.exists
                  ? DictionaryCommunityConfig.fromJson(snap.data())
                  : const DictionaryCommunityConfig();
              unawaited(evaluate());
            },
            onError: (_) {
              hasConfigSnap = true;
              unawaited(evaluate());
            },
          );

      summarySub = db
          .collection('DictionaryCommunitySummary')
          .doc(meaningId)
          .snapshots(includeMetadataChanges: true)
          .listen(
            (snap) {
              latestSummarySnap = snap;
              hasSummarySnap = true;
              unawaited(evaluate());
            },
            onError: (Object err) {
              if (_isConnectivityFailure(err)) {
                unawaited(handleConnectivityError());
              } else {
                final gen = ++requestGen;
                unawaited(
                  clearCache(gen).then(
                    (_) => emit(
                      gen,
                      const ResolvedPrimaryDefinition(
                        source: PrimaryDefinitionSource.baseline,
                      ),
                    ),
                  ),
                );
              }
            },
          );

      controller.onCancel = () async {
        active = false;
        await Future.wait([
          configSub?.cancel() ?? Future<void>.value(),
          summarySub?.cancel() ?? Future<void>.value(),
          postSub?.cancel() ?? Future<void>.value(),
        ]);
      };
    });
  }

  @override
  Future<DictionaryCommunityPost?> loadPostById(String postId) async {
    final db = _maybeDb;
    if (db == null || postId.trim().isEmpty) return null;
    final snap = await db
        .collection('DictionaryCommunityPosts')
        .doc(postId.trim())
        .get();
    if (!snap.exists || snap.data() == null) return null;
    final post = DictionaryCommunityPost.fromJson(snap.data()!, docId: snap.id);
    return post.isVisible ? post : null;
  }

  @override
  Stream<int> watchPostsInvalidation({
    List<String> meaningIds = const [],
    String? groupId,
    String? targetScope,
    int watchLimit = 30,
  }) {
    final db = _maybeDb;
    if (db == null) return const Stream<int>.empty();
    final queries = <Query<Map<String, dynamic>>>[];
    if (targetScope != null) {
      queries.add(
        db
            .collection('DictionaryCommunityPosts')
            .where('targetScope', isEqualTo: targetScope)
            .where('visibility', isEqualTo: 'visible')
            .orderBy('createdAt', descending: true)
            .limit(watchLimit),
      );
    } else {
      if (groupId != null && groupId.isNotEmpty) {
        queries.add(
          db
              .collection('DictionaryCommunityPosts')
              .where('groupId', isEqualTo: groupId)
              .where('targetScope', isEqualTo: 'group')
              .where('visibility', isEqualTo: 'visible')
              .orderBy('createdAt', descending: true)
              .limit(watchLimit),
        );
      }
      for (final mid in meaningIds) {
        queries.add(
          db
              .collection('DictionaryCommunityPosts')
              .where('meaningId', isEqualTo: mid)
              .where('visibility', isEqualTo: 'visible')
              .orderBy('createdAt', descending: true)
              .limit(watchLimit),
        );
      }
    }
    if (queries.isEmpty) return const Stream<int>.empty();
    return Stream<int>.multi((controller) {
      var active = true;
      var seq = 0;
      final subs = <StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>[];
      for (final q in queries) {
        var first = true;
        var prevFromCache = false;
        subs.add(
          q.snapshots(includeMetadataChanges: true).listen(
            (snap) {
              if (first) {
                first = false;
                prevFromCache = snap.metadata.isFromCache;
                return;
              }
              final fromCache = snap.metadata.isFromCache;
              final cacheToServer = prevFromCache && !fromCache;
              prevFromCache = fromCache;
              if (!cacheToServer && snap.docChanges.isEmpty) {
                return;
              }
              if (active && !controller.isClosed) {
                controller.add(++seq);
              }
            },
            onError: (_) {},
          ),
        );
      }
      controller.onCancel = () async {
        active = false;
        await Future.wait([for (final s in subs) s.cancel()]);
      };
    });
  }

  @override
  Future<DictionaryCommunityPostsPage> loadPosts({
    List<String> meaningIds = const [],
    String? groupId,
    String? targetScope,
    int pageSize = 10,
    Object? cursor,
  }) async {
    final db = _maybeDb;
    if (db == null) {
      return const DictionaryCommunityPostsPage(items: [], hasMore: false);
    }
    if (targetScope != null) {
      var q = db
          .collection('DictionaryCommunityPosts')
          .where('targetScope', isEqualTo: targetScope)
          .where('visibility', isEqualTo: 'visible')
          .orderBy('createdAt', descending: true);
      if (cursor is DocumentSnapshot) q = q.startAfterDocument(cursor);
      final snap = await q.limit(pageSize + 1).get();
      final hasMore = snap.docs.length > pageSize;
      final docs = hasMore ? snap.docs.sublist(0, pageSize) : snap.docs;
      return DictionaryCommunityPostsPage(
        items: [
          for (final d in docs)
            DictionaryCommunityPost.fromJson(d.data(), docId: d.id),
        ],
        hasMore: hasMore,
        nextCursor: docs.isEmpty ? null : docs.last,
      );
    }

    // Single stream uses cursor pagination; G2 aggregate merges stable stream cursors.
    final streamQueries = <String, Query<Map<String, dynamic>>>{};
    if (groupId != null && groupId.isNotEmpty) {
      streamQueries['group:$groupId'] = db
          .collection('DictionaryCommunityPosts')
          .where('groupId', isEqualTo: groupId)
          .where('targetScope', isEqualTo: 'group')
          .where('visibility', isEqualTo: 'visible')
          .orderBy('createdAt', descending: true);
    }
    for (final mid in meaningIds) {
      streamQueries['meaning:$mid'] = db
          .collection('DictionaryCommunityPosts')
          .where('meaningId', isEqualTo: mid)
          .where('visibility', isEqualTo: 'visible')
          .orderBy('createdAt', descending: true);
    }
    if (streamQueries.isEmpty) {
      return const DictionaryCommunityPostsPage(items: [], hasMore: false);
    }
    if (streamQueries.length == 1) {
      var q = streamQueries.values.first;
      if (cursor is DocumentSnapshot) q = q.startAfterDocument(cursor);
      final snap = await q.limit(pageSize + 1).get();
      final hasMore = snap.docs.length > pageSize;
      final docs = hasMore ? snap.docs.sublist(0, pageSize) : snap.docs;
      return DictionaryCommunityPostsPage(
        items: [
          for (final d in docs)
            DictionaryCommunityPost.fromJson(d.data(), docId: d.id),
        ],
        hasMore: hasMore,
        nextCursor: hasMore && docs.isNotEmpty ? docs.last : null,
      );
    }

    final prevCursor = cursor is _AggregatePostsCursor
        ? cursor
        : const _AggregatePostsCursor(
            lastDocByStream: {},
            exhaustedStreams: {},
          );
    final entriesToQuery = [
      for (final entry in streamQueries.entries)
        if (!prevCursor.exhaustedStreams.contains(entry.key)) entry,
    ];
    if (entriesToQuery.isEmpty) {
      return const DictionaryCommunityPostsPage(items: [], hasMore: false);
    }

    final snaps = await Future.wait([
      for (final entry in entriesToQuery)
        (prevCursor.lastDocByStream[entry.key] != null
                ? entry.value.startAfterDocument(
                    prevCursor.lastDocByStream[entry.key]!,
                  )
                : entry.value)
            .limit(pageSize + 1)
            .get(),
    ]);

    final fetchedMoreByStream = <String, bool>{};
    final itemsByStream =
        <
          String,
          List<
            ({
              DocumentSnapshot<Map<String, dynamic>> doc,
              DictionaryCommunityPost post,
            })
          >
        >{};
    final dedupedByPostId =
        <
          String,
          ({
            String streamKey,
            DocumentSnapshot<Map<String, dynamic>> doc,
            DictionaryCommunityPost post,
          })
        >{};

    for (var i = 0; i < entriesToQuery.length; i++) {
      final streamKey = entriesToQuery[i].key;
      final snap = snaps[i];
      fetchedMoreByStream[streamKey] = snap.docs.length > pageSize;
      final candidateDocs = snap.docs.length > pageSize
          ? snap.docs.sublist(0, pageSize)
          : snap.docs;
      final list =
          <
            ({
              DocumentSnapshot<Map<String, dynamic>> doc,
              DictionaryCommunityPost post,
            })
          >[];
      for (final doc in candidateDocs) {
        final p = DictionaryCommunityPost.fromJson(doc.data(), docId: doc.id);
        if (!p.isVisible) continue;
        list.add((doc: doc, post: p));
        dedupedByPostId.putIfAbsent(
          p.postId,
          () => (streamKey: streamKey, doc: doc, post: p),
        );
      }
      itemsByStream[streamKey] = list;
    }

    final ordered = dedupedByPostId.values.toList()
      ..sort((a, b) {
        final cmp = b.post.createdAtMs.compareTo(a.post.createdAtMs);
        return cmp != 0 ? cmp : b.post.postId.compareTo(a.post.postId);
      });

    final selected = ordered.length > pageSize
        ? ordered.sublist(0, pageSize)
        : ordered;
    final selectedIds = {for (final item in selected) item.post.postId};

    final nextLastDocByStream = Map<String, DocumentSnapshot<Map<String, dynamic>>>.from(
      prevCursor.lastDocByStream,
    );
    final nextExhausted = Set<String>.from(prevCursor.exhaustedStreams);

    for (final entry in itemsByStream.entries) {
      final streamKey = entry.key;
      final streamList = entry.value;
      final emittedInStream = [
        for (final row in streamList)
          if (selectedIds.contains(row.post.postId)) row,
      ];
      if (emittedInStream.isNotEmpty) {
        nextLastDocByStream[streamKey] = emittedInStream.last.doc;
      }
      final allEmitted = emittedInStream.length == streamList.length;
      if (!(fetchedMoreByStream[streamKey] ?? false) && allEmitted) {
        nextExhausted.add(streamKey);
      }
    }

    final hasMore = nextExhausted.length < streamQueries.length;
    return DictionaryCommunityPostsPage(
      items: [for (final s in selected) s.post],
      hasMore: hasMore,
      nextCursor: hasMore
          ? _AggregatePostsCursor(
              lastDocByStream: nextLastDocByStream,
              exhaustedStreams: nextExhausted,
            )
          : null,
    );
  }

  @override
  Future<DictionaryCommunityRepliesPage> loadRepliesPage(
    String postId, {
    int pageSize = 25,
    Object? cursor,
  }) async {
    final db = _maybeDb;
    if (db == null) {
      return const DictionaryCommunityRepliesPage(items: [], hasMore: false);
    }
    var q = db
        .collection('DictionaryCommunityPosts')
        .doc(postId)
        .collection('Replies')
        .where('visibility', isEqualTo: 'visible')
        .orderBy('createdAt');
    if (cursor is DocumentSnapshot) q = q.startAfterDocument(cursor);
    final snap = await q.limit(pageSize + 1).get();
    final hasMore = snap.docs.length > pageSize;
    final docs = hasMore ? snap.docs.sublist(0, pageSize) : snap.docs;
    return DictionaryCommunityRepliesPage(
      items: [
        for (final d in docs)
          DictionaryCommunityReply.fromJson(d.data(), docId: d.id),
      ],
      hasMore: hasMore,
      nextCursor: hasMore && docs.isNotEmpty ? docs.last : null,
    );
  }

  @override
  Future<List<DictionaryCommunityReply>> loadReplies(String postId) async =>
      (await loadRepliesPage(postId, pageSize: 50)).items;

  @override
  Future<DictionaryMemberActivityPage> loadMyActivityPage(
    String uid, {
    int pageSize = 25,
    Object? cursor,
  }) async {
    final db = _maybeDb;
    if (db == null || uid.trim().isEmpty) {
      return const DictionaryMemberActivityPage(items: [], hasMore: false);
    }
    var q = db
        .collection('DictionaryMemberActivity')
        .doc(uid.trim())
        .collection('Items')
        .orderBy('updatedAt', descending: true);
    if (cursor is DocumentSnapshot) q = q.startAfterDocument(cursor);
    final snap = await q.limit(pageSize + 1).get();
    final hasMore = snap.docs.length > pageSize;
    final docs = hasMore ? snap.docs.sublist(0, pageSize) : snap.docs;
    return DictionaryMemberActivityPage(
      items: [
        for (final d in docs)
          DictionaryMemberActivityItem.fromJson(d.data(), itemKey: d.id),
      ],
      hasMore: hasMore,
      nextCursor: hasMore && docs.isNotEmpty ? docs.last : null,
    );
  }

  @override
  Future<Map<String, DictionaryMemberActivityItem>> loadMyActivityByKeys(
    String uid,
    List<String> itemKeys,
  ) async {
    final db = _maybeDb;
    final cleanUid = uid.trim();
    if (db == null || cleanUid.isEmpty || itemKeys.isEmpty) return const {};
    final uniqueKeys = itemKeys.toSet().toList();
    final col = db
        .collection('DictionaryMemberActivity')
        .doc(cleanUid)
        .collection('Items');
    final snaps = await Future.wait(uniqueKeys.map((k) => col.doc(k).get()));
    final result = <String, DictionaryMemberActivityItem>{};
    for (var i = 0; i < uniqueKeys.length; i++) {
      final snap = snaps[i];
      if (snap.exists && snap.data() != null) {
        result[uniqueKeys[i]] = DictionaryMemberActivityItem.fromJson(
          snap.data()!,
          itemKey: snap.id,
        );
      }
    }
    return result;
  }

  @override
  Future<List<DictionaryMemberActivityItem>> loadMyActivity(String uid) async =>
      (await loadMyActivityPage(uid, pageSize: 100)).items;

  @override
  Future<String> createPost({
    required String operationId,
    required String kind,
    required String targetScope,
    String? meaningId,
    String? groupId,
    String? proposedTerm,
    String definition = '',
    String explanation = '',
    String usage = '',
    String regionalUsage = '',
    List<String> examples = const [],
    List<String> synonyms = const [],
    List<String> sourceLinks = const [],
    String body = '',
    String? displayName,
    bool creditConsent = false,
    String? supersedesPostId,
  }) async {
    final res = await _callCallable('dictionaryCommunity', {
      'action': 'create_post',
      'operationId': operationId,
      'kind': kind,
      'targetScope': targetScope,
      if (meaningId != null) 'meaningId': meaningId,
      if (groupId != null) 'groupId': groupId,
      if (proposedTerm != null) 'proposedTerm': proposedTerm,
      'definition': definition,
      'explanation': explanation,
      'usage': usage,
      'regionalUsage': regionalUsage,
      'examples': examples,
      'synonyms': synonyms,
      'sourceLinks': sourceLinks,
      'body': body,
      if (displayName != null) 'displayName': displayName,
      'creditConsent': creditConsent,
      if (supersedesPostId != null) 'supersedesPostId': supersedesPostId,
    });
    return (res['postId'] as String?) ?? '';
  }

  @override
  Future<int> editPost({
    required String postId,
    required int expectedContentRevision,
    String? proposedTerm,
    String definition = '',
    String explanation = '',
    String usage = '',
    String regionalUsage = '',
    List<String> examples = const [],
    List<String> synonyms = const [],
    List<String> sourceLinks = const [],
    String body = '',
  }) async {
    final res = await _callCallable('dictionaryCommunity', {
      'action': 'edit_post',
      'postId': postId,
      'expectedContentRevision': expectedContentRevision,
      if (proposedTerm != null) 'proposedTerm': proposedTerm,
      'definition': definition,
      'explanation': explanation,
      'usage': usage,
      'regionalUsage': regionalUsage,
      'examples': examples,
      'synonyms': synonyms,
      'sourceLinks': sourceLinks,
      'body': body,
    });
    return (res['contentRevision'] as num?)?.toInt() ??
        expectedContentRevision + 1;
  }

  @override
  Future<void> withdrawPost(String postId) => _callCallable(
    'dictionaryCommunity',
    {'action': 'withdraw_post', 'postId': postId},
  );

  @override
  Future<void> updateCreditConsent({
    required String postId,
    required bool creditConsent,
  }) => _callCallable('dictionaryCommunity', {
    'action': 'update_credit_consent',
    'postId': postId,
    'creditConsent': creditConsent,
  });

  @override
  Future<String> createReply({
    required String operationId,
    required String postId,
    required String body,
    String? displayName,
  }) async {
    final res = await _callCallable('dictionaryCommunity', {
      'action': 'create_reply',
      'operationId': operationId,
      'postId': postId,
      'body': body,
      if (displayName != null) 'displayName': displayName,
    });
    return (res['replyId'] as String?) ?? '';
  }

  @override
  Future<void> withdrawReply({
    required String postId,
    required String replyId,
  }) => _callCallable('dictionaryCommunity', {
    'action': 'withdraw_reply',
    'postId': postId,
    'replyId': replyId,
  });

  @override
  Future<({int helpfulCount, bool contentLocked})> setHelpful({
    required String postId,
    required bool helpful,
    int? expectedContentRevision,
    String? displayName,
  }) async {
    final res = await _callCallable('dictionaryCommunity', {
      'action': 'set_helpful',
      'targetType': 'post',
      'targetId': postId,
      'helpful': helpful,
      if (expectedContentRevision != null)
        'expectedContentRevision': expectedContentRevision,
      if (displayName != null) 'displayName': displayName,
    });
    return (
      helpfulCount: (res['helpfulCount'] as num?)?.toInt() ?? 0,
      contentLocked: res['contentLocked'] == true,
    );
  }

  @override
  Future<String> reportContent({
    required String targetType,
    required String targetId,
    String? postId,
    required String reason,
    String details = '',
    String? displayName,
  }) async {
    final res = await _callCallable('dictionaryCommunity', {
      'action': 'report_content',
      'targetType': targetType,
      'targetId': targetId,
      if (postId != null) 'postId': postId,
      'reason': reason,
      'details': details,
      if (displayName != null) 'displayName': displayName,
    });
    return (res['reportId'] as String?) ?? '';
  }

  @override
  Future<DictionaryCommunityReportsPage> loadReportsPage({
    String? status,
    int pageSize = 25,
    Object? cursor,
  }) async {
    final db = _maybeDb;
    if (db == null) {
      return const DictionaryCommunityReportsPage(items: [], hasMore: false);
    }
    Query<Map<String, dynamic>> q = db.collection('DictionaryReports');
    if (status == 'resolved') {
      q = q.where('status', whereIn: const ['action_taken', 'dismissed']);
    } else if (status != null && status.isNotEmpty) {
      q = q.where('status', isEqualTo: status);
    }
    q = q.orderBy('createdAt', descending: true);
    if (cursor is DocumentSnapshot) q = q.startAfterDocument(cursor);
    final snap = await q.limit(pageSize + 1).get();
    final hasMore = snap.docs.length > pageSize;
    final docs = hasMore ? snap.docs.sublist(0, pageSize) : snap.docs;
    return DictionaryCommunityReportsPage(
      items: [
        for (final d in docs)
          DictionaryCommunityReport.fromJson(d.data(), docId: d.id),
      ],
      hasMore: hasMore,
      nextCursor: hasMore && docs.isNotEmpty ? docs.last : null,
    );
  }

  @override
  Future<List<DictionaryCommunityReport>> loadReports({String? status}) async =>
      (await loadReportsPage(status: status, pageSize: 50)).items;

  @override
  Future<List<DictionaryCommunityReportHistoryEvent>> loadReportHistory(
    String reportId,
  ) async {
    final db = _maybeDb;
    if (db == null) return const [];
    final snap = await db
        .collection('DictionaryReports')
        .doc(reportId)
        .collection('History')
        .orderBy('at')
        .limit(30)
        .get();
    return [
      for (final d in snap.docs)
        DictionaryCommunityReportHistoryEvent.fromJson(d.data(), eventId: d.id),
    ];
  }

  @override
  Future<void> hidePost({required String postId, required String reason}) =>
      _callCallable('moderateDictionaryCommunity', {
        'action': 'hide_post',
        'postId': postId,
        'reason': reason,
      });

  @override
  Future<void> restorePost({required String postId, String reason = ''}) =>
      _callCallable('moderateDictionaryCommunity', {
        'action': 'restore_post',
        'postId': postId,
        'reason': reason,
      });

  @override
  Future<void> hideReply({
    required String postId,
    required String replyId,
    required String reason,
  }) => _callCallable('moderateDictionaryCommunity', {
    'action': 'hide_reply',
    'postId': postId,
    'replyId': replyId,
    'reason': reason,
  });

  @override
  Future<void> restoreReply({
    required String postId,
    required String replyId,
    String reason = '',
  }) => _callCallable('moderateDictionaryCommunity', {
    'action': 'restore_reply',
    'postId': postId,
    'replyId': replyId,
    'reason': reason,
  });

  @override
  Future<void> resolveReport({
    required String reportId,
    required String resolution,
    String note = '',
  }) => _callCallable('moderateDictionaryCommunity', {
    'action': 'resolve_report',
    'reportId': reportId,
    'resolution': resolution,
    'note': note,
  });

  @override
  Future<DictionaryCommunityAuthorRef> getPostAuthorRef({
    required String targetType,
    required String targetId,
    String? postId,
  }) async {
    final res = await _callCallable('moderateDictionaryCommunity', {
      'action': 'get_post_author_ref',
      'targetType': targetType,
      'targetId': targetId,
      if (postId != null) 'postId': postId,
    });
    return DictionaryCommunityAuthorRef.fromJson(res);
  }

  @override
  Future<void> suspendContributor({
    required String targetType,
    required String targetId,
    String? postId,
    required String reason,
  }) => _callCallable('moderateDictionaryCommunity', {
    'action': 'suspend_contributor',
    'targetType': targetType,
    'targetId': targetId,
    if (postId != null) 'postId': postId,
    'reason': reason,
  });

  @override
  Future<void> restoreContributor({
    required String uid,
    String reason = '',
  }) => _callCallable('moderateDictionaryCommunity', {
    'action': 'restore_contributor',
    'uid': uid,
    'reason': reason,
  });

  @override
  Future<({
    String? uid,
    int invalidatedCount,
    List<String> affectedMeaningIds,
    bool incomplete,
  })>
  invalidateContributorVotes({
    String? uid,
    String? targetType,
    String? targetId,
    String? postId,
    required String reason,
    int limit = 25,
  }) async {
    final res = await _callCallable('moderateDictionaryCommunity', {
      'action': 'invalidate_contributor_votes',
      if (uid != null && uid.isNotEmpty) 'uid': uid,
      if (targetType != null) 'targetType': targetType,
      if (targetId != null) 'targetId': targetId,
      if (postId != null) 'postId': postId,
      'reason': reason,
      'limit': limit,
    });
    final resolvedUid = res['uid'] as String?;
    return (
      uid: (resolvedUid == null || resolvedUid.trim().isEmpty)
          ? null
          : resolvedUid.trim(),
      invalidatedCount: (res['invalidatedCount'] as num?)?.toInt() ?? 0,
      affectedMeaningIds:
          (res['affectedMeaningIds'] as List<dynamic>? ?? const [])
              .whereType<String>()
              .toList(),
      incomplete: res['incomplete'] == true,
    );
  }

  @override
  Future<DictionaryCommunitySummary?> loadSummary(String meaningId) async {
    final db = _maybeDb;
    if (db == null) return null;
    final snap = await db
        .collection('DictionaryCommunitySummary')
        .doc(meaningId)
        .get(const GetOptions(source: Source.server));
    if (!snap.exists || snap.data() == null) return null;
    return DictionaryCommunitySummary.fromJson(snap.data()!, docId: meaningId);
  }

  @override
  Future<DictionaryCommunityConfigUpdateResult> setCommunityConfig({
    required bool enabled,
    required int minPrimaryVotes,
    String reason = '',
  }) async {
    final res = await _callCallable('moderateDictionaryCommunity', {
      'action': 'set_community_config',
      'enabled': enabled,
      'minPrimaryVotes': minPrimaryVotes,
      if (reason.trim().isNotEmpty) 'reason': reason.trim(),
    });
    return _parseConfigUpdateResult(res);
  }

  @override
  Future<DictionaryCommunityConfigUpdateResult>
  recomputeCommunitySummaries() async {
    final res = await _callCallable('moderateDictionaryCommunity', {
      'action': 'recompute_community_summaries',
    });
    return _parseConfigUpdateResult(res);
  }

  DictionaryCommunityConfigUpdateResult _parseConfigUpdateResult(
    Map<String, dynamic> res,
  ) => DictionaryCommunityConfigUpdateResult(
    config: DictionaryCommunityConfig(
      enabled: res['enabled'] == true,
      minPrimaryVotes: (res['minPrimaryVotes'] as num?)?.toInt() ?? 5,
      rankingConfigVersion:
          (res['rankingConfigVersion'] as num?)?.toInt() ?? 1,
    ),
    recomputedCount: (res['recomputedCount'] as num?)?.toInt() ?? 0,
    incomplete: res['incomplete'] == true,
  );

  @override
  Future<void> setPrimaryOverride({
    required String meaningId,
    required String mode,
    String? postId,
    int? expectedContentRevision,
    String? publicReason,
  }) => _callCallable('moderateDictionaryCommunity', {
    'action': 'set_primary_override',
    'meaningId': meaningId,
    'mode': mode,
    if (postId != null) 'postId': postId,
    if (expectedContentRevision != null)
      'expectedContentRevision': expectedContentRevision,
    if (publicReason != null && publicReason.trim().isNotEmpty)
      'publicReason': publicReason.trim(),
  });

  @override
  Future<void> setPostOutcome({
    required String postId,
    required String reviewStatus,
    String? resolutionNote,
    String? linkedEntryId,
    String? duplicateOfPostId,
  }) => _callCallable('moderateDictionaryCommunity', {
    'action': 'set_post_outcome',
    'postId': postId,
    'reviewStatus': reviewStatus,
    if (resolutionNote != null && resolutionNote.trim().isNotEmpty)
      'resolutionNote': resolutionNote.trim(),
    if (linkedEntryId != null && linkedEntryId.trim().isNotEmpty)
      'linkedEntryId': linkedEntryId.trim(),
    if (duplicateOfPostId != null && duplicateOfPostId.trim().isNotEmpty)
      'duplicateOfPostId': duplicateOfPostId.trim(),
  });

  @override
  Future<({int manifestVersion, int groupCount})> publishWordGroups({
    required int expectedManifestVersion,
    required int minCatalogueVersion,
    required List<DictionaryWordGroup> groups,
    List<String> retiredGroupIds = const [],
    bool allowEmptyManifest = false,
    String? note,
  }) async {
    final res = await _callCallable('moderateDictionaryCommunity', {
      'action': 'publish_groups',
      'operationId': newCommunityOperationId('pub_g'),
      'expectedManifestVersion': expectedManifestVersion,
      'minCatalogueVersion': minCatalogueVersion,
      'groups': [for (final g in groups) g.toJson()],
      if (retiredGroupIds.isNotEmpty) 'retiredGroupIds': retiredGroupIds,
      if (allowEmptyManifest) 'allowEmptyManifest': true,
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
    });
    return (
      manifestVersion: (res['manifestVersion'] as num?)?.toInt() ??
          expectedManifestVersion + 1,
      groupCount: (res['groupCount'] as num?)?.toInt() ?? groups.length,
    );
  }
}

class _AggregatePostsCursor {
  const _AggregatePostsCursor({
    required this.lastDocByStream,
    required this.exhaustedStreams,
  });

  final Map<String, DocumentSnapshot<Map<String, dynamic>>> lastDocByStream;
  final Set<String> exhaustedStreams;
}
