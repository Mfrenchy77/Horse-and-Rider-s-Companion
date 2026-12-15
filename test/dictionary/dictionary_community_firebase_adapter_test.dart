// ignore_for_file: lines_longer_than_80_chars

import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_community_models.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/firebase_dictionary_community_store.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/firebase_dictionary_store.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _UnavailableFirestore extends Fake implements FirebaseFirestore {
  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) =>
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'unavailable',
        message: 'Simulated offline network unavailable',
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'S1: permission-denied on hidden primary clears cache and returns baseline; unavailable uses cache',
    () async {
      final db = FakeFirebaseFirestore(
        securityRules: '''
          service cloud.firestore {
            match /databases/{database}/documents {
              match /DictionaryCommunitySummary/{id} { allow read, write: if true; }
              match /DictionaryCommunityPosts/{id} { allow write: if true; allow read: if false; }
            }
          }
        ''',
      );
      const summary = DictionaryCommunitySummary(
        meaningId: 'half-halt',
        summaryRevision: 1,
        activePrimaryPostId: 'cp_hidden',
        activePrimaryPostRevision: 1,
        activePrimaryHelpfulCount: 5,
      );
      const post = DictionaryCommunityPost(
        postId: 'cp_hidden',
        conversationKey: 'meaning:half-halt',
        targetScope: 'meaning',
        meaningId: 'half-halt',
        kind: 'definition',
        definition: 'Revoked cached definition',
        authorDisplayName: 'A Rider',
        helpfulCount: 5,
      );
      await db
          .collection('DictionaryCommunitySummary')
          .doc('half-halt')
          .set(summary.toJson());
      await db
          .collection('DictionaryCommunityPosts')
          .doc('cp_hidden')
          .set(post.toJson());

      final store = FirebaseDictionaryCommunityStore(
        firestore: db,
        projectIdOverride: 'demo-s1',
        useEmulatorOverride: true,
      );
      await DictionaryCommunityOfflineCache.savePrimary(
        cacheScope: store.cacheScope,
        meaningId: 'half-halt',
        summary: summary,
        post: post,
      );

      final denied = await store.loadPrimaryForMeaning(
        'half-halt',
        config: const DictionaryCommunityConfig(enabled: true),
      );
      expect(denied.post, isNull);
      expect(
        await DictionaryCommunityOfflineCache.readPrimary(
          cacheScope: store.cacheScope,
          meaningId: 'half-halt',
        ),
        isNull,
      );

      // Genuine unavailable error retains last-saved cache for matching config.
      await DictionaryCommunityOfflineCache.savePrimary(
        cacheScope: store.cacheScope,
        meaningId: 'half-halt',
        summary: summary,
        post: post,
      );
      final offlineStore = FirebaseDictionaryCommunityStore(
        firestore: _UnavailableFirestore(),
        projectIdOverride: 'demo-s1',
        useEmulatorOverride: true,
      );
      final cached = await offlineStore.loadPrimaryForMeaning(
        'half-halt',
        config: const DictionaryCommunityConfig(enabled: true),
      );
      expect(cached.isOfflineCached, isTrue);
      expect(cached.post?.postId, 'cp_hidden');

      // Known newer rankingConfigVersion rejects stale cached summary even offline.
      final staleOffline = await offlineStore.loadPrimaryForMeaning(
        'half-halt',
        config: const DictionaryCommunityConfig(
          enabled: true,
          rankingConfigVersion: 2,
        ),
      );
      expect(staleOffline.post, isNull);
      expect(staleOffline.staleConfigWarning, isTrue);
    },
  );

  test(
    'S2: watchPrimaryForMeaning reacts automatically to external hide and config version bumps',
    () async {
      final db = FakeFirebaseFirestore();
      await db.collection('DictionaryConfig').doc('community').set({
        'enabled': true,
        'minPrimaryVotes': 5,
        'rankingConfigVersion': 1,
      });
      await db.collection('DictionaryCommunitySummary').doc('half-halt').set({
        'meaningId': 'half-halt',
        'summaryRevision': 1,
        'rankingConfigVersion': 1,
        'minPrimaryVotes': 5,
        'activePrimaryPostId': 'cp_live',
        'activePrimaryPostRevision': 1,
        'activePrimaryHelpfulCount': 6,
      });
      await db.collection('DictionaryCommunityPosts').doc('cp_live').set({
        'postId': 'cp_live',
        'conversationKey': 'meaning:half-halt',
        'targetScope': 'meaning',
        'meaningId': 'half-halt',
        'kind': 'definition',
        'visibility': 'visible',
        'definition': 'Live community wording.',
        'authorDisplayName': 'Rider One',
        'helpfulCount': 6,
        'contentRevision': 1,
      });

      final store = FirebaseDictionaryCommunityStore(
        firestore: db,
        projectIdOverride: 'demo-s2',
        useEmulatorOverride: true,
      );
      final emissions = <ResolvedPrimaryDefinition>[];
      final sub = store.watchPrimaryForMeaning('half-halt').listen(emissions.add);
      await pumpEventQueue();
      expect(emissions.last.post?.postId, 'cp_live');

      // Moderator hides the post externally -> stream automatically falls back to baseline.
      await db.collection('DictionaryCommunityPosts').doc('cp_live').update({
        'visibility': 'hidden',
      });
      await pumpEventQueue();
      expect(emissions.last.post, isNull);

      // Post restored -> returns to community top; then config version bumps -> stale warning!
      await db.collection('DictionaryCommunityPosts').doc('cp_live').update({
        'visibility': 'visible',
      });
      await pumpEventQueue();
      expect(emissions.last.post?.postId, 'cp_live');

      await db.collection('DictionaryConfig').doc('community').update({
        'rankingConfigVersion': 2,
      });
      await pumpEventQueue();
      expect(emissions.last.post, isNull);
      expect(emissions.last.staleConfigWarning, isTrue);
      await sub.cancel();
    },
  );

  test(
    'S3: General query excludes sense posts sharing groupId and aggregate paging survives withdrawal',
    () async {
      final db = FakeFirebaseFirestore();
      await db.collection('DictionaryCommunityPosts').doc('cp_sense').set({
        'postId': 'cp_sense',
        'targetScope': 'meaning',
        'meaningId': 'pace-gait',
        'groupId': 'grp_pace',
        'kind': 'definition',
        'visibility': 'visible',
        'definition': 'A gait explanation',
        'createdAt': DateTime(2026),
      });
      await db.collection('DictionaryCommunityPosts').doc('cp_general').set({
        'postId': 'cp_general',
        'targetScope': 'group',
        'groupId': 'grp_pace',
        'kind': 'note',
        'visibility': 'visible',
        'body': 'General word question',
        'createdAt': DateTime(2026),
      });
      for (var i = 0; i < 8; i++) {
        await db.collection('DictionaryCommunityPosts').doc('cp_$i').set({
          'postId': 'cp_$i',
          'targetScope': 'group',
          'groupId': 'grp_other',
          'kind': 'note',
          'visibility': 'visible',
          'body': 'Note $i',
          'createdAt': DateTime(2026, 1, 1, 0, i),
        });
      }

      final store = FirebaseDictionaryCommunityStore(firestore: db);
      final generalOnly = await store.loadPosts(groupId: 'grp_pace');
      expect(generalOnly.items.map((p) => p.postId), ['cp_general']);

      final page1 = await store.loadPosts(
        groupId: 'grp_other',
        meaningIds: ['pace-gait'],
        pageSize: 2,
      );
      expect(page1.items.map((p) => p.postId), ['cp_7', 'cp_6']);
      expect(page1.hasMore, isTrue);

      await db
          .collection('DictionaryCommunityPosts')
          .doc('cp_7')
          .update({'visibility': 'removed'});

      final page2 = await store.loadPosts(
        groupId: 'grp_other',
        meaningIds: ['pace-gait'],
        pageSize: 2,
        cursor: page1.nextCursor,
      );
      expect(page2.items.map((p) => p.postId), ['cp_5', 'cp_4']);
      expect(page2.hasMore, isTrue);
    },
  );

  test(
    'S5: 51 reports, 55 replies, and 105 activity records remain reachable beyond page caps',
    () async {
      final db = FakeFirebaseFirestore();
      for (var i = 1; i <= 51; i++) {
        final id = 'rep_${i.toString().padLeft(3, '0')}';
        await db.collection('DictionaryReports').doc(id).set({
          'reportId': id,
          'targetType': 'post',
          'targetId': 'cp_1',
          'postId': 'cp_1',
          'reason': 'spam',
          'status': 'open',
          'createdAt': DateTime(2026, 1, 1, 0, i),
        });
      }
      for (var i = 1; i <= 55; i++) {
        final id = 'cr_${i.toString().padLeft(3, '0')}';
        await db
            .collection('DictionaryCommunityPosts')
            .doc('cp_1')
            .collection('Replies')
            .doc(id)
            .set({
              'replyId': id,
              'postId': 'cp_1',
              'body': 'Reply #$i',
              'authorDisplayName': 'Rider',
              'visibility': 'visible',
              'createdAt': DateTime(2026, 1, 1, 0, i),
            });
      }
      for (var i = 1; i <= 105; i++) {
        final key = 'vote_post_cp_${i.toString().padLeft(3, '0')}';
        await db
            .collection('DictionaryMemberActivity')
            .doc('uid-1')
            .collection('Items')
            .doc(key)
            .set({
              'role': 'vote',
              'targetType': 'post',
              'targetId': 'cp_${i.toString().padLeft(3, '0')}',
              'active': true,
              'updatedAt': DateTime(2026, 1, 1, 0, i),
            });
      }

      final store = FirebaseDictionaryCommunityStore(firestore: db);

      // 51 reports across 3 pages (25 + 25 + 1) -> oldest rep_001 reached!
      final r1 = await store.loadReportsPage(status: 'open');
      final r2 = await store.loadReportsPage(status: 'open', cursor: r1.nextCursor);
      final r3 = await store.loadReportsPage(status: 'open', cursor: r2.nextCursor);
      expect(r1.items.length, 25);
      expect(r2.items.length, 25);
      expect(r3.items.map((r) => r.reportId), ['rep_001']);
      expect(r3.hasMore, isFalse);

      // 55 replies across 3 pages (25 + 25 + 5) -> cr_055 reached!
      final rep1 = await store.loadRepliesPage('cp_1');
      final rep2 = await store.loadRepliesPage('cp_1', cursor: rep1.nextCursor);
      final rep3 = await store.loadRepliesPage('cp_1', cursor: rep2.nextCursor);
      expect(rep1.items.length, 25);
      expect(rep2.items.length, 25);
      expect(rep3.items.last.replyId, 'cr_055');
      expect(rep3.hasMore, isFalse);

      // Targeted key lookup reaches #001 even behind 104 newer records; paging reaches all 105!
      final targeted = await store.loadMyActivityByKeys('uid-1', [
        'vote_post_cp_001',
        'vote_post_cp_105',
      ]);
      expect(targeted.keys, containsAll(['vote_post_cp_001', 'vote_post_cp_105']));

      var totalActivity = 0;
      Object? cursor;
      var hasMore = true;
      while (hasMore) {
        final page = await store.loadMyActivityPage('uid-1', cursor: cursor);
        totalActivity += page.items.length;
        hasMore = page.hasMore;
        cursor = page.nextCursor;
      }
      expect(totalActivity, 105);
    },
  );

  test(
    'C2: watchPrimaryForMeaning rejects SharedPreferences v1 winner after hearing config v2',
    () async {
      final db = FakeFirebaseFirestore();
      await db.collection('DictionaryConfig').doc('community').set({
        'enabled': true,
        'minPrimaryVotes': 7,
        'rankingConfigVersion': 2,
      });

      const oldSummary = DictionaryCommunitySummary(
        meaningId: 'half-halt',
        summaryRevision: 1,
        activePrimaryPostId: 'cp_old',
        activePrimaryPostRevision: 1,
        activePrimaryHelpfulCount: 5,
      );
      const oldPost = DictionaryCommunityPost(
        postId: 'cp_old',
        targetScope: 'meaning',
        meaningId: 'half-halt',
        conversationKey: 'meaning:half-halt',
        kind: 'definition',
        definition: 'Old v1 winner with 5 votes.',
        authorDisplayName: 'Alex Rider',
        helpfulCount: 5,
        contentLocked: true,
        createdAtMs: 1000,
      );

      final store = FirebaseDictionaryCommunityStore(
        firestore: db,
        projectIdOverride: 'demo-c2',
        useEmulatorOverride: true,
      );
      await DictionaryCommunityOfflineCache.savePrimary(
        cacheScope: store.cacheScope,
        meaningId: 'half-halt',
        summary: oldSummary,
        post: oldPost,
      );

      final emissions = <ResolvedPrimaryDefinition>[];
      final sub = store.watchPrimaryForMeaning('half-halt').listen(emissions.add);
      addTearDown(sub.cancel);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(emissions, isNotEmpty);
      expect(emissions.last.source, PrimaryDefinitionSource.baseline);
      expect(emissions.last.post, isNull);
    },
  );

  test(
    'Part 2 App Check: non-Web first-ever community action activates without siteKey and retries token acquisition after transient failure',
    () async {
      FirebaseDictionaryStore.resetAppCheckForTesting();
      addTearDown(FirebaseDictionaryStore.resetAppCheckForTesting);
      final db = FakeFirebaseFirestore();
      var activateCalls = 0;
      var tokenCalls = 0;
      String? sentAppCheckHeader;
      final client = MockClient((request) async {
        sentAppCheckHeader = request.headers['X-Firebase-AppCheck'];
        return http.Response(
          jsonEncode({
            'result': {'helpfulCount': 1, 'contentLocked': true},
          }),
          200,
        );
      });

      final store = FirebaseDictionaryCommunityStore(
        firestore: db,
        httpClient: client,
        isWebOverride: false,
        useEmulatorOverride: false,
        projectIdOverride: 'prod-horse-app',
        recaptchaSiteKeyOverride: '',
        idTokenProvider: () async => 'id-token-1',
        activateAppCheck: (siteKey) async {
          activateCalls += 1;
          expect(siteKey, isEmpty);
        },
        getAppCheckToken: () async {
          tokenCalls += 1;
          if (tokenCalls == 1) {
            throw StateError('Transient Play Integrity warmup error');
          }
          return 'android-app-check-token-1';
        },
      );

      // First call throws during App Check token fetch; second succeeds without duplicating activation.
      await expectLater(
        () => store.setHelpful(
          postId: 'cp_1',
          helpful: true,
          expectedContentRevision: 1,
        ),
        throwsStateError,
      );
      final voted = await store.setHelpful(
        postId: 'cp_1',
        helpful: true,
        expectedContentRevision: 1,
      );
      expect(voted.helpfulCount, 1);
      expect(voted.contentLocked, isTrue);
      expect(activateCalls, 1);
      expect(tokenCalls, 2);
      expect(sentAppCheckHeader, 'android-app-check-token-1');
    },
  );
}
