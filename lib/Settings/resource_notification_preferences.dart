import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:database_repository/database_repository.dart';
import 'package:flutter/foundation.dart';

/// Delivery cadence choices for "New Resources for skills I'm learning".
enum ResourceNotificationMode {
  off('off'),
  weekly('weekly'),
  instant('instant');

  const ResourceNotificationMode(this.wireValue);

  final String wireValue;

  static ResourceNotificationMode fromWire(String? raw) {
    return switch (raw?.trim().toLowerCase()) {
      'weekly' => ResourceNotificationMode.weekly,
      'instant' => ResourceNotificationMode.instant,
      _ => ResourceNotificationMode.off,
    };
  }
}

/// Persisted notification preferences stored at `NotificationPreferences/{uid}`.
@immutable
class ResourceNotificationPreferences {
  const ResourceNotificationPreferences({
    this.mode = ResourceNotificationMode.off,
    this.emailEnabled = true,
    this.pushEnabled = false,
    this.includeMyLearningSkills = true,
    this.selectedHorseIds = const <String>[],
    this.enabledAt,
    this.updatedAt,
  });

  factory ResourceNotificationPreferences.fromFirestoreMap(
    Map<String, dynamic>? data,
  ) {
    if (data == null || data.isEmpty) {
      return const ResourceNotificationPreferences();
    }
    final rawSection = data['newResources'];
    final section = rawSection is Map
        ? Map<String, dynamic>.from(rawSection)
        : const <String, dynamic>{};
    final rawChannels = section['channels'];
    final channels = rawChannels is Map
        ? Map<String, dynamic>.from(rawChannels)
        : const <String, dynamic>{};
    final rawHorses = section['selectedHorseIds'];
    final horseIds = rawHorses is List
        ? rawHorses
              .whereType<String>()
              .map((id) => id.trim())
              .where((id) => id.isNotEmpty)
              .toSet()
              .toList()
        : const <String>[];

    final mode = ResourceNotificationMode.fromWire(section['mode'] as String?);
    return ResourceNotificationPreferences(
      mode: mode,
      emailEnabled: _readBool(channels, 'email', fallback: true),
      pushEnabled: _readBool(channels, 'push', fallback: false),
      includeMyLearningSkills: _readBool(
        section,
        'includeMyLearningSkills',
        fallback: true,
      ),
      selectedHorseIds: List.unmodifiable(horseIds),
      enabledAt: _parseTimestampOrDate(section['enabledAt']),
      updatedAt: _parseTimestampOrDate(section['updatedAt']),
    );
  }

  final ResourceNotificationMode mode;
  final bool emailEnabled;
  final bool pushEnabled;
  final bool includeMyLearningSkills;
  final List<String> selectedHorseIds;
  final DateTime? enabledAt;
  final DateTime? updatedAt;

  bool get isEnabled => mode != ResourceNotificationMode.off;

  bool get hasAnyScope =>
      includeMyLearningSkills || selectedHorseIds.isNotEmpty;

  bool get hasInstantChannel => emailEnabled || pushEnabled;

  ResourceNotificationPreferences copyWith({
    ResourceNotificationMode? mode,
    bool? emailEnabled,
    bool? pushEnabled,
    bool? includeMyLearningSkills,
    List<String>? selectedHorseIds,
    DateTime? enabledAt,
    bool clearEnabledAt = false,
    DateTime? updatedAt,
  }) {
    return ResourceNotificationPreferences(
      mode: mode ?? this.mode,
      emailEnabled: emailEnabled ?? this.emailEnabled,
      pushEnabled: pushEnabled ?? this.pushEnabled,
      includeMyLearningSkills:
          includeMyLearningSkills ?? this.includeMyLearningSkills,
      selectedHorseIds: List.unmodifiable(
        selectedHorseIds ?? this.selectedHorseIds,
      ),
      enabledAt: clearEnabledAt ? null : (enabledAt ?? this.enabledAt),
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toFirestoreMap({
    required String ownerUid,
    required String riderEmail,
    required String riderProfileId,
    required bool setServerEnabledAt,
    required bool clearEnabledAt,
  }) {
    final normalizedEmail = riderEmail.trim().toLowerCase();
    final uniqueHorseIds = selectedHorseIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    final Object? enabledAtValue;
    if (clearEnabledAt || mode == ResourceNotificationMode.off) {
      enabledAtValue = null;
    } else if (setServerEnabledAt || enabledAt == null) {
      enabledAtValue = FieldValue.serverTimestamp();
    } else {
      enabledAtValue = Timestamp.fromDate(enabledAt!);
    }

    return {
      'ownerUid': ownerUid.trim(),
      'riderEmail': normalizedEmail,
      'riderProfileId': riderProfileId.trim(),
      'newResources': {
        'mode': mode.wireValue,
        'channels': {'email': emailEnabled, 'push': pushEnabled},
        'includeMyLearningSkills': includeMyLearningSkills,
        'selectedHorseIds': uniqueHorseIds,
        'enabledAt': enabledAtValue,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ResourceNotificationPreferences &&
        mode == other.mode &&
        emailEnabled == other.emailEnabled &&
        pushEnabled == other.pushEnabled &&
        includeMyLearningSkills == other.includeMyLearningSkills &&
        listEquals(selectedHorseIds, other.selectedHorseIds) &&
        enabledAt == other.enabledAt &&
        updatedAt == other.updatedAt;
  }

  @override
  int get hashCode => Object.hash(
    mode,
    emailEnabled,
    pushEnabled,
    includeMyLearningSkills,
    Object.hashAll(selectedHorseIds),
    enabledAt,
    updatedAt,
  );
}

bool _readBool(
  Map<String, dynamic> map,
  String key, {
  required bool fallback,
}) {
  final value = map[key];
  return value is bool ? value : fallback;
}

DateTime? _parseTimestampOrDate(Object? raw) {
  if (raw == null) return null;
  if (raw is Timestamp) return raw.toDate();
  return parseFlexibleDateTime(raw);
}

/// Backend-neutral store contract for [ResourceNotificationPreferences].
abstract interface class ResourceNotificationPreferencesStore {
  Stream<ResourceNotificationPreferences> watch(String uid);

  Future<ResourceNotificationPreferences> fetch(String uid);

  Future<void> save({
    required String uid,
    required String riderEmail,
    required String riderProfileId,
    required ResourceNotificationPreferences preferences,
    required ResourceNotificationMode previousMode,
  });
}

/// Cloud Firestore-backed preferences store at `NotificationPreferences/{uid}`.
class FirestoreResourceNotificationPreferencesStore
    implements ResourceNotificationPreferencesStore {
  FirestoreResourceNotificationPreferencesStore({FirebaseFirestore? firestore})
    : _customFirestore = firestore;

  final FirebaseFirestore? _customFirestore;

  CollectionReference<Map<String, dynamic>> get _collection =>
      (_customFirestore ?? FirebaseFirestore.instance).collection(
        'NotificationPreferences',
      );

  @override
  Stream<ResourceNotificationPreferences> watch(String uid) {
    final trimmed = uid.trim();
    if (trimmed.isEmpty) {
      return Stream.value(const ResourceNotificationPreferences());
    }
    return _collection
        .doc(trimmed)
        .snapshots()
        .map(
          (snap) => ResourceNotificationPreferences.fromFirestoreMap(
            snap.exists ? snap.data() : null,
          ),
        );
  }

  @override
  Future<ResourceNotificationPreferences> fetch(String uid) async {
    final trimmed = uid.trim();
    if (trimmed.isEmpty) {
      return const ResourceNotificationPreferences();
    }
    final snap = await _collection.doc(trimmed).get();
    return ResourceNotificationPreferences.fromFirestoreMap(
      snap.exists ? snap.data() : null,
    );
  }

  @override
  Future<void> save({
    required String uid,
    required String riderEmail,
    required String riderProfileId,
    required ResourceNotificationPreferences preferences,
    required ResourceNotificationMode previousMode,
  }) async {
    final trimmedUid = uid.trim();
    if (trimmedUid.isEmpty) {
      throw ArgumentError('uid must not be empty');
    }
    final transitioningFromOff =
        previousMode == ResourceNotificationMode.off &&
        preferences.mode != ResourceNotificationMode.off;
    final turningOff = preferences.mode == ResourceNotificationMode.off;
    final data = preferences.toFirestoreMap(
      ownerUid: trimmedUid,
      riderEmail: riderEmail,
      riderProfileId: riderProfileId.isNotEmpty
          ? riderProfileId
          : RiderProfileRepository.profileDocIdForEmail(riderEmail),
      setServerEnabledAt: transitioningFromOff,
      clearEnabledAt: turningOff,
    );
    await _collection.doc(trimmedUid).set(data);
  }
}

/// In-memory store for deterministic widget and unit tests.
class InMemoryResourceNotificationPreferencesStore
    implements ResourceNotificationPreferencesStore {
  InMemoryResourceNotificationPreferencesStore({
    Map<String, ResourceNotificationPreferences>? initialByUid,
  }) : _byUid = {
         if (initialByUid != null) ...initialByUid,
       };

  final Map<String, ResourceNotificationPreferences> _byUid;
  final Map<String, StreamController<ResourceNotificationPreferences>>
  _controllers = {};
  final List<ResourceNotificationPreferences> savedHistory = [];

  @override
  Stream<ResourceNotificationPreferences> watch(String uid) {
    final controller = _controllers.putIfAbsent(
      uid,
      StreamController<ResourceNotificationPreferences>.broadcast,
    );
    Future.microtask(() {
      if (!controller.isClosed) {
        controller.add(
          _byUid[uid] ?? const ResourceNotificationPreferences(),
        );
      }
    });
    return controller.stream;
  }

  @override
  Future<ResourceNotificationPreferences> fetch(String uid) async {
    return _byUid[uid] ?? const ResourceNotificationPreferences();
  }

  @override
  Future<void> save({
    required String uid,
    required String riderEmail,
    required String riderProfileId,
    required ResourceNotificationPreferences preferences,
    required ResourceNotificationMode previousMode,
  }) async {
    final now = DateTime.now();
    final updated = switch (preferences.mode) {
      ResourceNotificationMode.off => preferences.copyWith(
        clearEnabledAt: true,
        updatedAt: now,
      ),
      _ => preferences.copyWith(
        enabledAt:
            previousMode == ResourceNotificationMode.off ||
                preferences.enabledAt == null
            ? now
            : preferences.enabledAt,
        updatedAt: now,
      ),
    };
    _byUid[uid] = updated;
    savedHistory.add(updated);
    final controller = _controllers[uid];
    if (controller != null && !controller.isClosed) {
      controller.add(updated);
    }
  }

  Future<void> close() => Future.wait<void>([
    for (final controller in _controllers.values) controller.close(),
  ]);
}
