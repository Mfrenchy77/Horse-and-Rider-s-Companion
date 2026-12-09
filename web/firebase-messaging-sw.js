// Service worker handling background Web Push notifications from FCM and
// opening the target Resource page when the rider taps a notification.

self.addEventListener('push', (event) => {
  if (!event.data) return;

  let payload = {};
  try {
    payload = event.data.json();
  } catch (_) {
    payload = {notification: {body: event.data.text()}};
  }

  const data = payload.data || {};
  const notification =
    payload.notification ||
    (payload.webpush && payload.webpush.notification) ||
    {};

  const title =
    notification.title ||
    data.title ||
    "Horse & Rider's Companion";
  const body = notification.body || data.body || '';
  const resourceId =
    typeof data.resourceId === 'string' ? data.resourceId.trim() : '';
  const fcmLink = payload.fcmOptions && payload.fcmOptions.link;
  const route =
    (typeof data.route === 'string' && data.route.startsWith('/') && data.route) ||
    (resourceId ? `/Resources/Comments/${encodeURIComponent(resourceId)}` : '') ||
    (typeof fcmLink === 'string' && fcmLink) ||
    '/Resources';

  event.waitUntil(
    self.clients
      .matchAll({type: 'window', includeUncontrolled: true})
      .then((windowClients) => {
        const hasFocusedClient = windowClients.some(
          (client) => client && client.focused,
        );
        if (hasFocusedClient) {
          return undefined;
        }
        return self.registration.showNotification(title, {
          body,
          icon: '/icons/Icon-192.png',
          badge: '/icons/Icon-192.png',
          tag: resourceId ? `resource_${resourceId}` : undefined,
          data: {
            url: route,
            route,
            resourceId,
          },
        });
      }),
  );
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const data = (event.notification && event.notification.data) || {};
  const rawTarget = data.route || data.url || '/';
  const targetUrl = new URL(rawTarget, self.location.origin).href;

  event.waitUntil(
    self.clients
      .matchAll({type: 'window', includeUncontrolled: true})
      .then(async (windowClients) => {
        for (const client of windowClients) {
          if (client && 'focus' in client) {
            await client.focus();
            if ('navigate' in client) {
              try {
                await client.navigate(targetUrl);
                return;
              } catch (_) {
                // Fall through to opening a fresh window if navigate is blocked.
              }
            }
          }
        }
        if (self.clients.openWindow) {
          return self.clients.openWindow(targetUrl);
        }
        return undefined;
      }),
  );
});
