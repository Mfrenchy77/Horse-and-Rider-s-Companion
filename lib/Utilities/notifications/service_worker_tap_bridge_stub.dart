/// No-op service worker notification click listener on non-web platforms.
void attachServiceWorkerNotificationClickListener(
  void Function(Map<String, dynamic> data) onNotificationClick,
) {}

/// Non-web platforms do not use a Web Push service worker subscription.
Future<bool> hasActiveWebPushSubscription(String scriptPath) async => false;

/// Non-web platforms do not require Web Push service worker preparation.
Future<void> prepareWebPushServiceWorker(String scriptPath) async {}

/// Non-web platforms do not have a Web Push service worker to unsubscribe.
Future<void> unsubscribeWebPushServiceWorker(String scriptPath) async {}
