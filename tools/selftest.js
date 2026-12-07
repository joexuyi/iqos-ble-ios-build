/* Offline self-test for the iOS web kernel.
 * Run: node tools/selftest.js
 * Stubs just enough DOM for app.js to load, then exercises the ported
 * decoders against the 14 real-device frames and the 94-schema table.
 */
const fs = require("fs");
const path = require("path");

const root = path.resolve(__dirname, "..");

function stubEl() {
  return {
    innerHTML: "", textContent: "", value: "", scrollTop: 0,
    classList: { toggle: () => {} },
    addEventListener: () => {},
    getAttribute: () => null,
    closest: () => null
  };
}

global.window = global;
global.document = {
  getElementById: () => stubEl(),
  querySelectorAll: () => [],
  addEventListener: () => {}
};

eval(fs.readFileSync(path.join(root, "IQOSReplica/www/data.js"), "utf8"));
eval(fs.readFileSync(path.join(root, "IQOSReplica/www/app.js"), "utf8"));

const C = window.__IQOS_CORE;
let fails = 0;

function check(name, cond, detail) {
  console.log((cond ? "[PASS] " : "[FAIL] ") + name + (detail ? "  " + detail : ""));
  if (!cond) fails++;
}

// 1. schema table
const stats = C.schemaStats();
console.log("--- schema stats ---\n" + stats + "\n");
check("94 schemas loaded", C.schemaSelfTest().startsWith("[PASS]"));

// 2. golden USB frames: CRC must pass 14/14
const g = C.goldenRows();
check("USB golden CRC 14/14", g.pass === 14 && g.total === 14, g.pass + "/" + g.total);

// 3. decode a known USB frame and expect codentify + PASS
const first = C.decodeUsbReport(C.parseHex(C.USB.frames[1]));
check("USB decode codentify", first.indexOf('codentify="TKBN3714YZMG5Z') >= 0);
check("USB decode CRC marker", first.indexOf("[PASS]") >= 0);

// 4. sample SCP frames: encoder output must decode with CRC OK and hit a schema
Object.keys(C.SAMPLES).forEach(function (key) {
  const f = C.SAMPLES[key]();
  const out = C.decodeSchemaFrame(f);
  const okCrc = out.indexOf("CRC OK") >= 0;
  const hit = out.indexOf("schema candidate(s)") >= 0;
  check("SCP sample " + key + " crc+hit", okCrc && hit, C.hex(f).slice(0, 16) + "...");
});

// 5. known 0x83 battery frame from the earlier capture session
const batt = C.parseHex("00C007202a000000e9");
const bd = C.scpDecode(batt);
check("battery frame cmd 0x83", bd.cmd === 0x83 && bd.crcOk, "cmd=0x" + bd.cmd.toString(16) + " crc=" + bd.crcOk);
const summary = C.applyFrame(batt);
check("applyFrame battery", summary.indexOf("0x83 battery u16=42") >= 0, summary);

// 6. payload field decoding on 0x84 (life data, 12B)
const life = C.SAMPLES["0x84"]();
const lifeOut = C.decodeSchemaFrame(life);
check("0x84 hits ChargerLifeData", lifeOut.indexOf("ChargerLifeData") >= 0);

// 7. no schema command path
const unknown = C.encodeFrame(0x00, 0xC0, 0x95, [], 3);
const unkOut = C.decodeSchemaFrame(unknown);
check("unknown cmd handled", unkOut.indexOf("no schema entry") >= 0 || unkOut.indexOf("schema candidate") >= 0);

console.log("\n" + (fails ? fails + " FAILED" : "ALL CHECKS PASSED"));
process.exit(fails ? 1 : 0);
