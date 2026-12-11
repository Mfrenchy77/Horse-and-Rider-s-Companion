// ignore_for_file: public_member_api_docs, sort_constructors_first
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:database_repository/src/models/resource_draft.dart';

/// Owner-scoped private drafts. Rules remain authoritative for every operation.
class ResourceDraftsRepository {
  ResourceDraftsRepository({FirebaseFirestore? firestore})
    : _ref = (firestore ?? FirebaseFirestore.instance).collection(
        'ResourceDrafts',
      );
  final CollectionReference<Map<String, dynamic>> _ref;
  String newId() => _ref.doc().id;
  Stream<List<ResourceDraft>> watchMine(String uid) => _ref
      .where('draftOwnerUid', isEqualTo: uid)
      .snapshots()
      .map(
        (s) =>
            s.docs.map((d) => ResourceDraft.fromMap(d.id, d.data())).toList(),
      );
  Future<ResourceDraft?> get(String id) async {
    final snap = await _ref
        .doc(id)
        .get(const GetOptions(source: Source.server));
    return snap.exists ? ResourceDraft.fromMap(id, snap.data()!) : null;
  }

  Future<void> save(
    ResourceDraft draft, {
    required int expectedRevision,
  }) async {
    final ref = _ref.doc(draft.draftId);
    await _ref.firestore.runTransaction((tx) async {
      final before = await tx.get(ref);
      if (before.exists &&
          (before.data()!['draftRevision'] != expectedRevision ||
              before.data()!['status'] != 'editing')) {
        throw StateError(
          'This draft changed on another device. Reopen it before saving.',
        );
      }
      if (!before.exists && expectedRevision != 0) {
        throw StateError('This draft was deleted.');
      }
      tx.set(ref, {
        ...draft.toMap(),
        'draftRevision': expectedRevision + 1,
        if (!before.exists) 'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });
  }

  Future<void> delete(String id) => _ref.doc(id).delete();
}
