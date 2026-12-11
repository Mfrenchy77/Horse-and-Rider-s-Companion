import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:database_repository/database_repository.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:horseandriderscompanion/Initialization/firebase_emulators.dart';
import 'package:http/http.dart' as http;

abstract interface class ArticleStore {
  String newId();
  Future<ResourceDraft?> get(String id);
  Stream<List<ResourceDraft>> watchMine(String uid);
  Future<Resource?> getPublished(String id);
  Future<void> deleteDraft(String id);
  Future<void> save(ResourceDraft draft, {required int expectedRevision});
  Future<String> publish(
    String draftId,
    int revision,
    String operationId, {
    int expectedArticleRevision = 0,
  });
}

class FirebaseArticleStore implements ArticleStore {
  FirebaseArticleStore({ResourceDraftsRepository? drafts})
    : _drafts = drafts ?? ResourceDraftsRepository();
  final ResourceDraftsRepository _drafts;
  @override
  String newId() => _drafts.newId();
  @override
  Future<ResourceDraft?> get(String id) => _drafts.get(id);
  @override
  Stream<List<ResourceDraft>> watchMine(String uid) => _drafts.watchMine(uid);
  @override
  Future<void> save(ResourceDraft draft, {required int expectedRevision}) {
    if (FirebaseAuth.instance.currentUser?.uid != draft.draftOwnerUid) {
      throw StateError('The signed-in account changed. Reopen your drafts.');
    }
    return _drafts.save(draft, expectedRevision: expectedRevision);
  }

  @override
  Future<Resource?> getPublished(String id) async {
    final snap = await FirebaseFirestore.instance
        .collection('Resources')
        .doc(id)
        .get(const GetOptions(source: Source.server));
    return snap.exists
        ? ResourceFirestoreMapper.fromMap(snap.data()!, idFromDoc: id)
        : null;
  }

  @override
  Future<void> deleteDraft(String id) => _drafts.delete(id);
  @override
  Future<String> publish(
    String draftId,
    int revision,
    String operationId, {
    int expectedArticleRevision = 0,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || !user.emailVerified) {
      throw StateError('Sign in and verify your email to publish.');
    }
    final token = await user.getIdToken();
    if (FirebaseAuth.instance.currentUser?.uid != user.uid) {
      throw StateError('The signed-in account changed. Reopen your drafts.');
    }
    final project = FirebaseAuth.instance.app.options.projectId;
    final endpoint = FirebaseEmulators.enabled
        ? Uri.http(
            '127.0.0.1:5001',
            '/${FirebaseEmulators.projectId}/us-central1/publishResourceArticle',
          )
        : Uri.https(
            'us-central1-$project.cloudfunctions.net',
            '/publishResourceArticle',
          );
    final response = await http
        .post(
          endpoint,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'data': {
              'draftId': draftId,
              'expectedDraftRevision': revision,
              'expectedArticleRevision': expectedArticleRevision,
              'operationId': operationId,
            },
          }),
        )
        .timeout(const Duration(seconds: 120));
    Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      decoded = null;
    }
    if (response.statusCode >= 200 &&
        response.statusCode < 300 &&
        decoded is Map &&
        decoded['result'] is Map &&
        (decoded['result'] as Map)['resourceId'] is String) {
      return (decoded['result'] as Map)['resourceId'] as String;
    }
    throw StateError(
      decoded is Map && decoded['error'] is Map
          ? (decoded['error'] as Map)['message'] as String? ??
                'Could not publish.'
          : 'Could not publish. Try again.',
    );
  }
}

/// Creates a private snapshot; rules and the publisher enforce authority.
Future<ResourceDraft> createArticleEditDraft(
  ArticleStore store,
  String resourceId,
  String uid, {
  String? draftId,
}) async {
  final resource = await store.getPublished(resourceId);
  if (resource == null) throw StateError('target_deleted');
  if (resource.type != ResourceType.article ||
      resource.status != ResourceStatus.published ||
      (resource.articleRevision ?? 0) < 1) {
    throw StateError('This article cannot be edited.');
  }
  final draft = ResourceDraft(
    draftId: draftId ?? store.newId(),
    draftOwnerUid: uid,
    linkedResourceId: resourceId,
    baseArticleRevision: resource.articleRevision!,
    baseSkillTreeIds: List.of(resource.skillTreeIds),
    skillTreeIds: List.of(resource.skillTreeIds),
    coverImage: resource.coverImage,
    articleImages: resource.articleImages,
    videoId: resource.videoId,
    videoStartSeconds: resource.videoStartSeconds,
    title: resource.name ?? '',
    summary: resource.description ?? '',
    content: resource.content ?? '',
  );
  await store.save(draft, expectedRevision: 0);
  return draft;
}
