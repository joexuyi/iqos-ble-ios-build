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
const screens = ['splash', 'language', 'age', 'welcome', 'login', 'home', 'device', 'usage', 'more'];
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
check('login gate present', js.indexOf('authed') >= 0);

/* 8. copied strings must match the shipped copytext */
[['LOGIN_DESCRIPTION_TEXT', 'Log in to enjoy the best IQOS experience'],
 ['HOME_USAGE_P4_VALUE_DESCRIPTION_TEXT', 'Puffs'],
 ['USAGE_AVERAGE_TITLE_TEXT', 'Average usage']].forEach(function (pair) {
  const flat = html.replace(/\s+/g, ' ');
  check('copy ' + pair[0], flat.indexOf(pair[1]) >= 0);
});

console.log('');
if (failed) {
  console.log(failed + ' CHECK(S) FAILED');
  process.exit(1);
}
console.log('ALL CHECKS PASSED');
