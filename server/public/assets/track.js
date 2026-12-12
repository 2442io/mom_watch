/*
 * Mom Watch – Karte mit Route einer Unterwegs-Meldung (Webseite, z. B. für iPhones).
 * Karte: OpenStreetMap über Leaflet (kostenlos, keine Google-API). Punkte von /m/<id>/route,
 * bei Ende-zu-Ende in diesem Browser entschlüsselt (MWE2E aus e2e.js) und für die Sitzung zwischengespeichert.
 */
(function () {
  'use strict';
  var el = document.getElementById('karte-map');
  if (!el || !window.L) return;
  var id = el.dataset.id, url = el.dataset.route, name = el.dataset.name || '';
  var info = document.getElementById('karte-info'), nav = document.getElementById('karte-nav');
  var css = getComputedStyle(document.documentElement);
  var brand = (css.getPropertyValue('--brand') || '#1e6b52').trim(), danger = (css.getPropertyValue('--danger') || '#c4302b').trim();
  var alarm = el.dataset.alarm === '1';
  var store = window.sessionStorage, ck = 'mw-route-' + id, vk = 'mw-view-' + id;
  var pts = [], last = 0;
  try { var c = JSON.parse(store.getItem(ck) || 'null'); if (c && c.pts) { pts = c.pts; last = c.last || 0; } } catch (e) { /* leer */ }

  var map = L.map(el, { zoomControl: true, attributionControl: false, scrollWheelZoom: false });
  L.control.attribution({ prefix: false }).addTo(map);
  L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', {
    maxZoom: 19, attribution: '© <a href="https://www.openstreetmap.org/copyright" target="_blank" rel="noopener">OpenStreetMap</a>'
  }).addTo(map);
  var line = L.polyline([], { color: brand, weight: 5, opacity: 0.85, lineJoin: 'round' }).addTo(map);
  var startDot = L.circleMarker([0, 0], { radius: 6, color: '#fff', weight: 2, fillColor: brand, fillOpacity: 1 });
  var acc = L.circle([0, 0], { radius: 0, color: alarm ? danger : brand, weight: 1, opacity: 0.4, fillOpacity: 0.12 });
  var here = L.circleMarker([0, 0], { radius: 10, color: '#fff', weight: 3, fillColor: alarm ? danger : brand, fillOpacity: 1 });
  var moved = false;
  try { var v = JSON.parse(store.getItem(vk) || 'null'); if (v) { map.setView([v.lat, v.lng], v.z); moved = true; } } catch (e) { /* leer */ }
  ['pointerdown', 'wheel', 'touchstart'].forEach(function (t) { el.addEventListener(t, function () { moved = true; }, { passive: true }); });
  map.on('moveend', function () { if (!moved) return; var c = map.getCenter(); store.setItem(vk, JSON.stringify({ lat: c.lat, lng: c.lng, z: map.getZoom() })); });

  function km(a, b) {
    var r = Math.PI / 180, dLat = (b.lat - a.lat) * r, dLng = (b.lng - a.lng) * r;
    var h = Math.sin(dLat / 2) * Math.sin(dLat / 2) + Math.cos(a.lat * r) * Math.cos(b.lat * r) * Math.sin(dLng / 2) * Math.sin(dLng / 2);
    return 12742 * Math.asin(Math.sqrt(h));
  }
  function hm(t) { var d = new Date(t * 1000); return String(d.getHours()).padStart(2, '0') + ':' + String(d.getMinutes()).padStart(2, '0'); }

  function draw() {
    if (!pts.length) { if (info) info.textContent = 'Noch kein Standort geteilt.'; if (!moved) map.setView([47.5, 14.5], 6); return; }
    var ll = pts.map(function (p) { return [p.lat, p.lng]; }), end = pts[pts.length - 1];
    line.setLatLngs(ll);
    startDot.setLatLng(ll[0]); if (pts.length > 1) startDot.addTo(map); else startDot.remove();
    here.setLatLng(ll[ll.length - 1]).addTo(map).bindTooltip((name ? name + ' · ' : '') + hm(end.at));
    if (end.acc) acc.setLatLng(ll[ll.length - 1]).setRadius(Math.min(end.acc, 2000)).addTo(map); else acc.remove();
    if (!moved) { if (ll.length > 1) map.fitBounds(line.getBounds(), { padding: [28, 28], maxZoom: 16 }); else map.setView(ll[0], 15); }
    var dist = 0;
    for (var i = 1; i < pts.length; i++) dist += km(pts[i - 1], pts[i]);
    if (info) info.textContent = 'Letzter Standort ' + hm(end.at) + (pts.length > 1 ? ' · Weg seit ' + hm(pts[0].at) + ': ' + dist.toFixed(1).replace('.', ',') + ' km' : '');
    if (nav) { nav.href = 'https://www.google.com/maps/dir/?api=1&destination=' + end.lat + ',' + end.lng; nav.hidden = false; }
  }

  async function load() {
    try {
      var r = await fetch(url + '?since=' + last + '&max=600', { credentials: 'same-origin' });
      if (!r.ok) return;
      var j = await r.json(), kp = null, add = [];
      for (var i = 0; i < j.points.length; i++) {
        var p = j.points[i];
        if (p.secret) {
          if (!window.MWE2E) continue;
          kp = kp || await window.MWE2E.myKey();
          var raw = await window.MWE2E.openWith(p.secret, kp);
          if (!raw) continue;
          var s = JSON.parse(new TextDecoder().decode(raw));
          if (s.lat == null || s.lng == null) continue;
          p = { at: p.at, lat: +s.lat, lng: +s.lng, acc: s.acc != null ? +s.acc : null };
        }
        add.push({ at: p.at, lat: +p.lat, lng: +p.lng, acc: p.acc });
        last = Math.max(last, p.at);
      }
      if (j.points.length && !add.length && !pts.length && info) info.textContent = '🔒 Standort ist für andere Geräte verschlüsselt.';
      if (add.length) { pts = pts.concat(add); store.setItem(ck, JSON.stringify({ pts: pts, last: last })); }
      if (add.length || !j.points.length) draw();
    } catch (e) { /* nächster Versuch beim Neuladen */ }
  }
  draw();
  load();
  var b = document.getElementById('karte-fit');
  if (b) b.addEventListener('click', function () { moved = false; store.removeItem(vk); draw(); });
})();
