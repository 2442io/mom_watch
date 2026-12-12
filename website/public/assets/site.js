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
