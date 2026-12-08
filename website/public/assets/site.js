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
