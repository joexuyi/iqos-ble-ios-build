/* IQOS Replica — screen router + interactions.
   Ported from the shipped app's navigation shape (Home / Devices / Usage / More). */

(function () {
  'use strict';

  var TABS = [
    { id: 'home',   label: 'Home',    icon: 'bottom_navigation_icon_home.png' },
    { id: 'device', label: 'Devices', icon: 'bottom_navigation_icon_devices.png' },
    { id: 'usage',  label: 'Usage',   icon: 'bottom_navigation_icon_usage.png' },
    { id: 'more',   label: 'More',    icon: 'bottom_navigation_icon_more.png' }
  ];

  var TAB_SCREENS = ['home', 'device', 'usage', 'more'];
  var stack = [];
  var current = null;
  var authed = false;

  if (location.search.indexOf('phone') >= 0) {
    document.documentElement.classList.add('phone');
  }

  function $(id) { return document.getElementById(id); }
  function all(sel) { return Array.prototype.slice.call(document.querySelectorAll(sel)); }

  /* ---------- tab bar ---------- */
  function buildTabs() {
    all('[data-tabs]').forEach(function (bar) {
      if (bar.dataset.built) return;
      bar.dataset.built = '1';
      TABS.forEach(function (t) {
        var b = document.createElement('button');
        b.className = 'tab';
        b.dataset.tab = t.id;
        b.innerHTML = '<img src="assets/img/' + t.icon + '" alt=""><span class="t">' +
          t.label.toUpperCase() + '</span>';
        b.addEventListener('click', function () { go(t.id); });
        bar.appendChild(b);
      });
    });
  }

  function syncTabs(id) {
    all('.tab').forEach(function (b) {
      b.classList.toggle('on', b.dataset.tab === id);
    });
  }

  /* ---------- router ---------- */
  function show(id, push) {
    if (push !== false && current && current !== id) stack.push(current);
    var el = $('s-' + id);
    if (!el) return;
    all('.screen').forEach(function (s) { s.classList.remove('on', 'fade'); });
    el.classList.add('on');
    void el.offsetWidth;
    el.classList.add('fade');
    current = id;
    if (TAB_SCREENS.indexOf(id) >= 0) syncTabs(id);
  }

  function go(id, push) {
    try { history.replaceState(null, '', '#' + id); } catch (e) {}
    if (!authed && ['home', 'device', 'usage', 'more'].indexOf(id) >= 0) {
      show('login');
      return;
    }
    show(id, push);
  }

  function back() {
    var prev = stack.pop();
    show(prev || 'home', false);
  }

  /* ---------- boot ---------- */
  function boot() {
    buildTabs();

    var hash = (location.hash || '').replace('#', '');
    if (hash && $('s-' + hash)) {
      authed = TAB_SCREENS.indexOf(hash) >= 0;
      show(hash, false);
    } else {
      show('splash', false);
      setTimeout(function () { show('language', false); }, 1150);
    }

    document.addEventListener('click', function (ev) {
      var g = ev.target.closest('[data-go]');
      if (g) { go(g.dataset.go); return; }
      var bk = ev.target.closest('[data-back]');
      if (bk) { back(); return; }
      var sh = ev.target.closest('[data-sheet]');
      if (sh) { openSheet(sh.dataset.sheet); return; }
    });

    /* age gate */
    $('ageNext').addEventListener('click', function () {
      var v = $('birthYear').value.trim();
      var y = parseInt(v, 10);
      var nowY = new Date().getFullYear();
      var ok = /^\d{4}$/.test(v) && y >= 1900 && y <= nowY && (nowY - y) >= 18;
      $('ageErr').classList.toggle('on', !ok);
      if (ok) go('welcome');
    });
    $('birthYear').addEventListener('input', function () {
      this.value = this.value.replace(/\D/g, '');
    });

    /* login */
    $('loginBtn').addEventListener('click', function () {
      var e = $('email').value.trim();
      var p = $('password').value;
      var ok = /.+@.+\..+/.test(e) && p.length >= 4;
      $('loginErr').classList.toggle('on', !ok);
      if (!ok) return;
      authed = true;
      stack = [];
      show('home', false);
    });
    $('forgotBtn').addEventListener('click', function () {
      alert('A reset link will be sent to your email.');
    });
    $('logoutBtn').addEventListener('click', function () {
      authed = false;
      stack = [];
      show('login', false);
    });

    /* hero carousel dots */
    var car = $('heroCarousel');
    if (car) {
      car.addEventListener('scroll', function () {
        var i = Math.round(car.scrollLeft / car.clientWidth);
        var dots = $('heroDots').children;
        for (var k = 0; k < dots.length; k++) dots[k].classList.toggle('on', k === i);
      });
    }

    renderChart();
    updRing();
  }

  /* ---------- usage chart ---------- */
  function renderChart() {
    var host = $('usageChart');
    if (!host) return;
    var days = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    var vals = [24, 31, 18, 42, 28, 39, 32];
    var max = Math.max.apply(null, vals);
    host.innerHTML = vals.map(function (v, i) {
      var h = Math.max(6, Math.round((v / max) * 150));
      return '<div class="col">' +
        '<div class="bar' + (i === 3 ? '' : ' dim') + '" style="height:' + h + 'px"></div>' +
        '<div class="day">' + days[i] + '</div></div>';
    }).join('');
  }

  function updRing() {
    var r = document.querySelector('.ring');
    if (r) r.style.setProperty('--pct', '82%');
  }

  /* ---------- sheet ---------- */
  var SHEETS = {
    clean: { t: 'Cleaning Mode', b: 'Use this mode periodically to clean your device.', ok: 'CLEAN' },
    rename: { t: 'Device name', b: 'Give your IQOS a name you recognise.', ok: 'SAVE' },
    vibration: { t: 'Smart Gestures', b: 'Control your device with simple taps and shakes.', ok: 'CONFIRM' },
    about: { t: 'About my device', b: 'IQOS ILUMA i ONE · firmware v1.07\nSerial TKBN3714YZMG5Z', ok: 'OK' }
  };

  function openSheet(k) {
    var s = SHEETS[k] || SHEETS.about;
    $('sheetTitle').textContent = s.t;
    $('sheetBody').textContent = s.b;
    $('sheetOk').textContent = s.ok;
    $('sheet').style.display = 'flex';
  }

  function closeSheet() { $('sheet').style.display = 'none'; }

  document.addEventListener('DOMContentLoaded', function () {
    boot();
    $('sheetCancel').addEventListener('click', closeSheet);
    $('sheetOk').addEventListener('click', function () {
      closeSheet();
      if ($('sheetTitle').textContent === 'Cleaning Mode') {
        setTimeout(function () { alert('Cleaning started. Please wait about 3 minutes.'); }, 120);
      }
    });
    $('sheet').addEventListener('click', function (e) {
      if (e.target === $('sheet')) closeSheet();
    });
  });

  window.__IQOS_UI = { go: go, show: show };
})();
