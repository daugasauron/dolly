// The Sleepers' own page: a picture of the island until Godot draws it, and what is being done meanwhile, with its seconds.
import { hostManifests } from "../host/manifests.mjs";
import { boot } from "../page/browser.mjs";

const element = id => document.getElementById(id);
const card = await navigator.gpu?.requestAdapter().catch(() => null);
if (matchMedia("(pointer: coarse)").matches) {
  element("keys").textContent = "The left thumb walks, a drag at the right looks, a tap hops.";
  // A phone's three pixels a point are more than display@0 is high.
  Object.defineProperty(window, "devicePixelRatio", { value: Math.min(devicePixelRatio, 2), configurable: true });
}
let dolly;
// What the game prints, line by line: the image keeps it in /tmp/words.
const lines = [];
const printed = word => lines.some(line => line.startsWith(word));
async function listen() {
  const { output } = await dolly.openConsole({ pipes: true, argv: ["/bin/tail", "-n", "99", "-f", "/tmp/words"] });
  let rest = "";
  const reader = output.pipeThrough(new TextDecoderStream()).getReader();
  for (let read; !(read = await reader.read()).done;) {
    const parts = (rest + read.value).split("\n");
    rest = parts.pop();
    lines.push(...parts);
  }
}
// What has been reached, from the last to the first: how it shows, what comes next, how much of the bar is full.
const STEPS = [
  ["ready", () => printed("READY "), "The graphics card gets its programs", 80],
  ["scene", () => printed("SCENE "), "The island is laid out", 65],
  ["godot", () => printed("Godot Engine"), "Godot is starting", 50],
  ["sandbox", () => dolly, "Godot is being loaded", 35],
  ["page", () => true, "It is being fetched", 5],
];
const reached = new Set();
function mark(name) {
  if (reached.has(name)) return;
  reached.add(name);
  console.log(`TIMES ${name} ${Math.round(performance.now())}`);
}
const looking = setInterval(() => {
  if (!card) { element("said").textContent = "This is a picture of the island. To walk there Godot needs WebGPU, which this browser does not offer here."; return; }
  if (["failed", "exited"].includes(document.documentElement.dataset.dollyStatus) || dolly?.gpu?.stats?.frames > 3) {
    mark("picture");
    document.body.classList.add("there");
    clearInterval(looking);
    return;
  }
  const [name, , words, part] = STEPS.find(([, there]) => there());
  mark(name);
  element("said").textContent = `A picture of the island. ${words}, ${Math.floor(performance.now() / 1000)}\u00a0s since you opened this page.`;
  element("bar").style.backgroundSize = `${part}% 100%`;
}, 100);

const declared = ["runtime", "display", "input", "touch", "gpu", "threads", "audio", "clipboard", "console"];
if (card) dolly = await boot(element("dolly"), { images: new URL("../", location.href).href, image: "sleepers", files: { "/tmp/words": "" },
  modules: hostManifests.filter(({ name }) => declared.includes(name)).map(({ url }) => url) });
window.__dolly = dolly; // As on the site, for the tests.
if (dolly) await listen();
