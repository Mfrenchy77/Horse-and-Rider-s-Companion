// ignore_for_file: lines_longer_than_80_chars

import 'dart:async';

import 'package:database_repository/database_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_delta.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_recovery.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Article/article_service.dart';

/// Single writer per open editor. A new edit never gets marked clean by an
/// older
/// in-flight save. Local persistence completes before cloud work is attempted.
class ArticleDraftSession extends ChangeNotifier {
  ArticleDraftSession({
    required ResourceDraft draft,
    required this.store,
    required this.recovery,
    required this.revision,
    this.debounce = const Duration(seconds: 2),
  }) : current = draft {
    ArticleDraftAccounts._sessions.add(this);
  }
  final ArticleStore store;
  final ArticleRecoveryStore recovery;
  final Duration debounce;
  ResourceDraft current;
  int revision;
  bool active = true;
  bool dirty = false;
  bool saving = false;
  bool localSaved = false;
  String? error;
  int _sequence = 0;
  Timer? _timer;
  Future<bool>? _flight;
  Future<void> _local = Future.value();
  ResourceDraft? _uncertain;
  int? _uncertainRevision;
  String get status => !dirty
      ? revision > 0
            ? 'Private draft · Saved to cloud'
            : 'Private draft · Not saved'
      : saving
      ? 'Private draft · Saving…'
      : localSaved
      ? 'Saved on this device only'
      : 'Private draft · Unsaved changes';
  void edit(ResourceDraft draft) {
    if (!active) return;
    if (draft.draftOwnerUid != current.draftOwnerUid ||
        draft.draftId != current.draftId) {
      throw StateError('Wrong draft account.');
    }
    if (_same(current, draft) && revision > 0) return;
    current = draft;
    dirty = true;
    localSaved = false;
    error = null;
    final sequence = ++_sequence;
    _local = _local.catchError((Object _) {}).then((_) async {
      if (!active) return;
      await recovery.write(
        ArticleRecoveryRecord(draft: draft, baseDraftRevision: revision),
      );
      if (active && sequence == _sequence) {
        localSaved = true;
        notifyListeners();
      }
    });
    // Observe persistence failure immediately, without an unhandled Future.
    unawaited(
      _local.catchError((Object _) {
        if (active) {
          localSaved = false;
          error = 'Could not save on this device. Keep this page open.';
          notifyListeners();
        }
      }),
    );
    _timer?.cancel();
    _timer = Timer(debounce, () => unawaited(flush()));
    notifyListeners();
  }

  Future<bool> flush() {
    _timer?.cancel();
    if (!active) return Future.value(false);
    return _flight ??= _run().whenComplete(() => _flight = null);
  }

  bool _same(ResourceDraft a, ResourceDraft b) =>
      a.coverImage?.toMap().toString() == b.coverImage?.toMap().toString() &&
      a.articleImages.map((i) => i.toMap()).toString() ==
          b.articleImages.map((i) => i.toMap()).toString() &&
      a.videoId == b.videoId &&
      a.videoStartSeconds == b.videoStartSeconds &&
      a.title == b.title &&
      a.summary == b.summary &&
      a.content == b.content &&
      listEquals(a.skillTreeIds, b.skillTreeIds) &&
      a.linkedResourceId == b.linkedResourceId &&
      a.baseArticleRevision == b.baseArticleRevision &&
      listEquals(a.baseSkillTreeIds, b.baseSkillTreeIds) &&
      a.skillTreeIdsDirty == b.skillTreeIdsDirty;
  Future<bool> _run() async {
    saving = true;
    error = null;
    notifyListeners();
    try {
      while (active && dirty) {
        await _local;
        if (!active) return false;
        // An interrupted request may have committed despite losing its reply.
        // Resolve it by revision + exact payload, never device timestamps.
        if (_uncertain != null) {
          final cloud = await store.get(current.draftId);
          if (!active) return false;
          if (cloud != null &&
              cloud.status == 'editing' &&
              cloud.draftRevision == _uncertainRevision! + 1 &&
              _same(cloud, _uncertain!)) {
            revision = cloud.draftRevision;
            if (_same(current, _uncertain!)) {
              dirty = false;
              localSaved = false;
              await recovery.remove(current.draftOwnerUid, current.draftId);
            }
          } else if ((cloud?.draftRevision ?? 0) != _uncertainRevision) {
            throw StateError('draft_changed');
          }
          _uncertain = null;
          _uncertainRevision = null;
          if (!dirty) continue;
        }
        final snapshot = current;
        ArticleDelta.parse(snapshot.content, allowEmpty: true);
        if (snapshot.title.length > 200 || snapshot.summary.length > 1000) {
          throw const FormatException('Title or summary is too long.');
        }
        final sequence = _sequence;
        _uncertain = snapshot;
        _uncertainRevision = revision;
        await store.save(snapshot, expectedRevision: revision);
        if (!active) return false;
        revision++;
        _uncertain = null;
        _uncertainRevision = null;
        if (sequence == _sequence) {
          dirty = false;
          localSaved = false;
          await recovery.remove(current.draftOwnerUid, current.draftId);
        } else {
          await recovery.write(
            ArticleRecoveryRecord(draft: current, baseDraftRevision: revision),
          );
        }
      }
      return active;
    } on Object catch (e) {
      if (active) {
        error = e is FormatException
            ? e.message
            : !localSaved
            ? 'Could not save changes on this device. Keep this page open.'
            : '$e'.contains('draft_changed') || '$e'.contains('another device')
            ? 'This draft changed on another device. Your device copy is safe; reopen to review both versions.'
            : 'Cloud save was not confirmed. Your device copy is kept. Try saving again.';
      }
      return false;
    } finally {
      if (active) {
        saving = false;
        notifyListeners();
      }
    }
  }

  Future<void> persist() async {
    try {
      await _local;
    } on Object {
      /* Caller reads localSaved. */
    }
  }

  void cancelAutosave() {
    _timer?.cancel();
  }

  void invalidate() {
    active = false;
    _timer?.cancel();
  }

  Future<void> clearForLogout() async {
    invalidate();
    await persist();
    await recovery.clearAccount(current.draftOwnerUid);
  }

  @override
  void dispose() {
    invalidate();
    ArticleDraftAccounts._sessions.remove(this);
    super.dispose();
  }
}

/// Auth changes invalidate synchronously; queued disk work is then cleared.
class ArticleDraftAccounts {
  static final _sessions = <ArticleDraftSession>{};
  static bool hasActiveDirty(String uid) =>
      _sessions.any((s) => s.current.draftOwnerUid == uid && s.dirty);
  static Future<bool> hasUnsynced(String uid) async =>
      hasActiveDirty(uid) ||
      await PreferencesArticleRecovery.shared.hasDirty(uid);
  static Future<void> clearAccount(String uid) async {
    if (uid.isEmpty) return;
    final sessions = _sessions
        .where((s) => s.current.draftOwnerUid == uid)
        .toList();
    for (final s in sessions) {
      s.invalidate();
    }
    for (final s in sessions) {
      await s.persist();
      await s.recovery.clearAccount(uid);
    }
    await PreferencesArticleRecovery.shared.clearAccount(uid);
  }
}
