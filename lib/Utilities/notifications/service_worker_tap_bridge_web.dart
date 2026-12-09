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
    container.addEventListener(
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
    );
  } catch (_) {
    _listenerAttached = false;
  }
}
