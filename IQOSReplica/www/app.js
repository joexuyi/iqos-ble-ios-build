/* IQOS Replica — screen router + real device data binding.
 *
 * Nothing on screen is hard-coded: every number arrives from the native
 * CoreBluetooth layer through window.__IQOS.recv(). Until a frame arrives the
 * fields show "—" rather than a plausible-looking fake. */

(function () {
  'use strict';

  var TABS = [
    { id: 'home',   label: '首页', icon: 'bottom_navigation_icon_home.png' },
    { id: 'device', label: '设备', icon: 'bottom_navigation_icon_devices.png' },
    { id: 'usage',  label: '使用', icon: 'bottom_navigation_icon_usage.png' },
    { id: 'more',   label: '更多', icon: 'bottom_navigation_icon_more.png' }
  ];

  var TAB_SCREENS = ['home', 'device', 'usage', 'more'];
  var stack = [];
  var current = null;
  var lastState = null;
  var logs = [];

  if (location.search.indexOf('phone') >= 0) {
    document.documentElement.classList.add('phone');
  }

  function $(id) { return document.getElementById(id); }
  function all(sel) { return Array.prototype.slice.call(document.querySelectorAll(sel)); }

  /* ---------- native bridge ---------- */

  function native(cmd, extra) {
    var bridge = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.iqos;
    if (!bridge) return false;
    var payload = { cmd: cmd };
    if (extra) for (var k in extra) payload[k] = extra[k];
    try { bridge.postMessage(payload); return true; } catch (e) { return false; }
  }

  /* ---------- tab bar ---------- */

  function buildTabs() {
    all('[data-tabs]').forEach(function (bar) {
      if (bar.dataset.built) return;
      bar.dataset.built = '1';
      TABS.forEach(function (t) {
        var b = document.createElement('button');
        b.className = 'tab';
        b.dataset.tab = t.id;
        b.innerHTML = '<img src="assets/img/' + t.icon + '" alt=""><span class="t">' + t.label + '</span>';
        b.addEventListener('click', function () { go(t.id); });
        bar.appendChild(b);
      });
    });
  }

  function syncTabs(id) {
    all('.tab').forEach(function (b) { b.classList.toggle('on', b.dataset.tab === id); });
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

    /* connection actions */
    $('connBtn').addEventListener('click', onConnectTap);
    $('linkBtn').addEventListener('click', onConnectTap);
    $('devConnBtn').addEventListener('click', onConnectTap);
    $('usageRefresh').addEventListener('click', function () {
      if (lastState && lastState.phase === 'ready') native('refresh');
      else native('scan');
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

    renderChart(0);
    native('scan');
  }

  function onConnectTap() {
    if (lastState && (lastState.phase === 'ready' || lastState.phase === 'connected')) {
      native('refresh');
    } else if (lastState && lastState.phase === 'connecting') {
      native('disconnect');
    } else {
      native('scan');
    }
  }

  /* ---------- device state rendering ---------- */

  function txt(id, value) {
    var el = $(id);
    if (el) el.textContent = value;
  }

  /* Big counters read "尚未读取" until the device actually reports, so an empty
     screen never looks like a broken number. */
  function bigNum(id, unitId, value) {
    var el = $(id);
    var unit = $(unitId);
    var known = typeof value === 'number' && value >= 0;
    if (el) {
      el.textContent = known ? String(value) : '尚未读取';
      el.classList.toggle('empty', !known);
    }
    if (unit) unit.style.display = known ? '' : 'none';
  }

  function dash(v, suffix) {
    if (v === null || v === undefined || v < 0) return '—';
    return String(v) + (suffix || '');
  }

  function applyState(s) {
    lastState = s;
    var ready = s.phase === 'ready';
    var active = ready || s.phase === 'connected';

    /* connection bar */
    var dot = $('linkDot');
    if (dot) dot.className = 'dot ' + (ready ? 'ok' : (s.phase === 'scanning' || s.phase === 'connecting' ? 'wait' : 'off'));
    txt('linkText', s.name ? s.stateText + ' · ' + s.name : s.stateText);

    var btn = $('linkBtn');
    if (btn) {
      btn.textContent = ready ? '刷新' : (s.phase === 'connecting' ? '取消' : '连接');
      btn.disabled = s.phase === 'scanning';
    }
    var devBtn = $('devConnBtn');
    if (devBtn) {
      devBtn.textContent = ready ? '重新读取' : (s.phase === 'connecting' ? '断开' : '搜索并连接');
    }
    txt('devPhase', s.name && active ? s.name + ' · ' + s.stateText : s.stateText);

    /* battery */
    var hasBatt = typeof s.battery === 'number' && s.battery >= 0;
    var pill = $('battPill');
    if (pill) {
      pill.textContent = hasBatt ? s.battery + '%' : '';
      pill.style.display = hasBatt ? '' : 'none';
    }
    txt('battPct', hasBatt ? s.battery + '%' : '—');
    txt('battSub', hasBatt ? '设备已上报实时电量' : (active ? '设备未返回电量字段' : '等待设备上报'));
    var ring = $('battRing');
    if (ring) ring.style.setProperty('--pct', (hasBatt ? s.battery : 0) + '%');
    txt('uBatt', dash(s.battery, '%'));

    /* lifetime puff counter */
    var hasLife = typeof s.lifeTotal === 'number' && s.lifeTotal >= 0;
    bigNum('lifeTotal', 'lifeUnit', hasLife ? s.lifeTotal : -1);
    bigNum('lifeTotal2', 'lifeUnit2', hasLife ? s.lifeTotal : -1);

    var hint = hasLife
      ? '上次同步 ' + (s.syncedAt || '—') + ' · 已收 ' + s.rx + ' 帧'
      : (active ? '等待设备返回统计帧' : '连接设备后自动读取');
    txt('syncHint', hint);
    txt('syncHint2', hint);

    /* tiles */
    txt('tileDevSub', hasBatt ? 'ILUMA i ONE · ' + s.battery + '%' : (active ? 'ILUMA i ONE' : '未连接'));
    txt('tileUseSub', hasLife ? '累计 ' + s.lifeTotal + ' 口' : (active ? '等待上报' : '暂无数据'));
    txt('cleanSub', '设备未上报');

    /* device page rows */
    txt('rowDevName', s.name || 'IQOS ILUMA i ONE');
    if (s.name) txt('devName', s.name);
    txt('rowGesture', s.gesture === 1 ? '已开启' : (s.gesture === 0 ? '已关闭' : '—'));
    txt('rowClean', '—');
    txt('rowFirmware', s.firmware || '—');
    txt('serialVal', s.serial || '—');

    txt('uBright', dash(s.brightness));
    txt('uAuto', s.autoStart === 1 ? '已开启' : (s.autoStart === 0 ? '已关闭' : '—'));
    txt('uFlex', s.flexPuff === 1 ? '已开启' : (s.flexPuff === 0 ? '已关闭' : '—'));
    txt('uRx', s.rx ? s.rx + ' 帧（CRC 通过 ' + s.crcOk + '）' : '—');

    /* connection card on home */
    var card = $('connCard');
    if (card) {
      if (ready) {
        txt('connTitle', '已连接 ' + (s.name || 'IQOS'));
        txt('connBody', '数据每次刷新都会从设备重新读取。收到 ' + s.rx + ' 帧，CRC 通过 ' + s.crcOk + ' 帧。');
      } else if (s.phase === 'scanning') {
        txt('connTitle', '正在搜索附近的 IQOS');
        txt('connBody', '请确认设备已开机、蓝牙范围内，且没有连接官方 IQOS App。');
      } else {
        txt('connTitle', '连接你的 IQOS');
        txt('connBody', '打开手机蓝牙，把设备靠近手机，App 会自动连接并读取电量与抽吸数据。');
      }
    }

    renderChart(s.lifeTotal);
  }

  /* ---------- chart ---------- */

  function renderChart(total) {
    var host = $('usageChart');
    if (!host) return;
    var days = ['一', '二', '三', '四', '五', '六', '日'];
    var hasDaily = false;   // daily buckets need the 0x86 usage stream
    host.className = 'chart' + (hasDaily ? '' : ' empty');
    host.innerHTML = days.map(function (d) {
      return '<div class="col"><div class="bar dim" style="height:6px"></div><div class="day">' + d + '</div></div>';
    }).join('');
    var note = $('chartStatus');
    if (note) {
      note.textContent = (typeof total === 'number' && total >= 0)
        ? '每日明细待设备上报，当前仅显示累计值'
        : '设备暂未上报每日明细';
    }
  }

  /* ---------- scan results ---------- */

  function renderDevices(list) {
    var host = $('devList');
    if (!host) return;
    if (!list || !list.length) {
      host.innerHTML = '<div class="tiny" style="margin-top:12px;color:var(--grey)">附近没有发现可连接的设备</div>';
      return;
    }
    host.innerHTML = list.slice(0, 8).map(function (d) {
      return '<button class="devrow" data-conn="' + d.id + '">' +
        '<span class="dn">' + d.name + '</span>' +
        '<span class="dr">' + d.rssi + ' dBm</span></button>';
    }).join('');

    Array.prototype.forEach.call(host.querySelectorAll('[data-conn]'), function (b) {
      b.addEventListener('click', function () { native('connect', { id: b.dataset.conn }); });
    });
  }

  /* ---------- log ---------- */

  function appendLog(line) {
    logs.push(line);
    if (logs.length > 300) logs.shift();
    var box = $('logBox');
    if (box) {
      box.textContent = logs.slice(-120).join('\n');
      box.scrollTop = box.scrollHeight;
    }
  }

  /* ---------- bridge entry point (called by Swift) ---------- */

  window.__IQOS = {
    recv: function (m) {
      if (!m || !m.type) return;
      if (m.type === 'state') applyState(m.state);
      else if (m.type === 'devices') renderDevices(m.devices);
      else if (m.type === 'log') appendLog(m.line);
    }
  };

  document.addEventListener('DOMContentLoaded', function () {
    boot();
    $('sheetCancel').addEventListener('click', closeSheet);
    $('sheetOk').addEventListener('click', closeSheet);
    $('sheet').addEventListener('click', function (e) {
      if (e.target === $('sheet')) closeSheet();
    });
  });

  /* ---------- sheet ---------- */

  var SHEETS = {
    clean: { t: '清洁模式', b: '请按设备说明用清洁棒清理加热仓，清洁时请勿插入烟棒。' }
  };

  function openSheet(k) {
    var s = SHEETS[k] || SHEETS.clean;
    $('sheetTitle').textContent = s.t;
    $('sheetBody').textContent = s.b;
    $('sheet').style.display = 'flex';
  }

  function closeSheet() { $('sheet').style.display = 'none'; }

  window.__IQOS_UI = { go: go, show: show };
})();
