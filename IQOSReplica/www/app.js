/* IQOS Replica - iOS build
 *
 * Faithful port of the reverse-engineered Android kernel produced in this
 * project:
 *   ScpProtocol.java  -> scpDecode()          (2-byte net header + app frame)
 *   CmdSchema.java    -> decodeSchemaFrame()  (94 schemas, native parser offsets)
 *   UsbCapture.java   -> decodeUsbReport()    (14 real-device HID frames)
 *   DeviceState.java  -> applyFrame()         (live state summary)
 *
 * Nothing semantic is invented: field names are still R8-obfuscated in the
 * native library, so offsets and widths are printed as f@off:size only.
 */
(function () {
  "use strict";

  /* data.js stores rows as arrays to keep the bundle small; rehydrate here.
   * columns: dto, jni, cmdWord, parser, bind, respType, cmd, payloadLen, fields */
  var SCHEMAS = (window.SCHEMAS || []).map(function (r) {
    return {
      dto: r[0], jni: r[1], cmdWord: r[2], parser: r[3], bind: r[4],
      respType: r[5], cmd: r[6], len: r[7], fields: r[8]
    };
  });

  /* ================= byte helpers ================= */

  function parseHex(s) {
    var h = String(s || "").replace(/0[xX]/g, "").replace(/[^0-9A-Fa-f]/g, "");
    if (h.length % 2 !== 0) return null;
    var out = new Uint8Array(h.length / 2);
    for (var i = 0; i < out.length; i++) out[i] = parseInt(h.substr(i * 2, 2), 16);
    return out;
  }

  function hex(b) {
    var s = "";
    for (var i = 0; i < b.length; i++) s += (b[i] & 0xFF).toString(16).toUpperCase().padStart(2, "0");
    return s;
  }

  function hex4(n) {
    return (n & 0xFFFF).toString(16).toUpperCase().padStart(4, "0");
  }

  function crc8(b, off, len) {
    var c = 0;
    for (var i = off; i < off + len; i++) {
      c ^= b[i] & 0xFF;
      for (var k = 0; k < 8; k++) {
        c = (c & 0x80) ? ((c << 1) ^ 0x07) & 0xFF : (c << 1) & 0xFF;
      }
    }
    return c;
  }

  /* ================= SCP decode (ScpProtocol.decode) ================= */

  function tryDecode(f, skip) {
    var d = { crcOk: false, cmd: -1, flags: 0, eCode: 0, net0: 0, net1: 0, payload: new Uint8Array(0), error: null };
    if (!f || f.length < skip + 3) { d.error = "frame too short"; return d; }
    if (skip === 2) { d.net0 = f[0] & 0xFF; d.net1 = f[1] & 0xFF; }
    var h0 = f[skip] & 0xFF;
    var h1 = f[skip + 1] & 0xFF;
    d.cmd = (h0 & 0x03) | (h1 << 2);
    d.flags = h0 & 0xE0;
    d.eCode = (h0 >> 2) & 0x03;
    var n = f.length - skip - 3;
    d.payload = new Uint8Array(n);
    for (var i = 0; i < n; i++) d.payload[i] = f[skip + 2 + i];
    d.crcOk = crc8(f, skip, f.length - skip - 1) === (f[f.length - 1] & 0xFF);
    return d;
  }

  function scpDecode(f) {
    var d = tryDecode(f, 2);
    if (d.crcOk) return d;
    var alt = tryDecode(f, 0);
    return alt.crcOk ? alt : d;
  }

  /* ================= 94 schema table (CmdSchema) ================= */

  /* Encoder recovered from ScpProtocol.appFrame(): used only to build valid
   * sample frames for the chips, so no fake CRC ever reaches the decoder. */
  function padPayload(p) {
    var n = p ? p.length : 0;
    var target = n === 0 ? 0 : (n <= 4 ? 4 : (n <= 14 ? 14 : 24));
    var out = new Uint8Array(target);
    if (n) for (var i = 0; i < n; i++) out[i] = p[i];
    return out;
  }

  function encodeFrame(net0, net1, cmd, rawPayload, flags) {
    var p = padPayload(rawPayload);
    var e = p.length === 0 ? 0 : (p.length <= 4 ? 1 : (p.length <= 14 ? 2 : 3));
    var h0 = ((flags || 0) & 0xE0) | (e << 2) | (cmd & 0x03);
    var h1 = (cmd >> 2) & 0xFF;
    var body = new Uint8Array(2 + p.length);
    body[0] = h0;
    body[1] = h1;
    for (var i = 0; i < p.length; i++) body[2 + i] = p[i];
    var out = new Uint8Array(body.length + 2 + 1);
    out[0] = net0;
    out[1] = net1;
    out.set(body, 2);
    out[out.length - 1] = crc8(body, 0, body.length);
    return out;
  }

  var SAMPLES = {
    /* 0x84 expects a 12-byte payload (parser 0x15d20: u32 + 4 x u16), so the
     * demo frame carries 12 zero bytes to exercise real field decoding. */
    "0x84": function () {
      var p = [];
      for (var i = 0; i < 12; i++) p.push(0);
      return encodeFrame(0x00, 0xC0, 0x84, p, 0);
    },
    "0x83": function () { return encodeFrame(0x00, 0xC0, 0x83, [0x2A], 0); },
    "0x8E": function () { return encodeFrame(0x00, 0xC0, 0x8E, [0x32], 0); },
    "0x8C": function () { return encodeFrame(0x00, 0xC0, 0x8C, [0x03], 0); }
  };

  function byCmd(cmd) {
    return SCHEMAS.filter(function (e) { return e.cmd === cmd; });
  }

  function decodeEntryPayload(e, p) {
    if (!e.fields || !e.fields.length) return "    no fields (header-only / unresolved)";
    var parts = [];
    for (var i = 0; i < e.fields.length; i++) {
      var off = e.fields[i][0], size = e.fields[i][1];
      var label = "f@" + off + ":" + size + "=";
      if (off + size > p.length) { parts.push(label + "<short>"); continue; }
      var v = 0;
      for (var k = 0; k < size; k++) v += (p[off + k] & 0xFF) * Math.pow(2, 8 * k);
      parts.push(label + v);
    }
    var s = parts.join(" ");
    if (p.length > e.len) {
      var tail = [];
      for (var j = e.len; j < p.length; j++) tail.push(hex([p[j]]));
      s += "  tail=" + tail.join("");
    }
    return s;
  }

  function decodeSchemaFrame(f) {
    var d = scpDecode(f);
    if (d.error) return d.error;
    var head = "cmd 0x" + hex4(d.cmd)
      + "  E" + d.eCode
      + "  payload " + d.payload.length + "B"
      + "  net " + hex([d.net0, d.net1])
      + "  CRC " + (d.crcOk ? "OK" : "BAD");
    if (!d.crcOk) return head + "\nCRC mismatch — schema not applied";

    var hits = byCmd(d.cmd);
    if (!hits.length) {
      return head + "\nraw " + hex(d.payload) + "\nno schema entry for this command";
    }

    var out = head + "\n" + hits.length + " schema candidate(s):\n";
    for (var i = 0; i < hits.length; i++) {
      var e = hits[i];
      var exact = e.len === d.payload.length;
      out += (exact ? "[LEN OK ] " : "[LEN DIFF] ")
        + e.dto + "  parser " + e.parser + "  " + e.respType + "\n"
        + "           cmd_word " + (e.cmdWord || "-")
        + "  expect " + e.len + "B  " + e.bind + "\n"
        + "           " + decodeEntryPayload(e, d.payload) + "\n";
    }
    return out;
  }

  function schemaStats() {
    var payload = 0, header = 0, unknown = 0, known = 0, distinct = 0;
    var seen = {};
    for (var i = 0; i < SCHEMAS.length; i++) {
      var e = SCHEMAS[i];
      if (e.respType === "payload") payload++;
      else if (e.respType === "header-only") header++;
      else unknown++;
      if (e.cmd >= 0) {
        known++;
        if (!seen[e.cmd]) { seen[e.cmd] = 1; distinct++; }
      }
    }
    return SCHEMAS.length + " schemas  " + distinct + " distinct commands\n"
      + "  " + payload + " payload / " + header + " header-only / " + unknown + " unresolved\n"
      + "  " + known + " with a recovered command word";
  }

  function schemaSelfTest() {
    var ok = SCHEMAS.length === 94 && schemaStats().indexOf("21 payload / 64 header-only / 9 unresolved") >= 0;
    return (ok ? "[PASS] " : "[FAIL] ") + "94-schema table loaded";
  }

  /* ================= live state (DeviceState.apply) ================= */

  var state = {
    battery: -1, brightness: -1, puffs: -1, lifeTotal: -1,
    flexPuff: false, locked: false,
    rx: 0, crc: 0, lastRx: "", lastDecode: "—", rawBattery: "—", rawLife: "—"
  };

  function u32(p, off) {
    if (p.length < off + 4) return 0;
    return (p[off] & 0xFF) + (p[off + 1] & 0xFF) * 256
      + (p[off + 2] & 0xFF) * 65536 + (p[off + 3] & 0xFF) * 16777216;
  }

  function u16(p, off) {
    if (p.length < off + 2) return 0;
    return (p[off] & 0xFF) | ((p[off + 1] & 0xFF) << 8);
  }

  function applyFrame(f) {
    state.rx++;
    state.lastRx = hex(f);
    if (!f || f.length < 3) { state.lastDecode = "short frame"; return state.lastDecode; }
    var d = scpDecode(f);
    if (!d.crcOk) { state.lastDecode = "crc mismatch"; return state.lastDecode; }
    state.crc++;
    var p = d.payload;

    if (d.cmd === 0x83) {
      if (p.length < 3) { state.lastDecode = "0x83 short"; return state.lastDecode; }
      var v = u16(p, 0);
      state.rawBattery = hex(p);
      state.battery = (p[0] & 0xFF) <= 100 ? (p[0] & 0xFF) : (v <= 100 ? v : state.battery);
      state.lastDecode = "0x83 battery u16=" + v + " (" + (p[0] & 0xFF) + "/" + (p[1] & 0xFF) + ")"
        + "  st=" + ((p[2] >> 7) & 1) + ":" + (p[2] & 0x7F)
        + (p.length >= 6 ? "  tail=" + hex(p.slice(3, 6)) : "")
        + "  raw=" + state.rawBattery;
      return state.lastDecode;
    }
    if (d.cmd === 0x84) {
      if (p.length < 12) { state.lastDecode = "0x84 short (" + p.length + "B)"; return state.lastDecode; }
      state.lifeTotal = u32(p, 0);
      state.rawLife = hex(p);
      if (p.length >= 14 && state.battery < 0) {
        var cand = p[12] & 0xFF;
        if (cand <= 100) state.battery = cand;
      }
      state.lastDecode = "0x84 life total=" + state.lifeTotal
        + " [" + u16(p, 4) + "," + u16(p, 6) + "," + u16(p, 8) + "," + u16(p, 10) + "]";
      return state.lastDecode;
    }
    if (d.cmd === 0x87 || d.cmd === 0x8E) {
      if (!p.length) { state.lastDecode = "brightness ack, no payload"; return state.lastDecode; }
      var b = p[0] & 0xFF;
      if (b <= 100) { state.brightness = b; state.lastDecode = "brightness " + b; }
      else state.lastDecode = "brightness raw " + hex(p);
      return state.lastDecode;
    }
    if (d.cmd === 0x8C) { state.lastDecode = "0x8C haptic (" + p.length + "B) " + hex(p); return state.lastDecode; }
    if (d.cmd === 0x8A) {
      if (p.length >= 4) {
        state.locked = (p[0] & 0xFF) !== 0;
        state.lastDecode = "0x8A door=" + (p[0] & 0xFF) + " alarm=" + (p[1] & 0xFF) + " " + hex(p);
      } else state.lastDecode = "0x8A ack " + hex(p);
      return state.lastDecode;
    }
    if (d.cmd === 0x89) {
      if (p.length >= 2 && (p[0] & 0xFF) === 0x03) {
        state.flexPuff = (p[1] & 0xFF) !== 0;
        if (p.length >= 3 && (p[2] & 0xFF) <= 100) state.puffs = p[2] & 0xFF;
        state.lastDecode = "flexpuff " + (state.flexPuff ? "ON" : "OFF");
        return state.lastDecode;
      }
      state.lastDecode = "0x89 ack " + hex(p);
      return state.lastDecode;
    }
    state.lastDecode = "cmd 0x" + hex4(d.cmd) + " E" + d.eCode + " " + hex(p);
    return state.lastDecode;
  }

  /* ================= USB HID capture (UsbCapture) ================= */

  var USB = {
    device: "IQOS ILUMA i ONE",
    vidpid: "VID 2759 / PID 0003",
    serial: "TKBN3714YZMG5Z",
    labels: [
      "charger device clock", "charger codentify", "charger serial", "charger status/version",
      "holder device clock", "holder codentify", "holder serial", "holder battery",
      "holder lifetime exp", "holder status/wake", "holder battery voltage", "holder cleanings",
      "charger energy", "charger recharges"
    ],
    requests: [
      "04C0000107", "04C0000309", "04C0010015", "04C0030524",
      "04C9000107", "04C9000309", "04C9010015", "04C90124E9",
      "04C90221CD", "04C9030524", "04C90320DF", "04C90024FC",
      "04C00021E7", "04C00121F2"
    ],
    hints: [
      "reg 01 device clock u32 s (epoch 2010-01-01)", "reg 03 Codentify ASCII",
      "reg 00 serial", "reg 05 status/version block", "reg 01 device clock u32 s",
      "reg 03 Codentify ASCII", "reg 00 serial", "reg 24 battery",
      "reg 21 lifetime experiences / energy", "reg 05 status/version (wake)",
      "reg 20 battery voltage mV", "reg 24 cleanings",
      "reg 21 charger energy delivered", "reg 21 charger recharge cycles"
    ],
    frames: [
      "3F08C084017D4BD91FD61E0200001466060000C922000003004FD07D1F000000000000000000005A129C7800000000000000CD6D1802181F22000003003C4A7D",
      "3F12C08803544B424E33373134595A4D47355A0A22000003004FD07D1F000000000000000000005A129C7800000000000000CD6D1802181F22000003003C4A7D",
      "3F12C08900340068000200073F4100000000002922000003004FD07D1F000000000000000000005A129C7800000000000000CD6D1802181F22000003003C4A7D",
      "3F1CC08F05000008800008E00008F00308F00308700708000000000000EA0000000000000000005A129C7800000000000000CD6D1802181F22000003003C4A7D",
      "3F08088401354BD91FFD08E00008F00308F00308700708000000000000EA0000000000000000005A129C7800000000000000CD6D1802181F22000003003C4A7D",
      "3F12088803544B424E33373134595A4D47355A0A700708000000000000EA0000000000000000005A129C7800000000000000CD6D1802181F22000003003C4A7D",
      "3F12088900290067000200BE4B41000300000071700708000000000000EA0000000000000000005A129C7800000000000000CD6D1802181F22000003003C4A7D",
      "3F0808A524020000009D00BE4B41000300000071700708000000000000EA0000000000000000005A129C7800000000000000CD6D1802181F22000003003C4A7D",
      "3F1C088E21A01C0000A01CDC304700016401000F0000000000000000006F0000000000000000005A129C7800000000000000CD6D1802181F22000003003C4A7D",
      "3F1C088F05000008600008900008000408000000000000000000000000170000000000000000005A129C7800000000000000CD6D1802181F22000003003C4A7D",
      "3F08088720810901005F08900008000408000000000000000000000000170000000000000000005A129C7800000000000000CD6D1802181F22000003003C4A7D",
      "3F0808A42402000000B408900008000408000000000000000000000000170000000000000000005A129C7800000000000000CD6D1802181F22000003003C4A7D",
      "3F08C08421ED0500001408900008000408000000000000000000000000170000000000000000005A129C7800000000000000CD6D1802181F22000003003C4A7D",
      "3F08C0A521020000007008900008000408000000000000000000000000170000000000000000005A129C7800000000000000CD6D1802181F22000003003C4A7D"
    ]
  };

  function crcFrame(report) {
    if (!report || report.length < 6) return null;
    if ((report[0] & 0xFF) !== 0x3F) return null;
    var len = report[1] & 0xFF;
    if (len < 4 || len > 62 || report.length < 2 + len) return null;
    return report.slice(1, 2 + len);
  }

  function channelName(c) {
    if (c === 0xC0) return "charger";
    if (c === 0xC9) return "holder";
    if (c === 0x08) return "holder/alias";
    if (c === 0xD2) return "session";
    return "0x" + c.toString(16).toUpperCase().padStart(2, "0");
  }

  function decodeUsbReport(report) {
    var f = crcFrame(report);
    if (!f) return "invalid USB HID report (need 3F rr ... at least 6 bytes)";
    var len = f[0] & 0xFF;
    var ch = f[1] & 0xFF;
    var op = f[2] & 0xFF;
    var data = f.slice(3, len + 1);
    var want = crc8(f, 2, len - 2) & 0xFF;
    var got = f[len] & 0xFF;

    var out = "usb ch=" + channelName(ch)
      + " op=0x" + op.toString(16).toUpperCase().padStart(2, "0")
      + " len=" + len
      + " crc=" + got.toString(16).toUpperCase().padStart(2, "0") + "/" + want.toString(16).toUpperCase().padStart(2, "0")
      + (got === want ? " [PASS]" : " [FAIL]") + "\n";

    var reg = data.length ? (data[0] & 0xFF) : -1;
    out += "  reg=0x" + (reg < 0 ? "--" : reg.toString(16).toUpperCase().padStart(2, "0"))
      + " data=" + hex(data) + "\n";

    if (reg === 0x03 && data.length > 4) {
      var ascii = "";
      for (var i = 1; i < data.length; i++) {
        var c = data[i] & 0xFF;
        if (c >= 32 && c < 127) ascii += String.fromCharCode(c);
        else if (c !== 0) ascii += ".";
      }
      if (ascii.length) out += '  codentify="' + ascii + '"\n';
    }
    if (data.length >= 5) {
      var v1 = u32(data, 1);
      out += "  u32@1=" + v1 + " (0x" + v1.toString(16).toUpperCase() + ")\n";
    }
    if (data.length >= 9) {
      var v5 = u32(data, 5);
      out += "  u32@5=" + v5 + " (0x" + v5.toString(16).toUpperCase() + ")\n";
    }
    return out;
  }

  function goldenRows() {
    var rows = [], pass = 0;
    for (var i = 0; i < USB.frames.length; i++) {
      var f = crcFrame(parseHex(USB.frames[i]));
      var ok = false;
      if (f) {
        var len = f[0] & 0xFF;
        ok = (crc8(f, 2, len - 2) & 0xFF) === (f[len] & 0xFF);
      }
      if (ok) pass++;
      rows.push({ ok: ok, label: USB.labels[i], req: USB.requests[i], hint: USB.hints[i], index: i });
    }
    return { rows: rows, pass: pass, total: USB.frames.length };
  }

  /* ================= UI ================= */

  var pageEl = document.getElementById("page");
  var current = "home";

  function esc(s) {
    return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
  }

  function renderHome() {
    var g = goldenRows();
    pageEl.innerHTML =
      '<div class="card">'
      + '<h2>REAL HARDWARE</h2>'
      + '<div class="dev-name">' + USB.device + "</div>"
      + '<div class="meta">' + USB.vidpid + "<br>serial " + USB.serial
      + "<br>USB HID · report 0x3F · 64 B<br>captured 2026-12-07</div>"
      + "</div>"
      + '<div class="grid">'
      + '<div class="stat"><div class="n">' + SCHEMAS.length + '</div><div class="k">RESPONSE SCHEMAS</div></div>'
      + '<div class="stat"><div class="n">19</div><div class="k">DISTINCT COMMANDS</div></div>'
      + '<div class="stat"><div class="n">' + g.total + '</div><div class="k">REAL-DEVICE FRAMES</div></div>'
      + '<div class="stat"><div class="n">' + g.pass + "/" + g.total + '</div><div class="k">CRC-8 VERIFIED</div></div>'
      + "</div>"
      + '<div class="card"><h2>PACKAGED IN THIS BUILD</h2>'
      + '<div class="row"><div class="body">SCP 解码内核<br><span class="mono">2-byte net header + app frame, CRC-8 poly 0x07</span></div></div>'
      + '<div class="row"><div class="body">94 条响应 schema<br><span class="mono">libiqos-core-multiplatform.so 5.77.10 · parser 偏移 + 宽度</span></div></div>'
      + '<div class="row"><div class="body">USB HID 真机帧<br><span class="mono">ILUMA i ONE · 14 帧 · 逐帧 CRC 校验</span></div></div>'
      + '<div class="row"><div class="body">GOLDEN 自检<br><span class="mono">离线回归，不依赖任何传输层</span></div></div>'
      + "</div>"
      + '<div class="card"><h2>TRANSPORT STATUS</h2>'
      + '<div class="hint">iOS 沙盒无法访问 USB HID，本机也不做 BLE 连接。'
      + '本包是<b>解码内核</b>：把真机抓到的帧贴进 DIAG 即可按 94 条 schema 解码，'
      + '或用内置 14 帧做回归。</div>'
      + '<div class="btns"><button class="act primary" data-goto="diag">OPEN DECODER</button></div>'
      + "</div>";
  }

  function renderDiag() {
    var g = goldenRows();
    var list = "";
    for (var i = 0; i < g.rows.length; i++) {
      var r = g.rows[i];
      list += '<div class="row" data-usb="' + r.index + '">'
        + '<div class="idx">' + String(r.index + 1).padStart(2, "0") + "</div>"
        + '<div class="body">' + esc(r.label)
        + '<div class="mono">req ' + r.req + " · " + esc(r.hint) + "</div></div>"
        + '<div class="badge' + (r.ok ? "" : " bad") + '">' + (r.ok ? "PASS" : "FAIL") + "</div>"
        + "</div>";
    }

    pageEl.innerHTML =
      '<div class="card">'
      + '<h2>SCP SCHEMA DECODER</h2>'
      + '<div class="meta" style="margin-bottom:10px">'
      + esc(schemaStats()).replace(/\n/g, "<br>") + "</div>"
      + '<textarea id="scpIn" placeholder="00C084...  （整帧：2B 网络头 + 应用帧 + CRC）"></textarea>'
      + '<div class="btns">'
      + '<button class="act primary" data-do="scp-decode">DECODE</button>'
      + '<button class="act" data-do="scp-last">LAST RX</button>'
      + '<button class="act" data-do="scp-replay">REPLAY</button>'
      + "</div>"
      + '<div class="chips">'
      + '<button class="chip" data-sample="0x84">0x84 life</button>'
      + '<button class="chip" data-sample="0x83">0x83 battery</button>'
      + '<button class="chip" data-sample="0x8E">0x8E intensity</button>'
      + '<button class="chip" data-sample="0x8C">0x8C haptic</button>'
      + "</div>"
      + '<pre class="out" id="scpOut"></pre>'
      + '<div class="label">LIVE RX (auto)</div>'
      + '<pre class="out live" id="liveOut">' + esc(liveText()) + "</pre>"
      + "</div>"

      + '<div class="card">'
      + '<h2>REAL DEVICE (USB HID)</h2>'
      + '<div class="meta">' + USB.device + " · " + USB.vidpid + "<br>serial " + USB.serial
      + " · " + g.total + " real-device frames · CRC " + g.pass + "/" + g.total + "</div>"
      + '<div class="label">GOLDEN FRAMES</div>'
      + '<div id="goldenList">' + list + "</div>"
      + '<textarea id="usbIn" style="min-height:56px;margin-top:10px" placeholder="3F08C084...  （贴 64B HID report）"></textarea>'
      + '<div class="btns">'
      + '<button class="act primary" data-do="usb-decode">DECODE USB</button>'
      + '<button class="act" data-do="usb-golden">GOLDEN</button>'
      + "</div>"
      + '<pre class="out" id="usbOut"></pre>'
      + "</div>";
  }

  function renderNotes() {
    pageEl.innerHTML =
      '<div class="card"><h2>EVIDENCE CHAIN</h2>'
      + '<ul class="plain">'
      + '<li>Schema 来自 libiqos-core-multiplatform.so（IQOS Connect 5.77.10），DTO 名、parser 地址、字段偏移与宽度均从原生代码恢复。</li>'
      + '<li>cmd_word 归一化：0x830000 与 0x000083 都落到 cmd 0x83。</li>'
      + '<li>SCP 帧：[h0][h1][payload][crc8]，h0 含 E 档位（0/4/14/24B）与 cmd 低 2 位。</li>'
      + '<li>USB 帧：[len][ch][op][data][crc8]，ch 0xC0 充电器 / 0xC9 烟杆 / 0xD2 会话，明文无加密。</li>'
      + '<li>14 帧真机数据经 CRC-8 逐帧验证，Python 与 App 两侧结果一致。</li>'
      + "</ul></div>"
      + '<div class="card"><h2>NOT INVENTED</h2>'
      + '<div class="hint">字段名在原生库里被 R8 混淆成 b/c/d/e，未恢复。'
      + '界面只显示 <b>f@偏移:宽度</b> 与小端无符号值，不编造语义名。</div></div>'
      + '<div class="card"><h2>LIMITS</h2>'
      + '<div class="hint">iOS 无法访问 USB HID，也无法让 IQOS 进入 BLE 广播，'
      + '所以本包不含实时采集。实时采集在 Windows 侧完成（iqos_hid_probe.py），'
      + '抓到的帧可直接在这里解码。</div></div>'
      + '<div class="card"><h2>BUILD</h2>'
      + '<div class="mono">GitHub Actions · macos-15 · xcodebuild · unsigned IPA<br>'
      + 'Sideloadly / 爱思助手 + Apple ID 自签，7 天有效</div></div>';
  }

  function liveText() {
    return "rx " + state.rx + " · crc ok " + state.crc + "\n"
      + "battery " + (state.battery < 0 ? "--" : state.battery)
      + "  brightness " + (state.brightness < 0 ? "--" : state.brightness)
      + "  puffs " + (state.puffs < 0 ? "--" : state.puffs) + "\n"
      + "last: " + state.lastDecode;
  }

  function refreshLive() {
    var el = document.getElementById("liveOut");
    if (el) el.textContent = liveText();
  }

  function render(page) {
    current = page;
    if (page === "home") renderHome();
    else if (page === "diag") renderDiag();
    else renderNotes();

    var tabs = document.querySelectorAll(".tab");
    for (var i = 0; i < tabs.length; i++) {
      tabs[i].classList.toggle("is-on", tabs[i].getAttribute("data-page") === page);
    }
    pageEl.scrollTop = 0;
  }

  /* ================= events ================= */

  document.getElementById("tabs").addEventListener("click", function (ev) {
    var t = ev.target.closest(".tab");
    if (t) render(t.getAttribute("data-page"));
  });

  pageEl.addEventListener("click", function (ev) {
    var goto = ev.target.closest("[data-goto]");
    if (goto) { render(goto.getAttribute("data-goto")); return; }

    var fill = ev.target.closest("[data-sample]");
    if (fill) {
      var key = fill.getAttribute("data-sample");
      var frame = SAMPLES[key] ? SAMPLES[key]() : null;
      if (!frame) return;
      document.getElementById("scpIn").value = hex(frame);
      doScpDecode();
      return;
    }

    var usbRow = ev.target.closest("[data-usb]");
    if (usbRow) {
      var i = parseInt(usbRow.getAttribute("data-usb"), 10);
      document.getElementById("usbIn").value = USB.frames[i];
      document.getElementById("usbOut").textContent =
        "golden #" + (i + 1) + "  " + USB.labels[i] + "\n" + decodeUsbReport(parseHex(USB.frames[i]));
      return;
    }

    var btn = ev.target.closest("[data-do]");
    if (!btn) return;
    var act = btn.getAttribute("data-do");
    if (act === "scp-decode") doScpDecode();
    else if (act === "scp-last") {
      if (!state.lastRx) { document.getElementById("scpOut").textContent = "no frame received yet"; return; }
      document.getElementById("scpIn").value = state.lastRx;
      doScpDecode();
    } else if (act === "scp-replay") {
      var f = parseHex(document.getElementById("scpIn").value);
      var out = document.getElementById("scpOut");
      if (!f || f.length < 3) { out.textContent = "invalid frame hex (need at least 3 bytes)"; return; }
      var summary = applyFrame(f);
      refreshLive();
      out.textContent = "replay rx " + hex(f) + "\ndecoded: " + summary + "\n\n" + decodeSchemaFrame(f);
    } else if (act === "usb-decode") {
      var rep = parseHex(document.getElementById("usbIn").value);
      var uo = document.getElementById("usbOut");
      if (!rep || rep.length < 6) { uo.textContent = "invalid USB HID report (need at least 6 bytes)"; return; }
      uo.textContent = decodeUsbReport(rep);
    } else if (act === "usb-golden") {
      var g = goldenRows();
      var txt = "";
      for (var k = 0; k < g.rows.length; k++) {
        var r = g.rows[k];
        txt += String(k + 1).padStart(2, "0") + " "
          + r.label.padEnd(24, " ") + " req=" + r.req + "  " + (r.ok ? "[PASS]" : "[FAIL]") + "\n";
      }
      txt += "\nCRC verified " + g.pass + "/" + g.total + "\n" + schemaSelfTest();
      document.getElementById("usbOut").textContent = txt;
    }
  });

  function doScpDecode() {
    var out = document.getElementById("scpOut");
    var f = parseHex(document.getElementById("scpIn").value);
    if (!f || f.length < 3) { out.textContent = "invalid frame hex (need at least 3 bytes)"; return; }
    out.textContent = decodeSchemaFrame(f);
  }

  /* Offline self-test hook — inert inside WKWebView. */
  if (typeof window !== "undefined") {
    window.__IQOS_CORE = {
      parseHex: parseHex, hex: hex, crc8: crc8, scpDecode: scpDecode,
      decodeSchemaFrame: decodeSchemaFrame, schemaStats: schemaStats,
      schemaSelfTest: schemaSelfTest, decodeUsbReport: decodeUsbReport,
      goldenRows: goldenRows, encodeFrame: encodeFrame, applyFrame: applyFrame,
      USB: USB, SAMPLES: SAMPLES, state: state
    };
  }

  render("home");
})();
