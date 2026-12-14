/* Mom Watch – Service Worker der Web-App (PWA). Zeigt Web-Push-Meldungen an und öffnet beim Tippen die passende Seite.
 * Auf dem iPhone geht das ab iOS 16.4, wenn Mom Watch über „Teilen › Zum Home-Bildschirm“ installiert ist. */
'use strict';

self.addEventListener('install', function () { self.skipWaiting(); });
self.addEventListener('activate', function (e) { e.waitUntil(self.clients.claim()); });

self.addEventListener('push', function (e) {
  var d = {};
  try { d = e.data ? e.data.json() : {}; } catch (_) { d = { body: e.data ? e.data.text() : '' }; }
  var scope = self.registration.scope;
  var opts = {
    body: d.body || '',
    icon: scope + 'assets/icon-192.png',
    badge: scope + 'assets/icon-192.png',
    data: { url: new URL(d.url || '', scope).href },
    requireInteraction: !!d.alarm,
    vibrate: d.alarm ? [400, 200, 400, 200, 800] : [200]
  };
  if (d.tag) { opts.tag = d.tag; opts.renotify = true; }
  // iOS verlangt, dass jede Push-Nachricht auch sichtbar angezeigt wird – sonst wird das Abo beendet.
  e.waitUntil(Promise.all([
    self.registration.showNotification(d.title || 'Mom Watch', opts),
    self.navigator && self.navigator.setAppBadge ? self.navigator.setAppBadge().catch(function () {}) : null
  ]));
});

self.addEventListener('notificationclick', function (e) {
  e.notification.close();
  var url = (e.notification.data && e.notification.data.url) || self.registration.scope;
  e.waitUntil(self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(function (list) {
    for (var i = 0; i < list.length; i++) {
      var c = list[i];
      if (c.url.indexOf(self.registration.scope) === 0 && 'focus' in c) {
        return c.focus().then(function (w) { return w && w.navigate ? w.navigate(url) : null; }).catch(function () { return self.clients.openWindow(url); });
      }
    }
    return self.clients.openWindow(url);
  }));
});
