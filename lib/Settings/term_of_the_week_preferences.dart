import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:database_repository/database_repository.dart';
import 'package:flutter/foundation.dart';

/// Per-channel consent state stored inside
/// `NotificationPreferences/{uid}/categories/termOfTheWeek`.
@immutable
class TermOfTheWeekChannelPreference {
  const TermOfTheWeekChannelPreference({
    this.enabled = false,
    this.enabledAt,
    this.consentVersion = 0,
  });

  factory TermOfTheWeekChannelPreference.fromMap(Object? raw) {
    if (raw is! Map) return const TermOfTheWeekChannelPreference();
    final map = Map<String, dynamic>.from(raw);
    final enabled = map['enabled'] == true;
    final rawVersion = map['consentVersion'];
    final consentVersion = rawVersion is int && rawVersion >= 0
        ? rawVersion
        : 0;
    return TermOfTheWeekChannelPreference(
      enabled: enabled,
      enabledAt: enabled ? _parseTimestampOrDate(map['enabledAt']) : null,
      consentVersion: consentVersion,
    );
  }

  final bool enabled;
  final DateTime? enabledAt;
  final int consentVersion;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TermOfTheWeekChannelPreference &&
        enabled == other.enabled &&
        enabledAt == other.enabledAt &&
        consentVersion == other.consentVersion;
  }

  @override
  int get hashCode => Object.hash(enabled, enabledAt, consentVersion);
}

/// Persisted Term of the Week preferences stored at
/// `NotificationPreferences/{uid}/categories/termOfTheWeek`.
///
/// Independent of the parent `NotificationPreferences/{uid}` document used by
/// Resource notifications. Absent document means both channels are Off.
@immutable
class TermOfTheWeekPreferences {
  const TermOfTheWeekPreferences({
    this.email = const TermOfTheWeekChannelPreference(),
    this.push = const TermOfTheWeekChannelPreference(),
    this.updatedAt,
  });

  factory TermOfTheWeekPreferences.fromFirestoreMap(
    Map<String, dynamic>? data,
  ) {
    if (data == null || data.isEmpty) {
      return const TermOfTheWeekPreferences();
    }
    final rawChannels = data['channels'];
    final channels = rawChannels is Map
        ? Map<String, dynamic>.from(rawChannels)
        : const <String, dynamic>{};
    return TermOfTheWeekPreferences(
      email: TermOfTheWeekChannelPreference.fromMap(channels['email']),
      push: TermOfTheWeekChannelPreference.fromMap(channels['push']),
      updatedAt: _parseTimestampOrDate(data['updatedAt']),
    );
  }

  static const String categoryId = 'termOfTheWeek';

  final TermOfTheWeekChannelPreference email;
  final TermOfTheWeekChannelPreference push;
  final DateTime? updatedAt;

  /// Derived master state: On only when at least one channel is explicitly on.
  bool get isEnabled => email.enabled || push.enabled;

  bool get emailEnabled => email.enabled;
  bool get pushEnabled => push.enabled;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TermOfTheWeekPreferences &&
        email == other.email &&
        push == other.push &&
        updatedAt == other.updatedAt;
  }

  @override
  int get hashCode => Object.hash(email, push, updatedAt);
}

DateTime? _parseTimestampOrDate(Object? raw) {
  if (raw == null) return null;
  if (raw is Timestamp) return raw.toDate();
  return parseFlexibleDateTime(raw);
}

/// Backend-neutral transactional store for [TermOfTheWeekPreferences].
abstract interface class TermOfTheWeekPreferencesStore {
  Stream<TermOfTheWeekPreferences> watch(String uid);

  Future<TermOfTheWeekPreferences> fetch(String uid);

  /// Updates only the `email` channel via field-path transaction so concurrent
  /// `push` changes are preserved.
  Future<void> setEmailEnabled({required String uid, required bool enabled});

  /// Updates only the `push` channel via field-path transaction so concurrent
  /// `email` changes are preserved.
  Future<void> setPushEnabled({required String uid, required bool enabled});

  /// Disables any currently enabled Term of the Week channels transactionally.
  Future<void> disableAll({required String uid});
}

/// Cloud Firestore store at
/// `NotificationPreferences/{uid}/categories/termOfTheWeek`.
///
/// Uses Firestore transactions and nested field-path updates so concurrent
/// email and push edits never overwrite each other, and never requires or
/// touches the parent `NotificationPreferences/{uid}` document.
class FirestoreTermOfTheWeekPreferencesStore
    implements TermOfTheWeekPreferencesStore {
  FirestoreTermOfTheWeekPreferencesStore({FirebaseFirestore? firestore})
    : _customFirestore = firestore;

  final FirebaseFirestore? _customFirestore;

  FirebaseFirestore get _db => _customFirestore ?? FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> _docRef(String uid) => _db
      .collection('NotificationPreferences')
      .doc(uid)
      .collection('categories')
      .doc(TermOfTheWeekPreferences.categoryId);

  @override
  Stream<TermOfTheWeekPreferences> watch(String uid) {
    final trimmed = uid.trim();
    if (trimmed.isEmpty) {
      return Stream.value(const TermOfTheWeekPreferences());
    }
    return _docRef(trimmed).snapshots().map(
      (snap) => TermOfTheWeekPreferences.fromFirestoreMap(
        snap.exists ? snap.data() : null,
      ),
    );
  }

  @override
  Future<TermOfTheWeekPreferences> fetch(String uid) async {
    final trimmed = uid.trim();
    if (trimmed.isEmpty) {
      return const TermOfTheWeekPreferences();
    }
    final snap = await _docRef(trimmed).get();
    return TermOfTheWeekPreferences.fromFirestoreMap(
      snap.exists ? snap.data() : null,
    );
  }

  @override
  Future<void> setEmailEnabled({required String uid, required bool enabled}) =>
      _setChannel(uid: uid, channel: 'email', enabled: enabled);

  @override
  Future<void> setPushEnabled({required String uid, required bool enabled}) =>
      _setChannel(uid: uid, channel: 'push', enabled: enabled);

  Future<void> _setChannel({
    required String uid,
    required String channel,
    required bool enabled,
  }) async {
    final trimmedUid = uid.trim();
    if (trimmedUid.isEmpty) {
      throw ArgumentError('uid must not be empty');
    }
    final ref = _docRef(trimmedUid);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) {
        if (!enabled) return;
        final otherChannel = channel == 'email' ? 'push' : 'email';
        tx.set(ref, {
          'schemaVersion': 1,
          'ownerUid': trimmedUid,
          'category': TermOfTheWeekPreferences.categoryId,
          'channels': {
            channel: {
              'enabled': true,
              'enabledAt': FieldValue.serverTimestamp(),
              'consentVersion': 1,
            },
            otherChannel: {
              'enabled': false,
              'enabledAt': null,
              'consentVersion': 0,
            },
          },
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return;
      }

      final current = TermOfTheWeekPreferences.fromFirestoreMap(snap.data());
      final currentChannel = channel == 'email' ? current.email : current.push;
      if (currentChannel.enabled == enabled) return;

      tx.update(ref, {
        'channels.$channel.enabled': enabled,
        'channels.$channel.enabledAt': enabled
            ? FieldValue.serverTimestamp()
            : null,
        'channels.$channel.consentVersion': currentChannel.consentVersion + 1,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  @override
  Future<void> disableAll({required String uid}) async {
    final trimmedUid = uid.trim();
    if (trimmedUid.isEmpty) {
      throw ArgumentError('uid must not be empty');
    }
    final ref = _docRef(trimmedUid);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) return;
      final current = TermOfTheWeekPreferences.fromFirestoreMap(snap.data());
      if (!current.isEnabled) return;

      final patch = <String, Object?>{
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (current.email.enabled) {
        patch['channels.email.enabled'] = false;
        patch['channels.email.enabledAt'] = null;
        patch['channels.email.consentVersion'] =
            current.email.consentVersion + 1;
      }
      if (current.push.enabled) {
        patch['channels.push.enabled'] = false;
        patch['channels.push.enabledAt'] = null;
        patch['channels.push.consentVersion'] = current.push.consentVersion + 1;
      }
      tx.update(ref, patch);
    });
  }
}

/// Deterministic in-memory store for widget and unit tests.
class InMemoryTermOfTheWeekPreferencesStore
    implements TermOfTheWeekPreferencesStore {
  InMemoryTermOfTheWeekPreferencesStore({
    Map<String, TermOfTheWeekPreferences>? initialByUid,
    DateTime Function()? nowFn,
  }) : _byUid = {if (initialByUid != null) ...initialByUid},
       _nowFn = nowFn ?? DateTime.now;

  final Map<String, TermOfTheWeekPreferences> _byUid;
  final DateTime Function() _nowFn;
  final Map<String, StreamController<TermOfTheWeekPreferences>> _controllers =
      {};
  final List<TermOfTheWeekPreferences> savedHistory = [];

  @override
  Stream<TermOfTheWeekPreferences> watch(String uid) {
    final controller = _controllers.putIfAbsent(
      uid,
      StreamController<TermOfTheWeekPreferences>.broadcast,
    );
    Future.microtask(() {
      if (!controller.isClosed) {
        controller.add(_byUid[uid] ?? const TermOfTheWeekPreferences());
      }
    });
    return controller.stream;
  }

  @override
  Future<TermOfTheWeekPreferences> fetch(String uid) async =>
      _byUid[uid] ?? const TermOfTheWeekPreferences();

  @override
  Future<void> setEmailEnabled({
    required String uid,
    required bool enabled,
  }) async {
    final current = _byUid[uid] ?? const TermOfTheWeekPreferences();
    if (current.email.enabled == enabled) return;
    final now = _nowFn();
    final next = TermOfTheWeekPreferences(
      email: TermOfTheWeekChannelPreference(
        enabled: enabled,
        enabledAt: enabled ? now : null,
        consentVersion: current.email.consentVersion + 1,
      ),
      push: current.push,
      updatedAt: now,
    );
    _commit(uid, next);
  }

  @override
  Future<void> setPushEnabled({
    required String uid,
    required bool enabled,
  }) async {
    final current = _byUid[uid] ?? const TermOfTheWeekPreferences();
    if (current.push.enabled == enabled) return;
    final now = _nowFn();
    final next = TermOfTheWeekPreferences(
      email: current.email,
      push: TermOfTheWeekChannelPreference(
        enabled: enabled,
        enabledAt: enabled ? now : null,
        consentVersion: current.push.consentVersion + 1,
      ),
      updatedAt: now,
    );
    _commit(uid, next);
  }

  @override
  Future<void> disableAll({required String uid}) async {
    final current = _byUid[uid] ?? const TermOfTheWeekPreferences();
    if (!current.isEnabled) return;
    final now = _nowFn();
    final next = TermOfTheWeekPreferences(
      email: current.email.enabled
          ? TermOfTheWeekChannelPreference(
              consentVersion: current.email.consentVersion + 1,
            )
          : current.email,
      push: current.push.enabled
          ? TermOfTheWeekChannelPreference(
              consentVersion: current.push.consentVersion + 1,
            )
          : current.push,
      updatedAt: now,
    );
    _commit(uid, next);
  }

  void _commit(String uid, TermOfTheWeekPreferences next) {
    _byUid[uid] = next;
    savedHistory.add(next);
    final controller = _controllers[uid];
    if (controller != null && !controller.isClosed) {
      controller.add(next);
    }
  }

  Future<void> close() => Future.wait<void>([
    for (final controller in _controllers.values) controller.close(),
  ]);
}
