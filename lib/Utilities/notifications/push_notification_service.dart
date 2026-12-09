import 'dart:async';

/// Status of push notifications on the current device or browser.
enum PushDeviceStatus {
  enabled,
  permissionNeeded,
  denied,
  unsupported,
  missingWebConfig,
  error,
}

/// Snapshot of push registration status on the current device.
class PushDeviceState {
  const PushDeviceState({required this.status, this.token, this.detail});

  final PushDeviceStatus status;
  final String? token;
  final String? detail;

  bool get isEnabled => status == PushDeviceStatus.enabled;
}

/// Deep-link payload parsed from a push notification tap or foreground message.
class PushNotificationTap {
  const PushNotificationTap({
    this.resourceId,
    this.route,
    this.title,
    this.body,
  });

  final String? resourceId;
  final String? route;
  final String? title;
  final String? body;

  static final RegExp _commentRoutePattern = RegExp(
    '^/Resources/Comments/([^/?#]+)',
  );

  /// Extracts a [PushNotificationTap] from FCM message `data`, or returns
  /// `null` when no actionable resource or internal route is present.
  static PushNotificationTap? parseFromData(
    Map<String, dynamic> data, {
    String? title,
    String? body,
  }) {
    final rawResourceId = data['resourceId']?.toString().trim() ?? '';
    final rawRoute = data['route']?.toString().trim() ?? '';
    var resourceId = rawResourceId.isNotEmpty ? rawResourceId : null;
    if (resourceId == null && rawRoute.isNotEmpty) {
      final match = _commentRoutePattern.firstMatch(rawRoute);
      if (match != null) {
        resourceId = Uri.decodeComponent(match.group(1)!);
      }
    }
    final route = rawRoute.startsWith('/')
        ? rawRoute
        : (resourceId != null
              ? '/Resources/Comments/${Uri.encodeComponent(resourceId)}'
              : null);
    if (resourceId == null && route == null) return null;
    return PushNotificationTap(
      resourceId: resourceId,
      route: route,
      title: title,
      body: body,
    );
  }
}

/// Backend-neutral interface for registering a device and handling push taps.
abstract interface class PushNotificationService {
  /// Silently refreshes device push registration for [userEmail] only when
  /// notification permission has already been granted.
  Future<void> ensureRegistered(String userEmail);

  /// Returns current push capability and permission status without prompting.
  Future<PushDeviceState> getDeviceStatus(String userEmail);

  /// Explicitly requests permission (if needed) and registers this device/browser
  /// for push notifications under `RiderProfiles/<email>/tokens/<token>`.
  Future<PushDeviceState> enableOnThisDevice(
    String userEmail, {
    String? uid,
  });

  /// Unregisters this device/browser and removes its token record.
  Future<PushDeviceState> disableOnThisDevice(String userEmail);

  /// Emits when the user taps a notification to open a Resource.
  Stream<PushNotificationTap> get onNotificationTap;

  /// Emits when a notification arrives while the app is in the foreground.
  Stream<PushNotificationTap> get onForegroundNotification;

  /// Returns the initial notification tap that launched a terminated app.
  Future<PushNotificationTap?> getInitialNotificationTap();
}

/// Default no-op implementation useful in unit tests and offline harnesses.
class NoOpPushNotificationService implements PushNotificationService {
  const NoOpPushNotificationService();

  @override
  Future<void> ensureRegistered(String userEmail) async {}

  @override
  Future<PushDeviceState> getDeviceStatus(String userEmail) async =>
      const PushDeviceState(status: PushDeviceStatus.permissionNeeded);

  @override
  Future<PushDeviceState> enableOnThisDevice(
    String userEmail, {
    String? uid,
  }) async =>
      const PushDeviceState(status: PushDeviceStatus.enabled, token: 'test');

  @override
  Future<PushDeviceState> disableOnThisDevice(String userEmail) async =>
      const PushDeviceState(status: PushDeviceStatus.permissionNeeded);

  @override
  Stream<PushNotificationTap> get onNotificationTap =>
      const Stream<PushNotificationTap>.empty();

  @override
  Stream<PushNotificationTap> get onForegroundNotification =>
      const Stream<PushNotificationTap>.empty();

  @override
  Future<PushNotificationTap?> getInitialNotificationTap() async => null;
}
