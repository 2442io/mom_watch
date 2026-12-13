/*
 * Mom Watch – Ende-zu-Ende im Browser (für iPhones und alle ohne App).
 * Gleiches Verfahren wie die App (siehe server/src/E2e.php): X25519 + HKDF-SHA256 + AES-256-GCM.
 * Der private Schlüssel bleibt in diesem Browser (IndexedDB, nicht auslesbar). Der Server sieht nur Geheimtext.
 */
(function (root) {
  'use strict';
  var subtle = root.crypto && root.crypto.subtle;
  var enc = new TextEncoder(), dec = new TextDecoder();
  var INFO = enc.encode('mom-watch e2e v1');

  function b64(u8) { var s = ''; for (var i = 0; i < u8.length; i += 0x8000) s += String.fromCharCode.apply(null, u8.subarray(i, i + 0x8000)); return btoa(s); }
  function unb64(s) { var b = atob(s), u = new Uint8Array(b.length); for (var i = 0; i < b.length; i++) u[i] = b.charCodeAt(i); return u; }
  function rnd(n) { return root.crypto.getRandomValues(new Uint8Array(n)); }
  function cat(a, b) { var u = new Uint8Array(a.length + b.length); u.set(a); u.set(b, a.length); return u; }

  async function gcm(key, nonce, data, decrypt) {
    var k = await subtle.importKey('raw', key, 'AES-GCM', false, [decrypt ? 'decrypt' : 'encrypt']);
    var out = decrypt ? await subtle.decrypt({ name: 'AES-GCM', iv: nonce }, k, data) : await subtle.encrypt({ name: 'AES-GCM', iv: nonce }, k, data);
    return new Uint8Array(out);
  }
  async function wrapKey(shared, epk, rpk) {
    var k = await subtle.importKey('raw', shared, 'HKDF', false, ['deriveBits']);
    return new Uint8Array(await subtle.deriveBits({ name: 'HKDF', hash: 'SHA-256', salt: cat(epk, rpk), info: INFO }, k, 256));
  }
  async function x25519(priv, pubRaw) {
    var pub = await subtle.importKey('raw', pubRaw, { name: 'X25519' }, true, []);
    return new Uint8Array(await subtle.deriveBits({ name: 'X25519', public: pub }, priv, 256));
  }

  /** Umschlag für alle Schlüssel (Base64-Liste) erzeugen. */
  async function seal(plain, pubs) {
    var data = typeof plain === 'string' ? enc.encode(plain) : plain;
    var k = rnd(32), n = rnd(12), entries = [];
    for (var i = 0; i < pubs.length; i++) {
      var p = unb64(pubs[i]);
      var e = await subtle.generateKey({ name: 'X25519' }, true, ['deriveBits']);
      var epk = new Uint8Array(await subtle.exportKey('raw', e.publicKey));
      var wn = rnd(12);
      var w = await gcm(await wrapKey(await x25519(e.privateKey, p), epk, p), wn, k);
      entries.push({ p: pubs[i], e: b64(epk), n: b64(wn), w: b64(w) });
    }
    return JSON.stringify({ v: 1, n: b64(n), c: b64(await gcm(k, n, data)), k: entries });
  }

  /** Umschlag mit einem Schlüsselpaar {priv: CryptoKey, pub: Base64} öffnen. Zurück: Uint8Array oder null. */
  async function openWith(env, kp) {
    try {
      var j = typeof env === 'string' ? JSON.parse(env) : env;
      for (var i = 0; i < j.k.length; i++) {
        var e = j.k[i];
        if (e.p !== kp.pub) continue;
        var epk = unb64(e.e), rpk = unb64(kp.pub);
        var k = await gcm(await wrapKey(await x25519(kp.priv, epk), epk, rpk), unb64(e.n), unb64(e.w), true);
        return await gcm(k, unb64(j.n), unb64(j.c), true);
      }
    } catch (err) { /* nicht für uns oder beschädigt */ }
    return null;
  }

  async function sealFile(u8) { var k = rnd(32), n = rnd(12); return { blob: await gcm(k, n, u8), key: b64(k), nonce: b64(n) }; }
  async function openFile(u8, key, nonce) { try { return await gcm(unb64(key), unb64(nonce), u8, true); } catch (e) { return null; } }

  // ── Schlüssel dieses Browsers ──
  function idb() {
    return new Promise(function (res, rej) {
      var r = root.indexedDB.open('mom-watch-e2e', 1);
      r.onupgradeneeded = function () { r.result.createObjectStore('keys'); };
      r.onsuccess = function () { res(r.result); };
      r.onerror = function () { rej(r.error); };
    });
  }
  function idbDo(mode, fn) {
    return idb().then(function (d) {
      return new Promise(function (res, rej) {
        var t = d.transaction('keys', mode), s = t.objectStore('keys'), r = fn(s);
        t.oncomplete = function () { res(r && r.result); };
        t.onerror = function () { rej(t.error); };
      });
    });
  }
  var mine = null;
  async function myKey() {
    if (mine) return mine;
    var k = await idbDo('readonly', function (s) { return s.get('main'); });
    if (!k) {
      var g = await subtle.generateKey({ name: 'X25519' }, false, ['deriveBits']); // privat: nicht auslesbar
      k = { priv: g.privateKey, pub: b64(new Uint8Array(await subtle.exportKey('raw', g.publicKey))) };
      await idbDo('readwrite', function (s) { return s.put(k, 'main'); });
    }
    return (mine = k);
  }
  async function supported() {
    if (!subtle || !root.indexedDB) return false;
    try { await subtle.generateKey({ name: 'X25519' }, true, ['deriveBits']); return true; } catch (e) { return false; }
  }

  root.MWE2E = { seal: seal, openWith: openWith, sealFile: sealFile, openFile: openFile, b64: b64, unb64: unb64, myKey: myKey, supported: supported };

  // ── Seite: nur im Browser mit Konfiguration ──
  if (typeof document === 'undefined') return;
  var meta = document.querySelector('meta[name="mw-e2e"]');
  if (!meta) return;
  var cfg = JSON.parse(meta.content);

  function post(url, fd) { fd.append('csrf', cfg.csrf); return fetch(url, { method: 'POST', body: fd, credentials: 'same-origin' }); }
  async function keys(q) {
    var r = await fetch(cfg.base + '/e2e/keys?' + q, { credentials: 'same-origin' });
    if (!r.ok) throw new Error('Schlüssel nicht abrufbar');
    return r.json();
  }
  async function open(env) { return openWith(env, await myKey()); }
  function note(el, text) { el.textContent = text; el.classList.add('muted'); }

  async function register() {
    var k = await myKey(), flag = 'mw-e2e-reg:' + cfg.me;
    if (localStorage.getItem(flag) === k.pub && Math.random() > 0.05) return; // gelegentlich auffrischen
    var fd = new FormData(); fd.append('pub', k.pub);
    var r = await post(cfg.base + '/e2e/key', fd);
    if (r.ok) localStorage.setItem(flag, k.pub);
  }

  async function chatMessages() {
    var els = document.querySelectorAll('[data-e2e]');
    for (var i = 0; i < els.length; i++) {
      var el = els[i], txt = el.querySelector('.e2e-text');
      var raw = await open(el.getAttribute('data-e2e'));
      if (!raw) { note(txt, '🔒 Auf diesem Gerät nicht lesbar (verschlüsselt für andere Geräte).'); continue; }
      var m = JSON.parse(dec.decode(raw));
      txt.textContent = m.text || '';
      if (m.text && /^(?:\p{Extended_Pictographic}|️|‍|\p{Emoji_Modifier}|\s){1,8}$/u.test(m.text)) { txt.style.fontSize = '2.2em'; txt.style.lineHeight = '1.2'; }
      if (m.file && el.getAttribute('data-file-url')) fileView(el, m.file);
    }
  }
  async function fileBlob(url, f) {
    var r = await fetch(url, { credentials: 'same-origin' });
    var data = await openFile(new Uint8Array(await r.arrayBuffer()), f.key, f.nonce);
    return data ? URL.createObjectURL(new Blob([data], { type: f.mime || 'application/octet-stream' })) : null;
  }
  async function fileView(el, f) {
    var box = el.querySelector('.e2e-file'), url = el.getAttribute('data-file-url');
    if (/^image\/(jpeg|png|gif|webp)$/.test(f.mime || '')) {
      var src = await fileBlob(url, f);
      if (!src) return note(box, '🔒 Bild nicht lesbar');
      var a = document.createElement('a'); a.href = src; a.target = '_blank';
      var img = document.createElement('img'); img.src = src; img.alt = f.name || 'Foto';
      img.style.cssText = 'display:block;max-width:100%;max-height:320px;border-radius:10px;margin:2px 0 4px';
      a.appendChild(img); box.appendChild(a);
    } else {
      var l = document.createElement('a'); l.href = '#'; l.style.cssText = 'color:inherit;font-weight:600';
      l.textContent = '📎 ' + (f.name || 'Datei') + ' (' + (f.size / 1048576).toFixed(1).replace('.', ',') + ' MB)';
      l.onclick = async function (ev) {
        ev.preventDefault();
        var src = await fileBlob(url, f); if (!src) return alert('Datei nicht lesbar.');
        var d = document.createElement('a'); d.href = src; d.download = f.name || 'datei'; document.body.appendChild(d); d.click(); d.remove();
      };
      box.appendChild(l);
    }
  }

  function chatForm() {
    var form = document.querySelector('form[data-e2e-chat]');
    if (!form) return;
    form.addEventListener('submit', async function (ev) {
      ev.preventDefault();
      var btn = form.querySelector('button'), text = form.querySelector('textarea').value.trim(), fi = form.querySelector('input[type=file]');
      var file = fi && fi.files[0];
      if (!text && !file) return;
      if (file && file.size > 10 * 1048576) return alert('Die Datei ist zu groß (höchstens 10 MB).');
      btn.disabled = true;
      try {
        var k = await keys('chat=' + encodeURIComponent(form.getAttribute('data-e2e-chat')));
        if (k.missing && k.missing.length) console.info('Ohne Schlüssel (können nicht mitlesen):', k.missing.join(', '));
        var msg = { text: text }, fd = new FormData(), kind = 'text';
        if (file) {
          var f = await sealFile(new Uint8Array(await file.arrayBuffer()));
          kind = /^image\//.test(file.type) ? 'image' : 'file';
          msg.file = { name: file.name, mime: file.type || 'application/octet-stream', size: file.size, key: f.key, nonce: f.nonce };
          fd.append('blob', new Blob([f.blob]), 'blob');
        }
        fd.append('e2e_env', await seal(JSON.stringify(msg), k.keys.map(function (x) { return x.pub; })));
        fd.append('e2e_kind', kind);
        var r = await post(form.action, fd);
        location.href = r.url.split('#')[0] + '#ende';
      } catch (e) { alert('Senden hat nicht geklappt: ' + e.message); btn.disabled = false; }
    });
  }

  async function tripSecrets() {
    var els = document.querySelectorAll('[data-secret]');
    for (var i = 0; i < els.length; i++) {
      var el = els[i], raw = await open(el.getAttribute('data-secret'));
      if (!raw) { note(el, '🔒 Tour und Standort sind für andere Geräte verschlüsselt.'); continue; }
      var s = JSON.parse(dec.decode(raw)), cls = el.getAttribute('data-btn') || 'btn quiet';
      if (s.lat != null && s.lng != null) {
        // Karte mit Route auf der Detailseite (OpenStreetMap); ohne Detailseite wie früher Google Maps
        var a = document.createElement('a'); a.className = cls; var m = el.getAttribute('data-map');
        if (m) { a.href = m; } else { a.target = '_blank'; a.rel = 'noopener'; a.href = 'https://www.google.com/maps/search/?api=1&query=' + (+s.lat) + ',' + (+s.lng); }
        a.textContent = '📍 Karte';
        el.appendChild(a);
      }
      if (s.link && /^https?:\/\//i.test(s.link)) {
        var t = document.createElement('a'); t.className = cls; t.target = '_blank'; t.rel = 'noopener'; t.href = s.link; t.setAttribute('data-tour', ''); t.textContent = '🔗 Tour';
        el.appendChild(t);
      }
    }
  }

  function tripForm() {
    var form = document.querySelector('form[data-e2e-trip]');
    if (!form) return;
    form.addEventListener('submit', async function (ev) {
      var link = form.querySelector('[name=link]');
      if (!link || !link.value.trim() || form.dataset.sealed) return;
      ev.preventDefault();
      try {
        var nets = Array.prototype.map.call(form.querySelectorAll('[name="networks[]"]:checked'), function (x) { return x.value; });
        var k = await keys('networks=' + encodeURIComponent(nets.join(',')));
        var v = link.value.trim(); if (!/^https?:\/\//i.test(v)) v = 'https://' + v;
        form.querySelector('[name=secret]').value = await seal(JSON.stringify({ link: v }), k.keys.map(function (x) { return x.pub; }));
        link.value = '';
      } catch (e) {
        if (!confirm('Der Link kann nicht verschlüsselt werden. Ohne Link melden?')) return;
        link.value = '';
      }
      form.dataset.sealed = '1';
      form.submit();
    });
  }

  document.addEventListener('DOMContentLoaded', async function () {
    if (!(await supported())) {
      document.querySelectorAll('[data-e2e] .e2e-text, [data-secret]').forEach(function (el) { note(el, '🔒 Dieser Browser kann nicht entschlüsseln. Bitte Browser/iOS aktualisieren.'); });
      var f = document.querySelector('form[data-e2e-chat]'); if (f) f.querySelector('button').disabled = true;
      return;
    }
    try { await register(); } catch (e) { /* später nochmal */ }
    chatForm(); tripForm();
    await chatMessages();
    await tripSecrets();
  });
})(typeof window !== 'undefined' ? window : globalThis);
