// lib/database_repository/src/resources_repository.dart
// ignore_for_file: constant_identifier_names, public_member_api_docs

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:database_repository/database_repository.dart'; // exports Resource, BaseListItem

/// CRUD interface for Firebase Resources.
/// - Collection: "Resources"
/// - Uses Firestore's withConverter to (de)serialize the refined Resource model
/// - Keeps repository slim: Cubits/UseCases build the Resource instance.
class ResourcesRepository implements ResourcesStore {
  ResourcesRepository({FirebaseFirestore? firestore})
    : _ref = (firestore ?? FirebaseFirestore.instance)
          .collection(RESOURCES)
          .withConverter<Resource>(
            fromFirestore: ResourceFirestoreMapper.fromFirestore,
            toFirestore: ResourceFirestoreMapper.toFirestore,
          ),
      _raw = (firestore ?? FirebaseFirestore.instance).collection(RESOURCES);

  static const String RESOURCES = 'Resources';

  final CollectionReference<Resource> _ref;
  final CollectionReference<Map<String, dynamic>> _raw;

  /// Mint a new random document id (avoids key hotspotting).
  @override
  String newId() => _raw.doc().id;

  // ---------------------------------------------------------------------------
  // Core CRUD (type-agnostic)
  // ---------------------------------------------------------------------------

  DocumentReference<Map<String, dynamic>> _existingResource(Resource resource) {
    final id = resource.id;
    if (id == null || id.trim().isEmpty || id.contains('/')) {
      throw ArgumentError('A valid resource ID is required.');
    }
    return _raw.doc(id);
  }

  /// A late edit, comment or rating must never recreate a deleted resource.
  @override
  Future<void> updateResource({required Resource resource}) async {
    final doc = _existingResource(resource);
    final data = ResourceFirestoreMapper.toFirestore(resource);
    if (resource.type == ResourceType.article) {
      // Only the publishing callable may change article content.
      const social = {'comments', 'rating', 'numberOfRates', 'usersWhoRated'};
      data.removeWhere((key, _) => !social.contains(key));
      if (data.isEmpty) {
        throw UnsupportedError('Use server publication for article content.');
      }
    }
    await guardFirebase(() => doc.update(data));
  }

  /// Applies only the chosen link changes to the latest resource document.
  @override
  Future<void> updateSkillLinks({
    required String id,
    required Set<String> added,
    required Set<String> removed,
  }) async {
    if (added.isEmpty && removed.isEmpty) return;
    final doc = _raw.doc(id);
    await _raw.firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(doc);
      final data = snapshot.data();
      if (data == null) throw StateError('This resource no longer exists.');
      final current = (data['skillTreeIds'] as List? ?? []).whereType<String>();
      final links = {...current}
        ..removeAll(removed)
        ..addAll(added);
      transaction.update(doc, {'skillTreeIds': links.toList()});
    });
  }

  /// Create a resource and set server timestamps.
  /// - Sets `createdAt` if missing, always bumps `updatedAt`.
  @override
  Future<void> createResourceWithServerTimestamps({
    required Resource resource,
  }) async {
    if (resource.id == null) {
      throw ArgumentError('Resource.id must not be null');
    }
    if (resource.type == ResourceType.article) {
      throw UnsupportedError(
        'Use publishResourceArticle with a private draft.',
      );
    }
    final data = ResourceFirestoreMapper.toFirestore(resource);
    await guardFirebase(
      () => _raw.doc(resource.id).set({
        ...data,
        if (!data.containsKey('createdAt'))
          'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)),
    );
  }

  /// Retired: articles are promoted from private drafts by the callable.
  @override
  Future<void> createArticle({required Resource resource}) async {
    throw UnsupportedError('Use publishResourceArticle with a private draft.');
  }

  /// Stream all resources mapped to domain models.
  @override
  Stream<List<Resource>> getResources() {
    return _ref.snapshots().map(
      (snap) => snap.docs.map((d) => d.data()).toList(),
    );
  }

  /// Listen only to resources linked to a particular skill.
  @override
  Stream<List<Resource>> getResourcesForSkill({required String skillId}) {
    return _ref
        .where('skillTreeIds', arrayContains: skillId)
        .snapshots()
        .map((snap) => snap.docs.map((doc) => doc.data()).toList());
  }

  /// Optionally, a convenience stream ordered by `updatedAt` desc (if present).
  @override
  Stream<List<Resource>> getResourcesOrderedByUpdatedAt() {
    return _ref
        .orderBy('updatedAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map((d) => d.data()).toList());
  }

  /// Fetch a single resource by id (returns null if not found).
  @override
  Future<Resource?> getResourceById(String id) async {
    final snap = await _ref.doc(id).get();
    return snap.data();
  }

  /// Deletion needs a server acknowledgement. A transaction fails offline
  /// rather than queuing a destructive write for a later connection.
  @override
  Future<void> deleteResource({required Resource resource}) async {
    final doc = _existingResource(resource);
    await guardFirebase(
      () => _raw.firestore.runTransaction<void>((transaction) async {
        final snapshot = await transaction.get(doc);
        if (snapshot.exists) transaction.delete(doc);
      }),
    );
  }

  /// Keep offline submissions retryable and write only the latest thread.
  @override
  Future<Resource> saveComment({
    required Comment comment,
    required bool isEdit,
  }) async {
    final id = comment.resourceId;
    if (id == null ||
        id.trim().isEmpty ||
        id.contains('/') ||
        (comment.id?.trim().isEmpty ?? true)) {
      throw ArgumentError('A resource ID and comment ID are required.');
    }
    final ref = _raw.doc(id);
    // Keep missing-target results in Dart. Exceptions thrown inside the web
    // transaction callback can lose their type crossing the JS boundary.
    final (saved, failure) = await guardFirebase(
      () => _raw.firestore.runTransaction<(Resource?, RepositoryException?)>((
        tx,
      ) async {
        final data = (await tx.get(ref)).data();
        if (data == null) {
          return (
            null,
            const RepositoryException(
              kind: RepositoryFailureKind.notFound,
              message: 'This resource was deleted.',
            ),
          );
        }
        final comments = List<Map<String, dynamic>>.from(
          (data['comments'] as List? ?? const []).map(
            (item) => Map<String, dynamic>.from(item as Map),
          ),
        );
        final index = comments.indexWhere((item) => item['id'] == comment.id);
        if (isEdit && index < 0 ||
            !isEdit &&
                comment.parentId != null &&
                !comments.any((item) => item['id'] == comment.parentId)) {
          return (
            null,
            const RepositoryException(
              kind: RepositoryFailureKind.notFound,
              code: 'comment-not-found',
              message: 'This comment was deleted.',
            ),
          );
        }
        if (isEdit) {
          // Keep current votes, attribution, dates and unknown fields.
          comments[index].addAll({
            'comment': comment.comment,
            'editedDate': comment.editedDate,
          });
        } else if (index < 0) {
          comments.add(CommentFirestoreMapper.toJson(comment));
        } else {
          // A retry after an uncertain acknowledgement must not post twice.
          final saved = comments[index];
          if (saved['comment'] != comment.comment ||
              saved['parentId'] != comment.parentId ||
              (saved['user'] as Map?)?['id'] != comment.user?.id) {
            throw StateError('Comment ID already in use.');
          }
          return (ResourceFirestoreMapper.fromMap(data, idFromDoc: id), null);
        }
        tx.update(ref, {'comments': comments});
        return (
          ResourceFirestoreMapper.fromMap({
            ...data,
            'comments': comments,
          }, idFromDoc: id),
          null,
        );
      }),
    );
    if (failure != null) throw failure;
    return saved!;
  }

  // ---------------------------------------------------------------------------
  // Ratings (kept for backward compatibility with your existing schema)
  // Stores per-user rating items in a subcollection: usersWhoRated/{userId}
  // ---------------------------------------------------------------------------

  /// Toggle a comment vote against the latest saved comment, atomically.
  /// Only comments are written, preserving newer resource edits.
  @override
  Future<Comment> rateComment({
    required String resourceId,
    required String commentId,
    required String userEmail,
    required int vote,
  }) async {
    if (resourceId.trim().isEmpty ||
        commentId.trim().isEmpty ||
        userEmail.trim().isEmpty ||
        (vote != 1 && vote != -1)) {
      throw ArgumentError(
        'A resource, comment, user and +1/-1 vote are required',
      );
    }
    final ref = _raw.doc(resourceId);
    return _raw.firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      final data = snapshot.data();
      if (data == null) throw StateError('Resource no longer exists');
      final comments = List<Map<String, dynamic>>.from(
        (data['comments'] as List? ?? const []).map(
          (item) => Map<String, dynamic>.from(item as Map),
        ),
      );
      final index = comments.indexWhere((item) => item['id'] == commentId);
      if (index < 0) throw StateError('Comment no longer exists');
      final current = comments[index];
      final ratings = List<Map<String, dynamic>>.from(
        (current['usersWhoRated'] as List? ?? const []).map(
          (item) => Map<String, dynamic>.from(item as Map),
        ),
      );
      final previous = ratings.where((item) => item['id'] == userEmail);
      final previousVote = previous.isEmpty
          ? 0
          : previous.first['isSelected'] == true
          ? 1
          : previous.first['isCollapsed'] == true
          ? -1
          : 0;
      final nextVote = previousVote == vote ? 0 : vote;
      ratings.removeWhere((item) => item['id'] == userEmail);
      if (nextVote != 0) {
        ratings.add({
          'id': userEmail,
          'isSelected': nextVote == 1,
          'isCollapsed': nextVote == -1,
        });
      }
      final updated = <String, dynamic>{
        ...current,
        'rating':
            ((current['rating'] as num?)?.toInt() ?? 0) -
            previousVote +
            nextVote,
        'usersWhoRated': ratings,
      };
      comments[index] = updated;
      transaction.update(ref, {'comments': comments});
      return CommentFirestoreMapper.fromMap(updated);
    });
  }

  @override
  Future<void> editResourceRating({
    required Resource resource,
    required BaseListItem userWhoRated,
  }) async {
    final ratingsRef = _ref
        .doc(resource.id)
        .collection('usersWhoRated')
        .withConverter<BaseListItem>(
          fromFirestore: BaseListItemFirestoreMapper.fromFirestore,
          toFirestore: BaseListItemFirestoreMapper.toFirestore,
        );

    await ratingsRef.doc(userWhoRated.id).set(userWhoRated);
  }

  // ---------------------------------------------------------------------------
  // Article-focused helpers
  // ---------------------------------------------------------------------------

  /// Stream of **published** articles, newest first.
  /// Optional tag filter via `arrayContainsAny` (up to 10 values).
  @override
  Stream<List<Resource>> getPublishedArticles({
    List<String> tagsFilter = const [],
  }) {
    var q = _ref
        .where('type', isEqualTo: 'article')
        .where('status', isEqualTo: 'published')
        .orderBy('createdAt', descending: true);

    if (tagsFilter.isNotEmpty) {
      q = q.where('tags', arrayContainsAny: tagsFilter.take(10).toList());
    }
    return q.snapshots().map((snap) => snap.docs.map((d) => d.data()).toList());
  }

  /// Fetch a single **article** by id (null if not found or not an article).
  @override
  Future<Resource?> getArticleById(String id) async {
    final r = await getResourceById(id);
    if (r == null || r.type != ResourceType.article) return null;
    return r;
  }

  /// Update mutable article fields (owner edits).
  /// Sets `updatedAt` server-side.
  @override
  Future<void> updateArticleContent({
    required String id,
    String? title,
    String? description,
    String? content,
    List<String>? tags,
    String? coverImageUrl,
  }) async {
    throw UnsupportedError('Use a private article edit draft.');
  }

  /// Retired for all client roles: status is server-managed.
  @override
  Future<void> setArticleStatus({
    required String id,
    required ResourceStatus status,
  }) async {
    throw UnsupportedError('Use a private article edit draft.');
  }

  // ---------------------------------------------------------------------------
  // Pagination helpers (optional)
  // ---------------------------------------------------------------------------

  Future<({List<Resource> items, DocumentSnapshot<Resource>? lastDoc})>
  fetchPublishedArticlesPage({
    int limit = 20,
    DocumentSnapshot<Resource>? startAfter,
    List<String> tagsFilter = const [],
  }) async {
    var q = _ref
        .where('type', isEqualTo: 'article')
        .where('status', isEqualTo: 'published')
        .orderBy('createdAt', descending: true);

    if (tagsFilter.isNotEmpty) {
      q = q.where('tags', arrayContainsAny: tagsFilter.take(10).toList());
    }
    if (startAfter != null) q = q.startAfterDocument(startAfter);

    final snap = await q.limit(limit).get();
    return (
      items: snap.docs.map((d) => d.data()).toList(),
      lastDoc: snap.docs.isEmpty ? null : snap.docs.last,
    );
  }
}
