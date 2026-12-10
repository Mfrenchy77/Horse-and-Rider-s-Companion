import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:database_repository/database_repository.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Public projection of an active Term of the Week edition stored in
/// `TermOfTheWeekPublic/{editionId}` (guest-readable whitelist).
@immutable
class TermOfTheWeekEdition {
  const TermOfTheWeekEdition({
    required this.editionId,
    required this.slug,
    required this.term,
    required this.definition,
    required this.noticeThis,
    required this.canonicalPath,
    required this.shareCaption,
    required this.altText,
    this.alsoKnownAs,
    this.copyRevision = 1,
    this.publishedAt,
    this.expiresAt,
  });

  factory TermOfTheWeekEdition.fromFirestoreMap(
    Map<String, dynamic> data, {
    String? fallbackEditionId,
  }) {
    final dictRaw = data['dictionary'];
    final dict = dictRaw is Map
        ? Map<String, dynamic>.from(dictRaw)
        : const <String, dynamic>{};
    final slug = (dict['slug'] ?? dict['id'] ?? '').toString().trim();
    final editionId = (data['editionId'] ?? fallbackEditionId ?? '')
        .toString()
        .trim();
    final term = (data['term'] ?? '').toString().trim();
    final definition = (data['definition'] ?? '').toString().trim();
    final noticeThis = (data['noticeThis'] ?? '').toString().trim();
    final rawPath = (data['canonicalPath'] ?? '').toString().trim();
    final canonicalPath = rawPath.startsWith('/')
        ? rawPath
        : '/Dictionary/${Uri.encodeComponent(slug)}';
    final rawAka = data['alsoKnownAs']?.toString().trim();
    final rawCaption = (data['shareCaption'] ?? '').toString().trim();
    final rawAlt = (data['altText'] ?? '').toString().trim();
    final rawCopyRev = data['copyRevision'];

    return TermOfTheWeekEdition(
      editionId: editionId,
      slug: slug,
      term: term,
      definition: definition,
      noticeThis: noticeThis,
      canonicalPath: canonicalPath,
      shareCaption: rawCaption.isNotEmpty
          ? rawCaption
          : '$term — $definition\n$noticeThis',
      altText: rawAlt.isNotEmpty
          ? rawAlt
          : 'Term of the Week: $term. $definition Observation question: '
                '$noticeThis',
      alsoKnownAs: (rawAka != null && rawAka.isNotEmpty) ? rawAka : null,
      copyRevision: rawCopyRev is int && rawCopyRev > 0 ? rawCopyRev : 1,
      publishedAt: _parseTimestamp(data['publishedAt']),
      expiresAt: _parseTimestamp(data['expiresAt']),
    );
  }

  final String editionId;
  final String slug;
  final String term;
  final String definition;
  final String? alsoKnownAs;
  final String noticeThis;
  final String canonicalPath;
  final String shareCaption;
  final String altText;
  final int copyRevision;
  final DateTime? publishedAt;
  final DateTime? expiresAt;

  bool get isValid =>
      editionId.isNotEmpty &&
      slug.isNotEmpty &&
      term.isNotEmpty &&
      definition.isNotEmpty &&
      noticeThis.isNotEmpty;

  bool isExpiredAt(DateTime now) =>
      expiresAt != null && !now.isBefore(expiresAt!);
}

DateTime? _parseTimestamp(Object? raw) {
  if (raw == null) return null;
  if (raw is Timestamp) return raw.toDate();
  return parseFlexibleDateTime(raw);
}

/// Guest-readable loader for the active Term of the Week card from
/// `TermOfTheWeekPublic/current` → `TermOfTheWeekPublic/{editionId}`.
class TermOfTheWeekRepository {
  const TermOfTheWeekRepository({this.firestore, this.loader, this.nowFn});

  final FirebaseFirestore? firestore;
  final Future<TermOfTheWeekEdition?> Function()? loader;
  final DateTime Function()? nowFn;

  static const String publicCollection = 'TermOfTheWeekPublic';

  Future<TermOfTheWeekEdition?> fetchCurrent() async {
    if (loader != null) {
      return loader!();
    }
    if (firestore == null && Firebase.apps.isEmpty) {
      return null;
    }
    try {
      final db = firestore ?? FirebaseFirestore.instance;
      final currentSnap = await db
          .collection(publicCollection)
          .doc('current')
          .get();
      if (!currentSnap.exists) return null;
      final editionId = (currentSnap.data()?['editionId'] ?? '')
          .toString()
          .trim();
      if (editionId.isEmpty) return null;

      final editionSnap = await db
          .collection(publicCollection)
          .doc(editionId)
          .get();
      if (!editionSnap.exists) return null;
      final data = editionSnap.data();
      if (data == null) return null;
      final edition = TermOfTheWeekEdition.fromFirestoreMap(
        data,
        fallbackEditionId: editionId,
      );
      if (!edition.isValid) return null;
      final now = (nowFn ?? DateTime.now)();
      if (edition.isExpiredAt(now)) return null;
      return edition;
    } catch (_) {
      return null;
    }
  }
}
