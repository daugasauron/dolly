// The machine's own page: a still picture of the hall until the program has drawn it.
import { hostManifests } from "../host/manifests.mjs";
import { boot } from "../page/browser.mjs";

const ROOM = 8, FADES = 900; // Pictures shown until the hall is among them, and how long it takes out of the dark, in milliseconds.
const still = document.getElementById("still"), uncover = () => still.classList.add("gone");
let pressed = ""; // The last command pressed while the picture stood: given as soon as the hall is there.
for (const button of still.querySelectorAll("button")) button.addEventListener("click", () => {
  pressed = button.textContent;
  for (const other of still.querySelectorAll("button")) other.classList.toggle("waits", other === button);
  document.getElementById("says").textContent = `${pressed} waits: it runs as soon as Dolly is there.`;
});
const declared = ["runtime", "display", "input", "touch", "clipboard", "gpu", "aretha", "threads", "http"];
const modules = hostManifests.filter(({ name }) => declared.includes(name)).map(({ url }) => url);
// The hall is drawn by the graphics card alone: without one Dolly isn't started for nothing.
const card = await navigator.gpu?.requestAdapter().catch(() => null);
if (!card) {
  document.getElementById("offers").hidden = true;
  document.getElementById("says").textContent = "This hall is drawn on the graphics card, and this browser gives the page none (WebGPU). A current Chrome, Edge, Safari or Firefox on a device with one shows it.";
} else try {
  // Where the hall never comes, what lies under the picture says why.
  setTimeout(uncover, 30_000);
  const dolly = await boot(document.getElementById("dolly"), { images: new URL("../", location.href).href, image: "machine", modules });
  const watch = setInterval(() => {
    if (!(dolly.gpu?.stats?.frames >= ROOM)) return;
    clearInterval(watch);
    setTimeout(() => {
      uncover();
      if (pressed) { dolly.input(`\x15${pressed}`); dolly.key("Enter", "Enter"); }
    }, FADES);
  }, 100);
} catch (error) { uncover(); throw error; }
