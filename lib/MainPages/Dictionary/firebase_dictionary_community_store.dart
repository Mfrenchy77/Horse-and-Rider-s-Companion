// ignore_for_file: lines_longer_than_80_chars

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:horseandriderscompanion/Initialization/firebase_emulators.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_models.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/firebase_dictionary_store.dart';
import 'package:http/http.dart' as http;

/// Firebase implementation of [DictionaryCommunityStore] reading public
/// Firestore collections and executing verified writes through
/// `dictionaryCommunity` and `moderateDictionaryCommunity`.
class FirebaseDictionaryCommunityStore implements DictionaryCommunityStore {
  FirebaseDictionaryCommunityStore({
    this.firestore,
    @visibleForTesting this.httpClient,
    @visibleForTesting this.useEmulatorOverride,
    @visibleForTesting this.projectIdOverride,
    @visibleForTesting this.idTokenProvider,
    @visibleForTesting this.getAppCheckToken,
  });

  final FirebaseFirestore? firestore;
  @visibleForTesting
  final http.Client? httpClient;
  @visibleForTesting
  final bool? useEmulatorOverride;
  @visibleForTesting
  final String? projectIdOverride;
  @visibleForTesting
  final Future<String?> Function()? idTokenProvider;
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
      try {
        if (getAppCheckToken != null) {
          appCheck = await getAppCheckToken!();
        } else {
          final siteKey = FirebaseDictionaryStore.resolveWebRecaptchaSiteKey(
            projectId: projectId,
          );
          if (kIsWeb && siteKey.isNotEmpty) {
            await FirebaseAppCheck.instance.activate(
              providerWeb: ReCaptchaV3Provider(siteKey),
            );
          }
          appCheck = await FirebaseAppCheck.instance.getToken();
        }
      } catch (_) {
        // Let server enforce App Check response when unavailable.
      }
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

  @override
  Future<DictionaryCommunityConfig> loadConfig() async {
    final db = _maybeDb;
    if (db == null) return const DictionaryCommunityConfig();
    try {
      final snap = await db
          .collection('DictionaryConfig')
          .doc('community')
          .get(const GetOptions(source: Source.server));
      if (!snap.exists) return const DictionaryCommunityConfig();
      return DictionaryCommunityConfig.fromJson(snap.data());
    } catch (_) {
      return const DictionaryCommunityConfig();
    }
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
      final liveConfig = config ?? await loadConfig();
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
    } catch (_) {
      final cached = await DictionaryCommunityOfflineCache.readPrimary(
        cacheScope: cacheScope,
        meaningId: meaningId,
      );
      if (cached != null) return cached;
      return const ResolvedPrimaryDefinition(
        source: PrimaryDefinitionSource.baseline,
        isOfflineCached: true,
      );
    }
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
          .orderBy('createdAt', descending: true)
          .limit(pageSize + 1);
      if (cursor is DocumentSnapshot) q = q.startAfterDocument(cursor);
      final snap = await q.get();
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

    // Single stream uses cursor pagination; G2 aggregate spans senses + general.
    final queries = <Query<Map<String, dynamic>>>[];
    if (groupId != null && groupId.isNotEmpty) {
      queries.add(
        db
            .collection('DictionaryCommunityPosts')
            .where('groupId', isEqualTo: groupId)
            .where('visibility', isEqualTo: 'visible')
            .orderBy('createdAt', descending: true),
      );
    }
    for (final mid in meaningIds) {
      queries.add(
        db
            .collection('DictionaryCommunityPosts')
            .where('meaningId', isEqualTo: mid)
            .where('visibility', isEqualTo: 'visible')
            .orderBy('createdAt', descending: true),
      );
    }
    if (queries.isEmpty) {
      return const DictionaryCommunityPostsPage(items: [], hasMore: false);
    }
    if (queries.length == 1) {
      var q = queries.first.limit(pageSize + 1);
      if (cursor is DocumentSnapshot) q = q.startAfterDocument(cursor);
      final snap = await q.get();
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

    final offset = cursor is int ? cursor : 0;
    final perQueryLimit = offset + pageSize + 1;
    final snaps = await Future.wait(
      queries.map((q) => q.limit(perQueryLimit).get()),
    );
    final byId = <String, DictionaryCommunityPost>{};
    for (final s in snaps) {
      for (final doc in s.docs) {
        final p = DictionaryCommunityPost.fromJson(doc.data(), docId: doc.id);
        if (p.isVisible) byId[p.postId] = p;
      }
    }
    final merged = byId.values.toList()
      ..sort((a, b) {
        final cmp = b.createdAtMs.compareTo(a.createdAtMs);
        return cmp != 0 ? cmp : b.postId.compareTo(a.postId);
      });
    final end = min(merged.length, offset + pageSize);
    return DictionaryCommunityPostsPage(
      items: offset >= merged.length ? const [] : merged.sublist(offset, end),
      hasMore: end < merged.length,
      nextCursor: end < merged.length ? end : null,
    );
  }

  @override
  Future<List<DictionaryCommunityReply>> loadReplies(String postId) async {
    final db = _maybeDb;
    if (db == null) return const [];
    final snap = await db
        .collection('DictionaryCommunityPosts')
        .doc(postId)
        .collection('Replies')
        .where('visibility', isEqualTo: 'visible')
        .orderBy('createdAt')
        .limit(50)
        .get();
    return [
      for (final d in snap.docs)
        DictionaryCommunityReply.fromJson(d.data(), docId: d.id),
    ];
  }

  @override
  Future<List<DictionaryMemberActivityItem>> loadMyActivity(String uid) async {
    final db = _maybeDb;
    if (db == null || uid.trim().isEmpty) return const [];
    final snap = await db
        .collection('DictionaryMemberActivity')
        .doc(uid.trim())
        .collection('Items')
        .orderBy('updatedAt', descending: true)
        .limit(100)
        .get();
    return [
      for (final d in snap.docs)
        DictionaryMemberActivityItem.fromJson(d.data(), itemKey: d.id),
    ];
  }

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
  Future<List<DictionaryCommunityReport>> loadReports({String? status}) async {
    final db = _maybeDb;
    if (db == null) return const [];
    Query<Map<String, dynamic>> q = db.collection('DictionaryReports');
    if (status != null && status.isNotEmpty) {
      q = q.where('status', isEqualTo: status);
    }
    final snap = await q.orderBy('createdAt', descending: true).limit(50).get();
    return [
      for (final d in snap.docs)
        DictionaryCommunityReport.fromJson(d.data(), docId: d.id),
    ];
  }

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
  Future<({int invalidatedCount, List<String> affectedMeaningIds, bool incomplete})>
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
    return (
      invalidatedCount: (res['invalidatedCount'] as num?)?.toInt() ?? 0,
      affectedMeaningIds:
          (res['affectedMeaningIds'] as List<dynamic>? ?? const [])
              .whereType<String>()
              .toList(),
      incomplete: res['incomplete'] == true,
    );
  }
}
