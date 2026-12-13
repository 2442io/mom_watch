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
  var alarm = el.dataset.alarm === '1', isOpen = el.dataset.open === '1', file = el.dataset.file || 'Route';
  var follow = false, meOn = false, meWatch = null;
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
  ['pointerdown', 'wheel', 'touchstart'].forEach(function (t) { el.addEventListener(t, function () { moved = true; setFollow(false); }, { passive: true }); });
  // eigener Standort (blauer Punkt), nur solange „Mein Standort“ an ist
  var meAcc = L.circle([0, 0], { radius: 0, color: '#1a73e8', weight: 1, opacity: 0.4, fillOpacity: 0.1 });
  var meDot = L.circleMarker([0, 0], { radius: 8, color: '#fff', weight: 3, fillColor: '#1a73e8', fillOpacity: 1 });
  var meFirst = true;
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
    if (follow) map.setView(ll[ll.length - 1], Math.max(map.getZoom() || 0, 16));
    else if (!moved) { if (ll.length > 1) map.fitBounds(line.getBounds(), { padding: [28, 28], maxZoom: 16 }); else map.setView(ll[0], 15); }
    var ex = document.getElementById('karte-export'), gm = document.getElementById('karte-gmaps');
    if (ex && pts.length > 1) { ex.hidden = false; if (gm) gm.href = gmapsUrl(pts); }
    var dist = 0;
    for (var i = 1; i < pts.length; i++) dist += km(pts[i - 1], pts[i]);
    if (info) info.textContent = 'Letzter Standort ' + hm(end.at) + (pts.length > 1 ? ' · Weg seit ' + hm(pts[0].at) + ': ' + dist.toFixed(1).replace('.', ',') + ' km' : '');
    if (nav) { nav.href = 'https://www.google.com/maps/dir/?api=1&destination=' + end.lat + ',' + end.lng; nav.hidden = false; }
  }

  // Weg als Google-Maps-Route zu Fuß: Start, bis zu 8 Zwischenpunkte (gleichmäßig nach Strecke), Ziel
  function gmapsUrl(p) {
    var f = function (x) { return x.lat.toFixed(6) + ',' + x.lng.toFixed(6); };
    var acc = [0];
    for (var i = 1; i < p.length; i++) acc.push(acc[i - 1] + km(p[i - 1], p[i]));
    var total = acc[acc.length - 1], via = [], j = 1;
    if (total > 0.05) for (var k = 1; k <= 8; k++) {
      var want = total * k / 9;
      while (j < p.length - 1 && acc[j] < want) j++;
      if (j < p.length - 1) via.push(f(p[j]));
    }
    via = via.filter(function (v, i) { return via.indexOf(v) === i; });
    return 'https://www.google.com/maps/dir/?api=1&travelmode=walking&origin=' + f(p[0]) + '&destination=' + f(p[p.length - 1])
      + (via.length ? '&waypoints=' + encodeURIComponent(via.join('|')) : '');
  }
  function esc(t) { return String(t).replace(/[<>&"']/g, function (c) { return '&#' + c.charCodeAt(0) + ';'; }); }
  // GPX 1.1 mit Zeitstempeln: öffnet sich in Google My Maps, Komoot, OsmAnd, Garmin …
  function gpx(p) {
    var out = '<?xml version="1.0" encoding="UTF-8"?>\n<gpx version="1.1" creator="Mom Watch" xmlns="http://www.topografix.com/GPX/1/1">\n'
      + '<metadata><name>' + esc(file) + '</name><time>' + new Date(p[0].at * 1000).toISOString() + '</time></metadata>\n<trk><name>' + esc(file) + '</name><trkseg>\n';
    p.forEach(function (x) { out += '<trkpt lat="' + x.lat.toFixed(6) + '" lon="' + x.lng.toFixed(6) + '"><time>' + new Date(x.at * 1000).toISOString() + '</time></trkpt>\n'; });
    return out + '</trkseg></trk>\n</gpx>\n';
  }
  function setFollow(on) {
    follow = on;
    var b = document.getElementById('karte-follow');
    if (b) { b.setAttribute('aria-pressed', on ? 'true' : 'false'); b.classList.toggle('quiet', !on); }
    if (on) { moved = true; draw(); }
  }
  function setMe(on) {
    meOn = on;
    var b = document.getElementById('karte-me');
    if (b) { b.setAttribute('aria-pressed', on ? 'true' : 'false'); b.classList.toggle('quiet', !on); }
    if (!on) { if (meWatch !== null) navigator.geolocation.clearWatch(meWatch); meWatch = null; meDot.remove(); meAcc.remove(); return; }
    if (!navigator.geolocation) { if (info) info.textContent = 'Dieser Browser kann den eigenen Standort nicht zeigen.'; meOn = false; return; }
    meFirst = true;
    meWatch = navigator.geolocation.watchPosition(function (pos) {
      var ll = [pos.coords.latitude, pos.coords.longitude];
      meDot.setLatLng(ll).addTo(map).bindTooltip('Du');
      meAcc.setLatLng(ll).setRadius(Math.min(pos.coords.accuracy || 0, 2000)).addTo(map);
      if (meFirst) { meFirst = false; setFollow(false); moved = true; var b = line.getBounds(); if (pts.length) { b.extend(ll); map.fitBounds(b, { padding: [28, 28], maxZoom: 17 }); } else map.setView(ll, 16); }
    }, function () { if (info) info.textContent = 'Eigener Standort nicht verfügbar (Freigabe im Browser erlauben).'; setMe(false); },
    { enableHighAccuracy: true, maximumAge: 10000, timeout: 30000 });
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
  // offene Tour: alle 30 Sekunden neue Punkte (statt die ganze Seite neu zu laden)
  // (die Seite lädt sich nur neu, solange weder „folgen“ noch „Mein Standort“ an ist – Ansicht bleibt gemerkt)
  if (isOpen) setInterval(function () { if (follow || meOn) load(); else location.reload(); }, 30000);
  var b = document.getElementById('karte-fit');
  if (b) b.addEventListener('click', function () { setFollow(false); moved = false; store.removeItem(vk); draw(); });
  var fb = document.getElementById('karte-follow');
  if (fb) fb.addEventListener('click', function () { setFollow(!follow); });
  var mb = document.getElementById('karte-me');
  if (mb) mb.addEventListener('click', function () { setMe(!meOn); });
  var gb = document.getElementById('karte-gpx');
  if (gb) gb.addEventListener('click', function () {
    if (pts.length < 2) return;
    var a = document.createElement('a');
    a.href = URL.createObjectURL(new Blob([gpx(pts)], { type: 'application/gpx+xml' }));
    a.download = file.replace(/[\\/:*?"<>|]+/g, '').trim() + '.gpx';
    document.body.appendChild(a); a.click(); a.remove();
    setTimeout(function () { URL.revokeObjectURL(a.href); }, 5000);
  });
})();
