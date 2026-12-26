// The creature's page. A creature is the list of its strokes, as text after the # of the address: it goes into the sandbox as a file and
// comes out as one (creature-keep over console@0), and nothing here reads more of it than its length and its signs.
import { hostManifests } from "../host/manifests.mjs";
import { boot } from "../page/browser.mjs";

const LIST = /^[A-Za-z0-9_-]{2,8000}$/;
const element = id => document.getElementById(id);
let shaped = false; // The clay is on the screen, or was.
const given = location.hash.slice(1), linked = given !== "" && sessionStorage.getItem("creature") !== given;

// "NAME BYTES\n" and the bytes, one list after the other, or "shown 0\n": the clay is on the screen (creature-keep watch).
async function receive({ output }) {
  const reader = output.getReader();
  let held = new Uint8Array();
  const more = async () => {
    const { value, done } = await reader.read();
    if (done) throw new Error("creature-keep has ended");
    held = new Uint8Array(await new Blob([held, value]).arrayBuffer());
  };
  for (;;) {
    let end;
    while ((end = held.indexOf(10)) < 0) { if (held.length > 300) throw new Error("not a line"); await more(); }
    const [name, size] = new TextDecoder().decode(held.subarray(0, end)).split(" "), length = Number(size);
    held = held.slice(end + 1);
    if (name === "shown") { shaped = true; element("cover").classList.add("gone"); performance.mark("shown"); continue; }
    if (name !== "list" || !Number.isInteger(length) || length < 1 || length > 8000) throw new Error("not a list");
    while (held.length < length) await more();
    keep(new TextDecoder().decode(held.subarray(0, length)));
    held = held.slice(length);
  }
}

// The address is the creature: a reload brings it back, and the button copies it.
function keep(list) {
  const whole = LIST.test(list) ? list : "";
  history.replaceState(null, "", whole ? `#${whole}` : location.pathname + location.search);
  sessionStorage.setItem("creature", whole);
  element("copy").hidden = !whole;
}

element("copy").addEventListener("click", async () => {
  const said = await navigator.clipboard.writeText(location.href).then(() => "COPIED", () => "COPY THE ADDRESS");
  element("copy").textContent = said;
  setTimeout(() => { element("copy").textContent = "COPY LINK"; }, 2500);
});
// Another link pasted into the same page.
addEventListener("hashchange", () => location.reload());

async function start() {
  if (given) { element("cover").classList.add("plain"); on = linked ? "Somebody's creature is on its way" : "Your creature is on its way"; then = ""; element("said").textContent = `${on}.`; }
  if (!await navigator.gpu?.requestAdapter().catch(() => null)) throw new Error("This page draws with WebGPU, which this browser does not offer here. Try a current Chrome or Edge.");
  const fingers = matchMedia("(pointer: coarse)").matches, dots = Math.min(devicePixelRatio, 2);
  // Two pixels a point: a phone's three are more than display@0 is high.
  if (fingers) Object.defineProperty(window, "devicePixelRatio", { value: dots, configurable: true });
  // What is no list goes in as a sign that there was one: the creature says so.
  const words = [`dots=${fingers ? dots : devicePixelRatio}`, ...fingers ? ["touch"] : [], ...given ? ["given=/tmp/given"] : [], ...linked ? ["linked"] : [],
    ...new URL(location).search.slice(1).split("&").filter(word => /^(log|numbers|less=([0-9]|10))$/.test(word))];
  const files = { "/tmp/creature-words": words.join(" "), ...given ? { "/tmp/given": LIST.test(given) ? given : "?" } : {} };
  const declared = ["runtime", "display", "input", "touch", "gpu", "threads", "audio", "clipboard", "console", "packages"];
  const modules = hostManifests.filter(({ name }) => declared.includes(name)).map(({ url }) => url);
  const dolly = globalThis.own = await boot(element("dolly"), { images: new URL("../", location.href).href, image: "creature", modules, files });
  performance.mark("runs");
  if (LIST.test(given)) element("copy").hidden = false;
  let turned;
  addEventListener("resize", () => { clearTimeout(turned); turned = setTimeout(() => {
    const { clientWidth, clientHeight } = element("dolly"), [width, height] = [clientWidth, clientHeight].map(side => Math.round(side * devicePixelRatio));
    dolly.openConsole({ pipes: true, argv: ["/usr/bin/creature-keep", "size", `${Math.min(width, 4096)} ${Math.min(height, 2304)}`] });
  }, 350); });
  const watch = dolly.openConsole({ pipes: true, argv: ["/usr/bin/creature-keep", "watch"] }).then(receive);
  await watch;
}
// Seconds and no moving bar: whatever moves over the picture takes four fifths of the game's own pictures (Chrome, 26 December 2026).
let on = "The clay is on its way", then = "You pull it into shape, let go, and it walks.";
const waits = setInterval(() => {
  const seconds = Math.round(performance.now() / 1000);
  if (shaped) clearInterval(waits);
  else if (seconds > 2) element("said").textContent = `${on}, ${seconds}\u00a0s. ${seconds < 12 ? then : "The first time, your graphics card gets ready for it."}`;
}, 1000);
start().catch(error => {
  clearInterval(waits);
  element("cover").classList.remove("gone");
  element("cover").classList.toggle("plain", shaped);
  element("said").textContent = error.message;
});
