/* Mom Watch – Web-App (PWA): Service Worker anmelden, Push für dieses Gerät ein-/ausschalten, Hinweise fürs iPhone.
 * Konfiguration im <meta name="mw-push"> (base, csrf, key). Zustände der Karte [data-pwa] und des Hinweises [data-pwa-hint]:
 *   install     iPhone/iPad im Browser: erst „Zum Home-Bildschirm“, Safari kann Push nur in der installierten Web-App
 *   off         Push möglich, aber auf diesem Gerät noch nicht eingeschaltet
 *   on          eingeschaltet
 *   denied      im System abgelehnt
 *   unsupported Browser kann kein Web-Push */
(function () {
  'use strict';
  var meta = document.querySelector('meta[name="mw-push"]');
  if (!meta) return;
  var cfg = JSON.parse(meta.content);
  var ua = navigator.userAgent;
  var ios = /iPhone|iPad|iPod/.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1);
  var standalone = window.matchMedia('(display-mode: standalone)').matches || navigator.standalone === true;
  var supported = 'serviceWorker' in navigator && 'PushManager' in window && 'Notification' in window;
  var reg = null;
  document.documentElement.classList.toggle('pwa-standalone', standalone);

  function b64u(s) {
    var p = '='.repeat((4 - s.length % 4) % 4), b = atob((s + p).replace(/-/g, '+').replace(/_/g, '/')), a = new Uint8Array(b.length);
    for (var i = 0; i < b.length; i++) a[i] = b.charCodeAt(i);
    return a;
  }
  function post(path, data) {
    var fd = new FormData();
    fd.append('csrf', cfg.csrf);
    Object.keys(data || {}).forEach(function (k) { fd.append(k, data[k]); });
    return fetch(cfg.base + path, { method: 'POST', body: fd, credentials: 'same-origin' }).then(function (r) {
      return r.json().catch(function () { return {}; }).then(function (j) { if (!r.ok) throw new Error(j.error || ('HTTP ' + r.status)); return j; });
    });
  }
  function send(sub) {
    var j = sub.toJSON();
    return post('/push/abo', { endpoint: j.endpoint, p256dh: j.keys.p256dh, auth: j.keys.auth, standalone: standalone ? '1' : '' });
  }
  function sameKey(sub) {
    var k = sub.options && sub.options.applicationServerKey;
    if (!k) return true;
    var a = new Uint8Array(k), b = b64u(cfg.key);
    if (a.length !== b.length) return false;
    for (var i = 0; i < a.length; i++) if (a[i] !== b[i]) return false;
    return true;
  }

  function state() {
    // Safari am iPhone kann Push nur in der installierten Web-App
    if (ios && !standalone) return Promise.resolve('install');
    if (!supported) return Promise.resolve('unsupported');
    if (Notification.permission === 'denied') return Promise.resolve('denied');
    if (!reg) return Promise.resolve('off');
    return reg.pushManager.getSubscription().then(function (s) { return s && Notification.permission === 'granted' ? 'on' : 'off'; });
  }
  function show(st) {
    document.querySelectorAll('[data-pwa]').forEach(function (card) {
      // Überall zeigen, wo Web-Push geht (iPhone, Chrome, Edge, Firefox) – nur nicht in Browsern ohne Push
      card.hidden = st === 'unsupported' && !ios;
      card.dataset.state = st;
      card.querySelectorAll('[data-when]').forEach(function (el) { el.hidden = el.dataset.when.split(' ').indexOf(st) < 0; });
    });
    // Hinweis auf der Übersicht: nur fürs iPhone bzw. die installierte Web-App, solange Push fehlt
    document.querySelectorAll('[data-pwa-hint]').forEach(function (el) {
      // Hat die Person die Web-App schon mit Push (anderes Fenster), in Safari nicht nochmal drängeln
      var want = (ios || standalone) && (st === 'install' || st === 'off' || st === 'denied') && !(cfg.has && !standalone);
      el.hidden = !want;
      el.querySelectorAll('[data-when]').forEach(function (x) { x.hidden = x.dataset.when.split(' ').indexOf(st) < 0; });
    });
  }
  function note(el, text, bad) {
    var out = el.closest('[data-pwa], [data-pwa-hint]');
    var p = out && out.querySelector('[data-pwa-msg]');
    if (!p) return;
    p.hidden = !text;
    p.textContent = text || '';
    p.classList.toggle('bad', !!bad);
  }
  function refresh() { return state().then(show); }

  function enable(btn) {
    // Zuerst um Erlaubnis fragen: Safari erlaubt das nur direkt nach dem Tippen.
    var ask = Notification.permission === 'granted' ? Promise.resolve('granted') : Notification.requestPermission();
    btn.disabled = true;
    note(btn, '');
    return Promise.resolve(ask).then(function (perm) {
      if (perm !== 'granted') throw new Error(perm === 'denied' ? 'denied' : 'Nicht erlaubt.');
      return reg || navigator.serviceWorker.register(cfg.base + '/sw.js').then(function (r) { reg = r; return r; });
    }).then(function () { return navigator.serviceWorker.ready; }).then(function (r) {
      reg = r;
      return r.pushManager.getSubscription();
    }).then(function (old) {
      if (old && sameKey(old)) return old;
      return (old ? old.unsubscribe() : Promise.resolve()).then(function () {
        return reg.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: b64u(cfg.key) });
      });
    }).then(send).then(function () {
      return post('/push/test', {});
    }).then(function () {
      note(btn, 'Eingeschaltet. Eine Test-Meldung ist unterwegs.');
    }).catch(function (e) {
      if (e && e.message === 'denied') return;
      note(btn, 'Hat nicht geklappt: ' + (e && e.message ? e.message : e), true);
    }).then(function () { btn.disabled = false; return refresh(); });
  }
  function disable(btn) {
    btn.disabled = true;
    return (reg ? reg.pushManager.getSubscription() : Promise.resolve(null)).then(function (s) {
      if (!s) return null;
      var ep = s.endpoint;
      return s.unsubscribe().then(function () { return post('/push/aus', { endpoint: ep }); });
    }).catch(function () {}).then(function () { btn.disabled = false; note(btn, 'Auf diesem Gerät ausgeschaltet.'); return refresh(); });
  }
  function test(btn) {
    btn.disabled = true;
    return post('/push/test', {}).then(function () { note(btn, 'Test verschickt. Kommt gleich an.'); })
      .catch(function (e) { note(btn, 'Hat nicht geklappt: ' + e.message, true); })
      .then(function () { btn.disabled = false; });
  }

  document.addEventListener('click', function (ev) {
    var b = ev.target.closest && ev.target.closest('[data-pwa-do]');
    if (!b) return;
    ev.preventDefault();
    var what = b.dataset.pwaDo;
    if (what === 'on') enable(b); else if (what === 'off') disable(b); else if (what === 'test') test(b);
  });

  // Chrome/Edge: eigener Knopf „Als App installieren“ (statt nur des kleinen Symbols in der Adresszeile)
  var installEvt = null;
  function showInstall() {
    document.querySelectorAll('[data-pwa-install]').forEach(function (el) { el.hidden = !installEvt || standalone; });
  }
  window.addEventListener('beforeinstallprompt', function (e) { e.preventDefault(); installEvt = e; showInstall(); });
  window.addEventListener('appinstalled', function () { installEvt = null; showInstall(); });
  document.addEventListener('click', function (ev) {
    var b = ev.target.closest && ev.target.closest('[data-pwa-install] button');
    if (!b || !installEvt) return;
    ev.preventDefault();
    installEvt.prompt();
    installEvt.userChoice.then(function () { installEvt = null; showInstall(); });
  });

  if (!supported) { refresh(); return; }
  navigator.serviceWorker.register(cfg.base + '/sw.js').then(function (r) {
    reg = r;
    // Ist Push schon an, dem Server das Abo nochmal melden (heilt z. B. ein auf dem Server entferntes Gerät).
    return r.pushManager.getSubscription().then(function (s) {
      if (s && Notification.permission === 'granted' && sameKey(s)) return send(s).catch(function () {});
    });
  }).catch(function () {}).then(refresh);
  // Zähler auf dem App-Symbol zurücksetzen, sobald die App offen ist
  if (navigator.clearAppBadge) navigator.clearAppBadge().catch(function () {});
})();
