// Mom Watch Webseite: Countdown in den Bildschirm-Attrappen. Nur die Ziffer, die wechselt, rollt (wie in der App).
(function () {
  var els = document.querySelectorAll('.js-cd');
  if (!els.length) return;
  var calm = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  var s = 299, old = '';
  function paint() {
    var t = Math.floor(s / 60) + ':' + String(s % 60).padStart(2, '0');
    els.forEach(function (el) {
      var c = el.querySelector('.cd');
      if (!c) { c = document.createElement('span'); c.className = 'cd'; el.textContent = ''; el.appendChild(c); }
      c.textContent = '';
      for (var i = 0; i < t.length; i++) {
        var d = document.createElement('span');
        d.textContent = t[i];
        if (!calm && old && old.length === t.length && old[i] !== t[i]) d.className = 'roll';
        c.appendChild(d);
      }
    });
    old = t;
  }
  paint();
  setInterval(function () { s = s > 0 ? s - 1 : 299; paint(); }, 1000);
})();

// Galerie „So sieht die App aus“ (0.26.2): Pfeile, Punkte, mit der Maus ziehen. Am Handy wischt man wie gewohnt.
(function () {
  var g = document.querySelector('.gallery');
  if (!g) return;
  var sec = g.closest('.gallery-sec'), wrap = g.parentNode;
  var prev = wrap.querySelector('.g-nav.prev'), next = wrap.querySelector('.g-nav.next');
  var dots = sec.querySelector('.g-dots'), hint = sec.querySelector('.g-hint');
  var figs = Array.prototype.slice.call(g.querySelectorAll('figure'));
  var calm = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  var beh = calm ? 'auto' : 'smooth';
  function step() { return figs.length > 1 ? figs[1].offsetLeft - figs[0].offsetLeft : g.clientWidth; }
  function go(dir) { g.scrollBy({ left: dir * step(), behavior: beh }); }
  function max() { return Math.max(1, g.scrollWidth - g.clientWidth); }
  // Punkt nach Fortschritt: ganz links der erste, ganz rechts der letzte
  function current() { return Math.round(Math.min(1, g.scrollLeft / max()) * (figs.length - 1)); }
  function nearest() {
    var mid = g.scrollLeft + g.clientWidth / 2, best = 0, d = Infinity;
    figs.forEach(function (f, i) { var x = Math.abs(f.offsetLeft + f.offsetWidth / 2 - mid); if (x < d) { d = x; best = i; } });
    return figs[best];
  }
  figs.forEach(function (f, i) {
    var b = document.createElement('button');
    b.type = 'button';
    b.setAttribute('aria-label', (f.querySelector('figcaption') || {}).textContent || String(i + 1));
    b.addEventListener('click', function () { g.scrollTo({ left: max() * i / Math.max(1, figs.length - 1), behavior: beh }); });
    dots.appendChild(b);
  });
  function update() {
    var over = g.scrollWidth > g.clientWidth + 4;
    prev.hidden = next.hidden = dots.hidden = hint.hidden = !over;
    g.classList.toggle('can-drag', over);
    prev.disabled = g.scrollLeft < 8;
    next.disabled = g.scrollLeft + g.clientWidth > g.scrollWidth - 8;
    var c = current();
    Array.prototype.forEach.call(dots.children, function (b, i) { if (i === c) b.setAttribute('aria-current', 'true'); else b.removeAttribute('aria-current'); });
  }
  prev.addEventListener('click', function () { go(-1); });
  next.addEventListener('click', function () { go(1); });
  g.addEventListener('keydown', function (e) {
    if (e.key === 'ArrowRight') { e.preventDefault(); go(1); }
    if (e.key === 'ArrowLeft') { e.preventDefault(); go(-1); }
  });
  var tick = 0;
  g.addEventListener('scroll', function () { if (!tick) { tick = requestAnimationFrame(function () { tick = 0; update(); }); } }, { passive: true });
  window.addEventListener('resize', update);
  window.addEventListener('load', update);
  // Mit der Maus ziehen (Finger und Stift scrollen ohnehin selbst)
  var down = null, moved = false;
  g.addEventListener('pointerdown', function (e) {
    if (e.pointerType !== 'mouse' || e.button !== 0 || !g.classList.contains('can-drag')) return;
    down = { x: e.clientX, left: g.scrollLeft }; moved = false;
  });
  window.addEventListener('pointermove', function (e) {
    if (!down) return;
    var dx = e.clientX - down.x;
    if (!moved && Math.abs(dx) > 4) { moved = true; g.classList.add('drag'); }
    if (moved) g.scrollLeft = down.left - dx;
  });
  window.addEventListener('pointerup', function () {
    if (!down) return;
    down = null;
    if (moved) {
      var keep = g.scrollLeft;
      g.classList.remove('drag');
      g.scrollLeft = keep;
      var c = nearest();
      g.scrollTo({ left: c.offsetLeft - (g.clientWidth - c.offsetWidth) / 2, behavior: beh });
    }
  });
  g.addEventListener('click', function (e) { if (moved) { e.preventDefault(); e.stopPropagation(); moved = false; } }, true);
  update();
})();

// 0.28.2: App zum Ausprobieren im Hero. Wischen (Finger), ziehen (Maus), antippen = nächster Bildschirm,
// Pfeiltasten, Punkte. Blättert von selbst weiter, bis jemand selbst etwas tut (nicht bei „weniger Bewegung“).
(function () {
  var t = document.querySelector('.demo-track');
  if (!t) return;
  var ui = document.querySelector('.demo-ui'), dots = ui.querySelector('.demo-dots'), cap = ui.querySelector('.demo-cap');
  var imgs = Array.prototype.slice.call(t.querySelectorAll('img'));
  var calm = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  var beh = calm ? 'auto' : 'smooth', cur = -1, timer = null, touched = false;
  function idx() { return Math.max(0, Math.min(imgs.length - 1, Math.round(t.scrollLeft / Math.max(1, t.clientWidth)))); }
  function go(i, user) {
    if (user) stop();
    i = (i + imgs.length) % imgs.length;
    t.scrollTo({ left: i * t.clientWidth, behavior: beh });
  }
  function paint() {
    var i = idx();
    if (i === cur) return;
    cur = i;
    Array.prototype.forEach.call(dots.children, function (b, k) { if (k === i) b.setAttribute('aria-current', 'true'); else b.removeAttribute('aria-current'); });
    cap.textContent = imgs[i].getAttribute('data-cap') || '';
  }
  imgs.forEach(function (im, k) {
    var b = document.createElement('button');
    b.type = 'button';
    b.setAttribute('aria-label', (k + 1) + ' / ' + imgs.length + ': ' + (im.getAttribute('data-cap') || ''));
    b.addEventListener('click', function () { go(k, true); });
    dots.appendChild(b);
  });
  function stop() { touched = true; if (timer) { clearInterval(timer); timer = null; } }
  function start() { if (calm || touched || timer) return; timer = setInterval(function () { go(idx() + 1); }, 4200); }
  var tick = 0;
  t.addEventListener('scroll', function () { if (!tick) tick = requestAnimationFrame(function () { tick = 0; paint(); }); }, { passive: true });
  t.addEventListener('touchstart', stop, { passive: true });
  t.addEventListener('keydown', function (e) {
    if (e.key === 'ArrowRight') { e.preventDefault(); go(idx() + 1, true); }
    if (e.key === 'ArrowLeft') { e.preventDefault(); go(idx() - 1, true); }
  });
  // Maus: ziehen blättert, kurzer Klick = nächster Bildschirm
  var down = null, moved = false;
  t.addEventListener('pointerdown', function (e) {
    if (e.pointerType !== 'mouse' || e.button !== 0) return;
    down = { x: e.clientX, left: t.scrollLeft }; moved = false;
  });
  window.addEventListener('pointermove', function (e) {
    if (!down) return;
    var dx = e.clientX - down.x;
    if (!moved && Math.abs(dx) > 5) { moved = true; t.classList.add('drag'); stop(); }
    if (moved) t.scrollLeft = down.left - dx;
  });
  window.addEventListener('pointerup', function (e) {
    if (!down) return;
    var dx = e.clientX - down.x; down = null;
    if (moved) {
      var keep = t.scrollLeft; t.classList.remove('drag'); t.scrollLeft = keep;
      var i = Math.round(keep / t.clientWidth);
      if (Math.abs(dx) > 40 && i === Math.round((keep + dx) / t.clientWidth)) i += dx < 0 ? 1 : -1;
      go(Math.max(0, Math.min(imgs.length - 1, i)), true);
    }
  });
  t.addEventListener('click', function (e) {
    if (moved) { moved = false; return; }
    // Antippen: rechte Hälfte vor, linke Hälfte zurück
    var r = t.getBoundingClientRect();
    go(idx() + (e.clientX - r.left < r.width * 0.3 ? -1 : 1), true);
  });
  t.addEventListener('mouseenter', function () { if (timer) { clearInterval(timer); timer = null; } });
  t.addEventListener('mouseleave', start);
  window.addEventListener('resize', function () { t.scrollLeft = cur * t.clientWidth; });
  paint();
  if ('IntersectionObserver' in window) {
    new IntersectionObserver(function (en) { en.forEach(function (x) { if (x.isIntersecting) start(); else if (timer) { clearInterval(timer); timer = null; } }); }).observe(t);
  } else start();
})();

// Handy-Bilder: antippen öffnet die Großansicht (wischen, Pfeile, Esc). Mit der Maus neigen sie sich leicht.
(function () {
  var all = Array.prototype.slice.call(document.querySelectorAll('img[data-lb]'));
  if (!all.length || typeof HTMLDialogElement === 'undefined') return;
  var calm = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  var html = document.documentElement, en = html.lang === 'en';
  var d = document.createElement('dialog');
  d.className = 'lb';
  d.setAttribute('aria-label', en ? 'Enlarged image' : 'Großansicht');
  d.innerHTML = '<div class="lb-stage"><img class="lb-img" alt=""></div><p class="lb-cap"></p><p class="lb-count"></p>' +
    '<button class="lb-close" type="button">×</button><button class="lb-prev" type="button">‹</button><button class="lb-next" type="button">›</button>';
  document.body.appendChild(d);
  var img = d.querySelector('.lb-img'), cap = d.querySelector('.lb-cap'), cnt = d.querySelector('.lb-count');
  var bClose = d.querySelector('.lb-close'), bPrev = d.querySelector('.lb-prev'), bNext = d.querySelector('.lb-next');
  bClose.setAttribute('aria-label', en ? 'Close' : 'Schließen');
  bPrev.setAttribute('aria-label', en ? 'Previous image' : 'Vorheriges Bild');
  bNext.setAttribute('aria-label', en ? 'Next image' : 'Nächstes Bild');
  var group = [], at = 0;
  function caption(el) {
    var f = el.closest('figure'), c = f && f.querySelector('figcaption');
    if (c) return c.textContent;
    var card = el.closest('.news-card');
    var h = card && card.querySelector('h3');
    return h ? h.textContent : (el.getAttribute('alt') || '');
  }
  function show(i) {
    at = (i + group.length) % group.length;
    var el = group[at];
    img.classList.add('swap');
    setTimeout(function () {
      img.src = el.currentSrc || el.src; img.alt = el.alt || '';
      img.classList.remove('swap');
    }, calm ? 0 : 120);
    cap.textContent = caption(el);
    cnt.textContent = group.length > 1 ? (at + 1) + ' / ' + group.length : '';
    bPrev.hidden = bNext.hidden = group.length < 2;
  }
  function open(el) {
    var g = el.getAttribute('data-lb');
    // „Das ist neu“ und die Galerie: alle Bilder der Gruppe; sonst nur das eine
    group = all.filter(function (x) { return x.getAttribute('data-lb') === g; });
    show(group.indexOf(el));
    document.body.classList.add('lb-on');
    d.showModal();
  }
  d.addEventListener('close', function () { document.body.classList.remove('lb-on'); });
  bClose.addEventListener('click', function () { d.close(); });
  bPrev.addEventListener('click', function () { show(at - 1); });
  bNext.addEventListener('click', function () { show(at + 1); });
  d.addEventListener('click', function (e) { if (e.target === d || e.target.classList.contains('lb-stage')) d.close(); });
  d.addEventListener('keydown', function (e) {
    if (e.key === 'ArrowRight') { e.preventDefault(); show(at + 1); }
    if (e.key === 'ArrowLeft') { e.preventDefault(); show(at - 1); }
  });
  // Wischen in der Großansicht
  var sx = null;
  img.addEventListener('pointerdown', function (e) { sx = e.clientX; img.setPointerCapture(e.pointerId); });
  img.addEventListener('pointermove', function (e) { if (sx !== null && !calm) img.style.transform = 'translateX(' + (e.clientX - sx) * 0.6 + 'px)'; });
  img.addEventListener('pointerup', function (e) {
    if (sx === null) return;
    var dx = e.clientX - sx; sx = null; img.style.transform = '';
    if (Math.abs(dx) > 50 && group.length > 1) show(at + (dx < 0 ? 1 : -1));
  });
  img.addEventListener('pointercancel', function () { sx = null; img.style.transform = ''; });
  all.forEach(function (el) {
    el.setAttribute('tabindex', '0');
    el.setAttribute('role', 'button');
    el.addEventListener('click', function (e) {
      var gal = el.closest('.gallery');
      if (gal && gal.classList.contains('drag')) return;
      open(el);
    });
    el.addEventListener('keydown', function (e) { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); open(el); } });
    // Neigen mit der Maus (nur feiner Zeiger, nicht bei „weniger Bewegung“, nicht in der Galerie, die selbst anhebt)
    if (calm || el.closest('.gallery') || !(window.matchMedia && window.matchMedia('(hover: hover) and (pointer: fine)').matches)) return;
    var box = el.closest('.device') || el;
    box.classList.add('tilt');
    box.addEventListener('mousemove', function (e) {
      var r = box.getBoundingClientRect(), x = (e.clientX - r.left) / r.width - 0.5, y = (e.clientY - r.top) / r.height - 0.5;
      box.style.transform = 'perspective(900px) rotateY(' + (x * 10).toFixed(2) + 'deg) rotateX(' + (-y * 8).toFixed(2) + 'deg) translateY(-4px)';
    });
    box.addEventListener('mouseleave', function () { box.style.transform = ''; });
  });
})();
