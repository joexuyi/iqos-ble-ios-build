/* DOM smoke test (jsdom): ensures the three pages render and the buttons work.
 * Run: node tools/domtest.js
 */
const fs = require("fs");
const path = require("path");
const { JSDOM } = require("jsdom");

const root = path.resolve(__dirname, "..");
const html = fs.readFileSync(path.join(root, "IQOSReplica/www/index.html"), "utf8")
  .replace(/<script[^>]*><\/script>/g, "");

const dom = new JSDOM(html, { runScripts: "dangerously", pretendToBeVisual: true });
const w = dom.window;

w.eval(fs.readFileSync(path.join(root, "IQOSReplica/www/data.js"), "utf8"));
w.eval(fs.readFileSync(path.join(root, "IQOSReplica/www/app.js"), "utf8"));

let fails = 0;
function check(name, cond, detail) {
  console.log((cond ? "[PASS] " : "[FAIL] ") + name + (detail ? "  " + detail : ""));
  if (!cond) fails++;
}
const page = () => w.document.getElementById("page").innerHTML;
const $ = (sel) => w.document.querySelector(sel);

check("home renders device", page().indexOf("IQOS ILUMA i ONE") >= 0);
check("home shows 94 schemas", page().indexOf(">94<") >= 0);
check("home shows 14/14", page().indexOf("14/14") >= 0);

// tab switch
$(".tab[data-page='diag']").click();
const diagHtml = page();
check("diag renders decoder", diagHtml.indexOf("SCP SCHEMA DECODER") >= 0);
check("diag lists golden frames", diagHtml.indexOf("GOLDEN FRAMES") >= 0);

// sample chip -> decode
$("[data-sample='0x84']").click();
const out84 = w.document.getElementById("scpOut").textContent;
check("chip 0x84 decodes", out84.indexOf("CRC OK") >= 0 && out84.indexOf("schema candidate") >= 0,
  out84.split("\n")[0]);

// replay -> live state
$("[data-do='scp-replay']").click();
const live = w.document.getElementById("liveOut").textContent;
check("replay updates live state", live.indexOf("rx 1") >= 0, live.split("\n")[0]);

// battery chip then replay
$("[data-sample='0x83']").click();
$("[data-do='scp-replay']").click();
const live2 = w.document.getElementById("liveOut").textContent;
check("battery replay sets 42", live2.indexOf("battery 42") >= 0, live2.split("\n")[1]);

// golden row click -> usb decode
w.document.querySelector("[data-usb='1']").click();
const usbOut = w.document.getElementById("usbOut").textContent;
check("golden row decodes", usbOut.indexOf("[PASS]") >= 0 && usbOut.indexOf("codentify=") >= 0);

// golden self test button
$("[data-do='usb-golden']").click();
const golden = w.document.getElementById("usbOut").textContent;
check("golden self-test 14/14", golden.indexOf("CRC verified 14/14") >= 0);

// notes page
$(".tab[data-page='notes']").click();
check("notes renders", page().indexOf("EVIDENCE CHAIN") >= 0);

console.log("\n" + (fails ? fails + " FAILED" : "DOM CHECKS PASSED"));
process.exit(fails ? 1 : 0);
