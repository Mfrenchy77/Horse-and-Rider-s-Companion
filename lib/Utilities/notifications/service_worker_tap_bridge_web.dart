import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

bool _listenerAttached = false;

/// Attaches a single `navigator.serviceWorker` `message` listener on Flutter
/// Web so clicking a background Web Push notification focuses the active tab
/// and navigates in-app via GoRouter instead of reloading the WASM tab.
void attachServiceWorkerNotificationClickListener(
  void Function(Map<String, dynamic> data) onNotificationClick,
) {
  if (_listenerAttached) return;
  try {
    final container = web.window.navigator.serviceWorker;
    _listenerAttached = true;
    container
      ..addEventListener(
        'message',
        ((web.Event event) {
          final messageEvent = event as web.MessageEvent;
          final raw = messageEvent.data.dartify();
          if (raw is! Map) return;
          final map = <String, dynamic>{
            for (final entry in raw.entries) entry.key.toString(): entry.value,
          };
          if (map['type']?.toString() != 'hrc_notification_click') return;
          onNotificationClick(map);
        }).toJS,
      )
      ..startMessages();
  } catch (_) {
    _listenerAttached = false;
  }
}

String _registrationScriptUrl(web.ServiceWorkerRegistration reg) =>
    reg.active?.scriptURL ??
    reg.waiting?.scriptURL ??
    reg.installing?.scriptURL ??
    '';

/// Returns `true` when an active service worker for [scriptPath] holds an
/// active Web Push subscription.
Future<bool> hasActiveWebPushSubscription(String scriptPath) async {
  try {
    final registrations =
        (await web.window.navigator.serviceWorker.getRegistrations().toDart)
            .toDart;
    for (final reg in registrations) {
      final url = reg.active?.scriptURL ?? '';
      if (!url.endsWith(scriptPath)) continue;
      final sub = await reg.pushManager.getSubscription().toDart;
      if (sub != null) return true;
    }
    return false;
  } catch (_) {
    return false;
  }
}

/// Cleans up any legacy root-scope `/firebase-messaging-sw.js` registration,
/// registers [scriptPath], and waits briefly until the worker is activated so
/// FCM registration does not race Firefox's first activation.
Future<void> prepareWebPushServiceWorker(String scriptPath) async {
  try {
    final container = web.window.navigator.serviceWorker;
    final registrations = (await container.getRegistrations().toDart).toDart;
    for (final reg in registrations) {
      final url = _registrationScriptUrl(reg);
      if (url.endsWith('/firebase-messaging-sw.js') &&
          !url.endsWith(scriptPath)) {
        try {
          await reg.unregister().toDart;
        } catch (_) {}
      }
    }

    final reg = await container.register(scriptPath.toJS).toDart;
    if (reg.active != null && reg.active!.state == 'activated') {
      return;
    }
    final worker = reg.installing ?? reg.waiting ?? reg.active;
    if (worker != null && worker.state != 'activated') {
      final completer = Completer<void>();
      worker.addEventListener(
        'statechange',
        ((web.Event _) {
          final state = worker.state;
          if ((state == 'activated' || state == 'redundant') &&
              !completer.isCompleted) {
            completer.complete();
          }
        }).toJS,
      );
      await completer.future.timeout(
        const Duration(seconds: 5),
        onTimeout: () {},
      );
    }
  } catch (_) {}
}

/// Unsubscribes any active Web Push subscription owned by [scriptPath].
Future<void> unsubscribeWebPushServiceWorker(String scriptPath) async {
  try {
    final registrations =
        (await web.window.navigator.serviceWorker.getRegistrations().toDart)
            .toDart;
    for (final reg in registrations) {
      final url = _registrationScriptUrl(reg);
      if (!url.endsWith(scriptPath)) continue;
      try {
        final sub = await reg.pushManager.getSubscription().toDart;
        if (sub != null) {
          await sub.unsubscribe().toDart;
        }
      } catch (_) {}
    }
  } catch (_) {}
}
