import 'dart:async';
import 'dart:convert';
import 'package:database_repository/database_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ArticleRecoveryRecord {
  const ArticleRecoveryRecord({
    required this.draft,
    required this.baseDraftRevision,
    this.isDirty = true,
  });
  final ResourceDraft draft;
  final int baseDraftRevision;
  final bool isDirty;
  Map<String, dynamic> toMap() => {
    'uid': draft.draftOwnerUid,
    'draftId': draft.draftId,
    'baseDraftRevision': baseDraftRevision,
    'isDirty': isDirty,
    'payload': draft.toMap(),
  };
  static ArticleRecoveryRecord? parse(String? raw, String uid, String id) {
    try {
      if (raw == null) return null;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      if (data['uid'] != uid ||
          data['draftId'] != id ||
          data['isDirty'] is! bool ||
          data['baseDraftRevision'] is! int ||
          (data['baseDraftRevision'] as int) < 0) {
        return null;
      }
      final draft = ResourceDraft.fromMap(
        id,
        Map<String, dynamic>.from(data['payload'] as Map),
      );
      if (draft.draftOwnerUid != uid || draft.status != 'editing') return null;
      return ArticleRecoveryRecord(
        draft: draft,
        baseDraftRevision: data['baseDraftRevision'] as int,
        isDirty: data['isDirty'] as bool,
      );
    } on Object {
      return null;
    }
  }
}

abstract interface class ArticleRecoveryStore {
  Future<ArticleRecoveryRecord?> read(String uid, String id);
  Future<void> write(ArticleRecoveryRecord record);
  Future<void> remove(String uid, String id);
  Future<void> clearAccount(String uid);
  Future<bool> hasDirty(String uid);
  Future<List<ArticleRecoveryRecord>> list(String uid);
}

/// Unencrypted device recovery, never a public draft URL. Explicit sign-out
/// clears this account; ordinary navigation/crash retains it for recovery.
class PreferencesArticleRecovery implements ArticleRecoveryStore {
  static final PreferencesArticleRecovery shared = PreferencesArticleRecovery();
  Future<void> _tail = Future.value();
  Zone? _tailZone;
  static String key(String uid, String id) {
    String part(String v) => Uri.encodeComponent(v).replaceAll('_', '%5F');
    return 'article_draft_backup_${part(uid)}_${part(id)}';
  }

  Future<T> _serial<T>(Future<T> Function(SharedPreferences) work) {
    final base = identical(_tailZone, Zone.current)
        ? _tail
        : Future<void>.value();
    _tailZone = Zone.current;
    final next = base.then(
      (_) async => work(await SharedPreferences.getInstance()),
    );
    _tail = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }

  @override
  Future<ArticleRecoveryRecord?> read(String uid, String id) => _serial(
    (p) async =>
        ArticleRecoveryRecord.parse(p.getString(key(uid, id)), uid, id),
  );
  @override
  Future<void> write(ArticleRecoveryRecord record) => _serial((p) async {
    if (!await p.setString(
      key(record.draft.draftOwnerUid, record.draft.draftId),
      jsonEncode(record.toMap()),
    )) {
      throw StateError('Device recovery could not be saved.');
    }
  });
  @override
  Future<void> remove(
    String uid,
    String id, {
    bool checkResult = false,
  }) => _serial((p) async {
    final removed = await p.remove(key(uid, id));
    if (checkResult && !removed) {
      // SharedPreferences drops the cached value before the device responds.
      await p.reload();
      if (p.containsKey(key(uid, id))) {
        throw StateError('Device recovery could not be cleared.');
      }
    }
  });
  @override
  Future<void> clearAccount(String uid) => _serial((p) async {
    final prefix = key(uid, '');
    for (final k in p.getKeys().where((k) => k.startsWith(prefix)).toList()) {
      if (!await p.remove(k)) {
        throw StateError('Device recovery could not be cleared.');
      }
    }
  });
  @override
  Future<List<ArticleRecoveryRecord>> list(String uid) => _serial((p) async {
    final records = <ArticleRecoveryRecord>[];
    for (final k in p.getKeys().where((k) => k.startsWith(key(uid, '')))) {
      final id = Uri.decodeComponent(k.substring(key(uid, '').length));
      final record = ArticleRecoveryRecord.parse(p.getString(k), uid, id);
      if (record != null && record.isDirty) records.add(record);
    }
    return records;
  });
  @override
  Future<bool> hasDirty(String uid) => _serial(
    (p) async => p.getKeys().where((k) => k.startsWith(key(uid, ''))).any((k) {
      try {
        return (jsonDecode(p.getString(k) ?? '{}') as Map)['isDirty'] == true;
      } on Object {
        return false;
      }
    }),
  );
}
