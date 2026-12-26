// The bell's own page: it gives the image the bell this browser kept and keeps each one that is shaped. It comes out of the sandbox
// as bytes (bell-keep over console@0) and goes back into it as a file; nothing here reads what is in it.
import { hostManifests } from "../host/manifests.mjs";
import { boot } from "../page/browser.mjs";
import { mark } from "./first.mjs";

const NAME = "bell.body", LARGEST = 64 << 20;
const element = id => document.getElementById(id);
const settled = request => new Promise((resolve, reject) => { request.onsuccess = () => resolve(request.result); request.onerror = () => reject(request.error); });
const opening = indexedDB.open("dolly-bell", 1);
opening.onupgradeneeded = () => opening.result.createObjectStore("bells", { keyPath: "name" });
const database = await settled(opening);
const store = mode => database.transaction("bells", mode).objectStore("bells");

let hangs = false; // Whether what comes next is the abbey, and not the bench.
let missing = 0, come = 0; // Bytes of the packs: those this browser had not kept, and those of them that are here.
const DOWNLOAD = 40; // The first start's share of the bar for them, in hundredths.
const megabytes = bytes => Math.round(bytes / 1e6);
const BENCH = [[0, () => `Strike it. Blender is on its way: ${megabytes(come)}\u00a0of\u00a0${megabytes(missing)}\u00a0MB. Then you shape it.`],
  [1, seconds => `Strike it. The sandbox opens, ${seconds}\u00a0s. Then you shape it.`], [5, seconds => `Strike it. Blender is starting, ${seconds}\u00a0s. Then you shape it.`],
  [50, seconds => `Strike it. The bronze is brought to the bench, ${seconds}\u00a0s.`], [85, seconds => `Strike it. Blender draws it for the first time, ${seconds}\u00a0s.`]];
const ABBEY = [[0, seconds => `It is being hung in the abbey, ${seconds}\u00a0s. Strike it meanwhile.`], [50, seconds => `The abbey: plants and stones, ${seconds}\u00a0s. Strike the bell meanwhile.`],
  [70, seconds => `The abbey: first light, ${seconds}\u00a0s. Strike the bell meanwhile.`]];
const card = await navigator.gpu?.requestAdapter().catch(() => null);
if (!card) element("bar").style.display = "none";
let step, since, done = 0, own = ""; // What is being done, from when on, how much of the bar is full, and a word on the bell that was kept.
function say() {
  if (!card) { element("said").textContent = "Strike it. To shape it Blender needs WebGPU, which this browser does not offer here."; return; }
  const seconds = Math.floor((performance.now() - since) / 1000);
  element("said").textContent = step[1](seconds) + (seconds < 60 ? hangs ? "" : own : ` Still loading, ${Math.round(done)}% done.`);
}
// The bar moves only when something has ended: bytes have come, or a step of the start.
function loaded(part) {
  const now = (hangs ? ABBEY : BENCH).findLast(([from]) => part >= from);
  if (now !== step) [step, since] = [now, performance.now()];
  const share = missing ? DOWNLOAD : 0;
  done = part ? share + part * (100 - share) / 100 : come / missing * share;
  say();
  element("bar").style.backgroundSize = `${done}% 100%`;
}
let dolly;
// What starts will not come any more: the image has failed, or its shell is back at a prompt (init.slop), where Ctrl+C ends no program.
const ended = () => ["failed", "exited"].includes(document.documentElement.dataset.dollyStatus) ||
  dolly?.terminal.foregroundPid() > 0 && !dolly.terminal.foregroundInterruptible();
setInterval(() => {
  if (!step || element("wait").hidden) return;
  if (card && ended()) uncover(); else say();
}, 1000);
// Only what has drawn or has ended takes the waiting picture away, never the clock. Under it, what has ended says why.
const uncover = () => { element("start").hidden = element("wait").hidden = true; document.body.classList.remove("evening"); };

// What comes next starts behind the last picture, which is copied before anything is waited for: the program that leaves takes it along.
async function cover() {
  const screen = element("gpu-display");
  hangs = !hangs;
  missing = 0;
  loaded(5);
  if (screen?.clientWidth) {
    const picture = new OffscreenCanvas(Math.round(screen.width * Math.min(1, screen.parentElement.clientWidth / screen.clientWidth)), screen.height);
    picture.getContext("2d").drawImage(screen, 0, 0);
    element("start").src = URL.createObjectURL(await picture.convertToBlob({ type: "image/webp", quality: 0.9 }));
    await element("start").decode();
    element("start").hidden = false;
  }
  element("wait").className = "over";
  document.body.classList.toggle("evening", hangs);
  element("wait").hidden = false;
}

// "NAME BYTES\n" and the bytes, or "shown 0\n", "opens 0\n" and "part N\n" (bell-keep screen).
async function receive(output) {
  const reader = output.getReader();
  let held = new Uint8Array();
  const more = async () => {
    const { value, done } = await reader.read();
    if (done) throw new Error("bell-keep has ended");
    return value;
  };
  for (;;) {
    let end;
    while ((end = held.indexOf(10)) < 0) {
      if (held.length > 300) throw new Error("not a bell's name");
      held = new Uint8Array(await new Blob([held, await more()]).arrayBuffer());
    }
    const [name, size] = new TextDecoder().decode(held.subarray(0, end)).split(" "), length = Number(size);
    if (["part", "shown", "opens"].includes(name)) {
      held = held.slice(end + 1);
      if (name === "part") loaded(Math.min(length, 100));
      // What starts is deaf to a page that changes meanwhile.
      if (name === "shown") { uncover(); follow(20); }
      if (name === "opens") await cover();
      continue;
    }
    if (name !== NAME || !Number.isInteger(length) || length < 0 || length > LARGEST) throw new Error("not a bell");
    const parts = [held.subarray(end + 1)];
    let have = parts[0].length;
    while (have < length) { const part = await more(); parts.push(part); have += part.length; }
    const all = new Uint8Array(await new Blob(parts).arrayBuffer());
    held = all.slice(length);
    await settled(store("readwrite").put({ name, bytes: all.slice(0, length) }));
  }
}

const kept = await settled(store("readonly").get(NAME)), files = {};
if (kept) own = " Your own bell comes there.";
if (kept) files[`/bells/${NAME}`] = kept.bytes;
// Fingers get two pixels a point: a phone's three are more than display@0 is high.
if (matchMedia("(pointer: coarse)").matches) {
  files["/bells/touch"] = "1";
  Object.defineProperty(window, "devicePixelRatio", { value: Math.min(devicePixelRatio, 2), configurable: true });
}
element("forget").addEventListener("click", async () => {
  if (element("forget").textContent !== "CLICK AGAIN: IT IS GONE") { element("forget").textContent = "CLICK AGAIN: IT IS GONE"; return; }
  await settled(store("readwrite").clear());
  location.reload();
});

const declared = ["runtime", "display", "input", "touch", "gpu", "threads", "audio", "clipboard", "dso", "http", "packages", "console"];
const modules = hostManifests.filter(({ name }) => declared.includes(name)).map(({ url }) => url);
// What has to come: the packs of the image and of the terminal under it, without those a visit before left here (page/pack-store.mjs).
// Their bytes are counted in the runtime's Worker.
const listed = await Promise.all(["display", "bell"].map(async image => (await (await fetch(`../dist/dolly-${image}-system-snapshot.json`)).json()).packs));
const packs = new Map(listed.flat().map(pack => [pack.sha256, pack.encodedByteLength])), here = new Set();
try {
  const folder = await (await (await navigator.storage.getDirectory()).getDirectoryHandle("dolly-packs")).getDirectoryHandle("packs");
  for await (const [name, file] of folder) if ((await file.getFile()).size) here.add(name);
} catch { /* A first visit. */ }
missing = [...packs].reduce((sum, [name, length]) => sum + (here.has(name) ? 0 : length), 0);
loaded(missing ? 0 : 1);
const bytes = new BroadcastChannel("bell-bytes");
bytes.onmessage = ({ data }) => { come = Math.min(come + data, missing); loaded(come < missing ? 0 : 1); };
const PlainWorker = window.Worker;
window.Worker = function (url, options) {
  return new PlainWorker(options?.name === "dolly-runtime" ? new URL("./worker.mjs", import.meta.url) : url, options);
};
dolly = await boot(element("dolly"), { images: new URL("../", location.href).href, image: "bell", modules, files });
// A page of another size. The abbey reads it in a file. Blender hears it only while touch-fingers has let the input go for a moment
// (demos/creature/fingers.c), and may be busy just then: the page moves by a point until the picture is as large as its box.
let turned;
function fits() {
  const { width, height } = dolly.gpu ?? {}, box = element("dolly");
  return Math.abs(width - Math.min(box.clientWidth * devicePixelRatio, 4096)) < 1.5 && Math.abs(height - Math.min(box.clientHeight * devicePixelRatio, 2304)) < 1.5;
}
function follow(tries) {
  if (!tries || fits()) return;
  const screen = element("dolly");
  screen.style.bottom = screen.style.bottom === "1px" ? "0" : "1px";
  turned = setTimeout(follow, 400, tries - 1);
}
addEventListener("resize", () => {
  clearTimeout(turned);
  turned = setTimeout(() => {
    const [width, height] = [element("dolly").clientWidth, element("dolly").clientHeight].map(side => Math.round(side * devicePixelRatio));
    dolly.openConsole({ pipes: true, argv: ["/usr/bin/bell-keep", "size", `${Math.min(width, 4096)} ${Math.min(height, 2304)}`] });
    follow(20);
  }, 250);
});
bytes.close();
loaded(5);
const hits = await dolly.openConsole({ pipes: true, argv: ["/usr/bin/bell-keep", "hits"] });
element("start").addEventListener("pointerdown", event => {
  const { left, top, width, height } = element("start").getBoundingClientRect();
  if (element("wait").className !== "over") return;
  mark(event);
  hits.write(`${Math.floor((event.clientX - left) / width * 1000)} ${Math.floor((event.clientY - top) / height * 1000)}\n`);
});
const streams = [["screen"], []].map(words => dolly.openConsole({ pipes: true, argv: ["/usr/bin/bell-keep", ...words] }));
await Promise.all(streams.map(async stream => receive((await stream).output)));
