#!/usr/bin/env node
/* Pre-build gate: the web layer must be complete before a macOS runner is spent.
   Static checks only — no browser needed in CI. */

const fs = require('fs');
const path = require('path');

const ROOT = path.join(__dirname, '..');
const WWW = path.join(ROOT, 'IQOSReplica', 'www');

let failed = 0;
function check(name, cond, detail) {
  if (cond) {
    console.log('[PASS] ' + name + (detail ? '  ' + detail : ''));
  } else {
    console.log('[FAIL] ' + name + (detail ? '  ' + detail : ''));
    failed++;
  }
}

function read(rel) {
  const p = path.join(WWW, rel);
  return fs.existsSync(p) ? fs.readFileSync(p, 'utf8') : '';
}

/* 1. core files */
['index.html', 'style.css', 'app.js'].forEach(function (f) {
  check('file ' + f, fs.existsSync(path.join(WWW, f)));
});

/* 2. official fonts — the whole point of the visual match */
['IQOS-Bold.ttf', 'IQOS-Light.ttf', 'IQOS-Regular.ttf'].forEach(function (f) {
  const p = path.join(WWW, 'assets', 'fonts', f);
  check('font ' + f, fs.existsSync(p), fs.existsSync(p) ? fs.statSync(p).size + 'B' : '');
});

/* 3. brand assets referenced by the UI */
const imgs = ['logo.png', 'iqos_dark.png', 'icon_splash_logo.png',
  'cortez_default_image_t.png', 'cortez_holder_default_image_t.png',
  'cortez_charger_default_image_t.png',
  'bottom_navigation_icon_home.png', 'bottom_navigation_icon_devices.png',
  'bottom_navigation_icon_usage.png', 'bottom_navigation_icon_more.png'];
imgs.forEach(function (f) {
  check('asset ' + f, fs.existsSync(path.join(WWW, 'assets', 'img', f)));
});

/* 4. every screen the router can reach must exist in the HTML */
const html = read('index.html');
const screens = ['splash', 'language', 'age', 'welcome', 'home', 'device', 'usage', 'more'];
screens.forEach(function (s) {
  check('screen #s-' + s, html.indexOf('id="s-' + s + '"') >= 0);
});

/* 5. no dangling image references */
const refs = Array.from(html.matchAll(/assets\/img\/([\w.\-]+)/g)).map(function (m) { return m[1]; });
const uniq = Array.from(new Set(refs));
let missing = [];
uniq.forEach(function (f) {
  if (!fs.existsSync(path.join(WWW, 'assets', 'img', f))) missing.push(f);
});
check('all ' + uniq.length + ' image refs resolve', missing.length === 0, missing.join(','));
let fontRefs = Array.from(read('style.css').matchAll(/assets\/fonts\/([\w.\-]+)/g)).map(function (m) { return m[1]; });
let missingFonts = Array.from(new Set(fontRefs)).filter(function (f) {
  return !fs.existsSync(path.join(WWW, 'assets', 'fonts', f));
});
check('all font refs resolve', missingFonts.length === 0, missingFonts.join(','));

/* 6. brand palette actually present */
const css = read('style.css');
[['charcoal', '#34303D'], ['turquoise', '#01D3D2'], ['paper', '#FFFDFB']].forEach(function (pair) {
  check('token ' + pair[0], css.toUpperCase().indexOf(pair[1]) >= 0);
});

/* 7. router wiring */
const js = read('app.js');
const tabCount = (js.match(/id:\s*'(home|device|usage|more)'/g) || []).length;
check('four bottom tabs wired', tabCount === 4, tabCount + ' found');
check('router targets real ids', js.indexOf("$('s-' + id)") >= 0);
/* no account layer: the app opens straight into the tab shell */
check('no login gate', js.indexOf('authed') < 0 && js.indexOf("show('login')") < 0);
check('login screen removed', html.indexOf('id="s-login"') < 0);
check('welcome lands on home', html.indexOf('data-go="home"') >= 0);
check('no credential inputs', html.indexOf('type="password"') < 0 && html.indexOf('id="email"') < 0);

/* 8. the interface ships in Simplified Chinese */
check('html lang is zh-CN', html.indexOf('lang="zh-CN"') >= 0);
[['欢迎页按钮', '开始使用'],
 ['首页累计标签', '累计抽吸'],
 ['实时状态卡', '实时状态'],
 ['设备序列号', '序列号'],
 ['语言选择', '选择你的语言']].forEach(function (pair) {
  const flat = html.replace(/\s+/g, ' ');
  check('copy ' + pair[0], flat.indexOf(pair[1]) >= 0);
});

/* 9. every tab label must be Chinese, not the old English set */
['首页', '设备', '使用', '更多'].forEach(function (lbl) {
  check('tab label ' + lbl, js.indexOf("label: '" + lbl + "'") >= 0);
});

/* 10. no English UI copy left behind */
const leftovers = ['Log in', 'Get started', 'Cleaning Mode', 'Smart Gestures',
  'Device name', 'Average usage', 'Total this month', 'Serial number',
  'Forgot password', 'Keep me signed in', 'Log out', 'About the app'];
const stillThere = leftovers.filter(function (s) { return html.indexOf(s) >= 0 || js.indexOf(s) >= 0; });
check('no English UI strings remain', stillThere.length === 0, stillThere.join(','));

/* 11. every number must come from the device, not from the markup */
const fakeNumbers = ['214', '864', '1 250', '1250', '82%', '31 口', '14 口', '96<'];
const fakeLeft = fakeNumbers.filter(function (s) { return html.indexOf(s) >= 0; });
check('no hard-coded telemetry in markup', fakeLeft.length === 0, fakeLeft.join(','));
check('empty state uses em dash', html.indexOf('>—<') >= 0);

/* 12. native bridge is wired on both sides */
check('js exposes window.__IQOS', js.indexOf('window.__IQOS') >= 0);
check('js posts to iqos message handler',
  js.indexOf('messageHandlers') >= 0 && js.indexOf('messageHandlers.iqos') >= 0);
const swift = read('../Bluetooth.swift');
const shell = read('../App.swift');
check('swift adds iqos handler', shell.indexOf('name: "iqos"') >= 0);
check('swift attaches transport on load', shell.indexOf('IQOSBluetooth.shared.attach') >= 0);
check('swift uses recovered service uuid',
  swift.indexOf('daebb240-b041-11e4-9e45-0002a5d5c51b') >= 0);
check('swift uses recovered control char',
  swift.indexOf('e16c6e20-b041-11e4-a4c3-0002a5d5c51b') >= 0);
check('swift only sends read commands', swift.indexOf('net1: 0xC9, cmd: 0x10') < 0);
check('bluetooth usage description present',
  read('../Info.plist').indexOf('NSBluetoothAlwaysUsageDescription') >= 0);

console.log('');
if (failed) {
  console.log(failed + ' CHECK(S) FAILED');
  process.exit(1);
}
console.log('ALL CHECKS PASSED');
