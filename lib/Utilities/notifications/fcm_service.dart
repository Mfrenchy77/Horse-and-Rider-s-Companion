import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:horseandriderscompanion/Utilities/notifications/push_notification_service.dart';
import 'package:horseandriderscompanion/Utilities/notifications/service_worker_tap_bridge.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FcmService implements PushNotificationService {
  const FcmService({this.webVapidKeyOverride});

  /// Optional Web Push key override (useful in tests).
  final String? webVapidKeyOverride;

  /// Web Push certificate key passed at build time via
  /// `--dart-define=FCM_WEB_VAPID_KEY=<public-vapid-key>`.
  static const String webVapidKey = String.fromEnvironment('FCM_WEB_VAPID_KEY');
  static const String webServiceWorkerPath = '/push/firebase-messaging-sw.js';
  static const String _storedTokenPrefsKey = 'fcm_registered_device_token';
  static const String _deviceDisabledPrefsKey = 'fcm_device_push_disabled';
  static const String _permissionRequestedPrefsKey =
      'fcm_notification_permission_requested';

  static StreamSubscription<String>? _onRegisteredSubscription;
  static final StreamController<PushNotificationTap> _tapController =
      StreamController<PushNotificationTap>.broadcast();
  static final StreamController<PushNotificationTap> _foregroundController =
      StreamController<PushNotificationTap>.broadcast();
  static bool _messageStreamsWired = false;

  String get _effectiveWebVapidKey {
    final override = webVapidKeyOverride?.trim() ?? '';
    return override.isNotEmpty ? override : webVapidKey.trim();
  }

  /// Returns the normalized platform identifier for FCM token records.
  @visibleForTesting
  static String platformName([TargetPlatform? platform]) =>
      platformNameFor(platform: platform);

  @visibleForTesting
  static String platformNameFor({TargetPlatform? platform, bool? isWeb}) {
    if (isWeb ?? kIsWeb) return 'web';
    final target = platform ?? defaultTargetPlatform;
    return switch (target) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      _ => 'other',
    };
  }

  static bool _isAuthorized(AuthorizationStatus status) =>
      status == AuthorizationStatus.authorized ||
      status == AuthorizationStatus.provisional;

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// On Android 13+, `getNotificationSettings()` reports `denied` both before
  /// the runtime permission has ever been requested and after a refusal.
  /// Always allow the explicit "Enable push on this device" action to call
  /// `requestPermission()` on Android when not yet authorized.
  @visibleForTesting
  static bool shouldRequestPermission({
    required AuthorizationStatus currentStatus,
    required bool isAndroid,
  }) {
    if (_isAuthorized(currentStatus)) return false;
    if (isAndroid) return true;
    return currentStatus != AuthorizationStatus.denied;
  }

  /// Resolves the UI status when permission is not currently authorized.
  @visibleForTesting
  static PushDeviceStatus statusForUnauthorizedSettings({
    required AuthorizationStatus status,
    required bool isAndroid,
    required bool hasRequestedBefore,
  }) {
    if (status == AuthorizationStatus.denied) {
      if (isAndroid && !hasRequestedBefore) {
        return PushDeviceStatus.permissionNeeded;
      }
      return PushDeviceStatus.denied;
    }
    return PushDeviceStatus.permissionNeeded;
  }

  void _ensureMessageStreamsWired() {
    if (_messageStreamsWired) return;
    _messageStreamsWired = true;
    try {
      FirebaseMessaging.onMessageOpenedApp.listen((message) {
        final tap = PushNotificationTap.parseFromData(
          message.data,
          title: message.notification?.title,
          body: message.notification?.body,
        );
        if (tap != null) {
          _tapController.add(tap);
        }
      });
      FirebaseMessaging.onMessage.listen((message) {
        final tap = PushNotificationTap.parseFromData(
          message.data,
          title: message.notification?.title,
          body: message.notification?.body,
        );
        if (tap != null) {
          _foregroundController.add(tap);
        }
      });
      attachServiceWorkerNotificationClickListener((data) {
        final tap = PushNotificationTap.parseFromData(data);
        if (tap != null) {
          _tapController.add(tap);
        }
      });
    } catch (_) {
      _messageStreamsWired = false;
    }
  }

  @override
  Stream<PushNotificationTap> get onNotificationTap {
    _ensureMessageStreamsWired();
    return _tapController.stream;
  }

  @override
  Stream<PushNotificationTap> get onForegroundNotification {
    _ensureMessageStreamsWired();
    return _foregroundController.stream;
  }

  @override
  Future<PushNotificationTap?> getInitialNotificationTap() async {
    try {
      final message = await FirebaseMessaging.instance.getInitialMessage();
      if (message == null) return null;
      return PushNotificationTap.parseFromData(
        message.data,
        title: message.notification?.title,
        body: message.notification?.body,
      );
    } catch (_) {
      return null;
    }
  }

  /// Silently refreshes the device token only when notification permission is
  /// already granted so loading a profile never surprises a web or native user
  /// with an unprompted permission dialog.
  @override
  Future<void> ensureRegistered(String userEmail) async {
    try {
      final normalizedEmail = userEmail.trim().toLowerCase();
      if (normalizedEmail.isEmpty) return;
      if (kIsWeb && _effectiveWebVapidKey.isEmpty) return;
      if (await _isDeviceDisabled()) return;

      final messaging = FirebaseMessaging.instance;
      if (!await messaging.isSupported()) return;

      final settings = await messaging.getNotificationSettings();
      if (!_isAuthorized(settings.authorizationStatus)) return;

      if (kIsWeb) {
        final storedToken = await _readStoredToken();
        final hasSub = await hasActiveWebPushSubscription(webServiceWorkerPath);
        if ((storedToken == null || storedToken.isEmpty) && !hasSub) {
          return;
        }
        await prepareWebPushServiceWorker(webServiceWorkerPath);
      }

      _ensureMessageStreamsWired();
      await _registerAndPersistToken(
        messaging: messaging,
        normalizedEmail: normalizedEmail,
      );
    } catch (_) {
      // Best-effort refresh; UI status reports explicit problems on demand.
    }
  }

  @override
  Future<PushDeviceState> getDeviceStatus(String userEmail) async {
    try {
      if (kIsWeb && _effectiveWebVapidKey.isEmpty) {
        return const PushDeviceState(status: PushDeviceStatus.missingWebConfig);
      }
      final messaging = FirebaseMessaging.instance;
      if (!await messaging.isSupported()) {
        return const PushDeviceState(status: PushDeviceStatus.unsupported);
      }
      final settings = await messaging.getNotificationSettings();
      if (!_isAuthorized(settings.authorizationStatus)) {
        final requestedBefore = await _hasRequestedPermission();
        return PushDeviceState(
          status: statusForUnauthorizedSettings(
            status: settings.authorizationStatus,
            isAndroid: _isAndroid,
            hasRequestedBefore: requestedBefore,
          ),
        );
      }
      if (await _isDeviceDisabled()) {
        return const PushDeviceState(status: PushDeviceStatus.permissionNeeded);
      }
      final storedToken = await _readStoredToken();
      if (kIsWeb) {
        final hasSub = await hasActiveWebPushSubscription(webServiceWorkerPath);
        if (!hasSub) {
          await _clearStoredToken();
          return const PushDeviceState(
            status: PushDeviceStatus.permissionNeeded,
          );
        }
      }
      if (storedToken != null && storedToken.isNotEmpty) {
        return PushDeviceState(
          status: PushDeviceStatus.enabled,
          token: storedToken,
        );
      }
      return const PushDeviceState(status: PushDeviceStatus.permissionNeeded);
    } catch (e) {
      return PushDeviceState(
        status: PushDeviceStatus.error,
        detail: e.toString(),
      );
    }
  }

  @override
  Future<PushDeviceState> enableOnThisDevice(
    String userEmail, {
    String? uid,
  }) async {
    try {
      final normalizedEmail = userEmail.trim().toLowerCase();
      if (normalizedEmail.isEmpty) {
        return const PushDeviceState(
          status: PushDeviceStatus.error,
          detail: 'Sign in with a verified email to enable push notifications.',
        );
      }
      if (kIsWeb && _effectiveWebVapidKey.isEmpty) {
        return const PushDeviceState(status: PushDeviceStatus.missingWebConfig);
      }
      final messaging = FirebaseMessaging.instance;
      if (!await messaging.isSupported()) {
        return const PushDeviceState(status: PushDeviceStatus.unsupported);
      }

      final current = await messaging.getNotificationSettings();
      if (!_isAuthorized(current.authorizationStatus) &&
          !shouldRequestPermission(
            currentStatus: current.authorizationStatus,
            isAndroid: _isAndroid,
          )) {
        return const PushDeviceState(status: PushDeviceStatus.denied);
      }

      final NotificationSettings settings;
      if (_isAuthorized(current.authorizationStatus)) {
        settings = current;
      } else {
        await _setPermissionRequested(true);
        settings = await messaging.requestPermission();
      }
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        return const PushDeviceState(status: PushDeviceStatus.denied);
      }
      if (!_isAuthorized(settings.authorizationStatus)) {
        return const PushDeviceState(status: PushDeviceStatus.permissionNeeded);
      }

      _ensureMessageStreamsWired();
      await _setDeviceDisabled(false);
      if (kIsWeb) {
        await prepareWebPushServiceWorker(webServiceWorkerPath);
      }
      final token = await _registerAndPersistToken(
        messaging: messaging,
        normalizedEmail: normalizedEmail,
        uid: uid,
      );
      if (token == null || token.isEmpty) {
        return const PushDeviceState(
          status: PushDeviceStatus.error,
          detail: 'Could not register a push token for this device.',
        );
      }
      if (kIsWeb) {
        final hasSub = await hasActiveWebPushSubscription(webServiceWorkerPath);
        if (!hasSub) {
          await _clearStoredToken();
          return const PushDeviceState(
            status: PushDeviceStatus.error,
            detail:
                'Browser push subscription was not created for this device. '
                'Reload and try again.',
          );
        }
      }
      return PushDeviceState(status: PushDeviceStatus.enabled, token: token);
    } catch (e) {
      return PushDeviceState(
        status: PushDeviceStatus.error,
        detail: e.toString(),
      );
    }
  }

  @override
  Future<PushDeviceState> disableOnThisDevice(String userEmail) async {
    try {
      await _setDeviceDisabled(true);
      final normalizedEmail = userEmail.trim().toLowerCase();
      final storedToken = await _readStoredToken();
      if (normalizedEmail.isNotEmpty &&
          storedToken != null &&
          storedToken.isNotEmpty) {
        await FirebaseFirestore.instance
            .collection('RiderProfiles')
            .doc(normalizedEmail)
            .collection('tokens')
            .doc(storedToken)
            .delete();
      }
      await _clearStoredToken();
      final messaging = FirebaseMessaging.instance;
      if (await messaging.isSupported()) {
        try {
          await messaging.unregister();
        } catch (_) {}
      }
      if (kIsWeb) {
        await unsubscribeWebPushServiceWorker(webServiceWorkerPath);
      }
      final settings = await messaging.getNotificationSettings();
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        return const PushDeviceState(status: PushDeviceStatus.denied);
      }
      return const PushDeviceState(status: PushDeviceStatus.permissionNeeded);
    } catch (e) {
      return PushDeviceState(
        status: PushDeviceStatus.error,
        detail: e.toString(),
      );
    }
  }

  Future<String?> _registerAndPersistToken({
    required FirebaseMessaging messaging,
    required String normalizedEmail,
    String? uid,
  }) async {
    final completer = Completer<String?>();
    await _onRegisteredSubscription?.cancel();
    _onRegisteredSubscription = messaging.onRegistered.listen((token) async {
      if (token.isEmpty) return;
      await _persistToken(
        normalizedEmail: normalizedEmail,
        token: token,
        uid: uid,
      );
      if (!completer.isCompleted) {
        completer.complete(token);
      }
    });

    final vapidKey = kIsWeb ? _effectiveWebVapidKey : null;
    const swPath = kIsWeb ? webServiceWorkerPath : null;
    try {
      await messaging.register(
        vapidKey: vapidKey,
        serviceWorkerScriptPath: swPath,
      );
    } catch (_) {}

    String? token;
    try {
      token = await completer.future.timeout(const Duration(seconds: 5));
    } on TimeoutException {
      token = null;
    }

    if (token == null || token.isEmpty) {
      // ignore: deprecated_member_use
      final fallback = await messaging.getToken(
        vapidKey: vapidKey,
        serviceWorkerScriptPath: swPath,
      );
      if (fallback != null && fallback.isNotEmpty) {
        token = fallback;
        await _persistToken(
          normalizedEmail: normalizedEmail,
          token: token,
          uid: uid,
        );
      }
    }
    return token;
  }

  Future<void> _persistToken({
    required String normalizedEmail,
    required String token,
    String? uid,
  }) async {
    await _writeStoredToken(token);
    final doc = FirebaseFirestore.instance
        .collection('RiderProfiles')
        .doc(normalizedEmail)
        .collection('tokens')
        .doc(token);
    final trimmedUid = uid?.trim() ?? '';
    await doc.set({
      'token': token,
      'platform': platformName(),
      if (trimmedUid.isNotEmpty) 'uid': trimmedUid,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  static Future<String?> _readStoredToken() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_storedTokenPrefsKey);
    } catch (_) {
      return null;
    }
  }

  static Future<void> _writeStoredToken(String token) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storedTokenPrefsKey, token);
    } catch (_) {}
  }

  static Future<void> _clearStoredToken() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_storedTokenPrefsKey);
    } catch (_) {}
  }

  static Future<bool> _isDeviceDisabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_deviceDisabledPrefsKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _setDeviceDisabled(bool disabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_deviceDisabledPrefsKey, disabled);
    } catch (_) {}
  }

  static Future<bool> _hasRequestedPermission() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_permissionRequestedPrefsKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _setPermissionRequested(bool requested) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_permissionRequestedPrefsKey, requested);
    } catch (_) {}
  }

  /// Legacy compatibility helper preserving existing callers.
  static Future<void> registerDevice(String email) {
    return const FcmService().ensureRegistered(email);
  }
}
