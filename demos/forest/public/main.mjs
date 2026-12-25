// The forest's own page: a film of the first days until the program's own picture, which goes on from its day, is on the screen (`forest shown` over console@0).
import { hostManifests } from "../host/manifests.mjs";
import { boot } from "../page/browser.mjs";

const still = document.getElementById("still"), film = still.querySelector("video"), uncover = () => { still.hidden = true; };
const declared = ["runtime", "display", "input", "touch", "clipboard", "gpu", "aretha", "threads", "console"];
const modules = hostManifests.filter(({ name }) => declared.includes(name)).map(({ url }) => url);
// Where the forest never comes, what lies under the picture says why.
setTimeout(uncover, 30_000);
try {
  const dolly = await boot(document.getElementById("dolly"), { images: new URL("../", location.href).href, image: "forest", modules });
  // A phone's keyboard opens only for a field that takes the focus in a tap on the page itself: Find is the page's there.
  const find = document.getElementById("find"), byHand = navigator.maxTouchPoints > 0 && matchMedia("(any-pointer: coarse)").matches;
  find.addEventListener("click", () => {
    const keyboard = document.getElementById("keyboard");
    keyboard.blur(), keyboard.focus({ preventScroll: true });
    for (const type of ["keydown", "keyup"]) keyboard.dispatchEvent(new KeyboardEvent(type, { key: "/", code: "Slash", bubbles: true, cancelable: true }));
  });
  const { output } = await dolly.openConsole({ pipes: true, argv: ["/usr/bin/forest", "shown", String(film.currentTime), ...byHand ? ["find"] : []] });
  // Its first line says that it is there; the others, when each part of the start was done, go to the log.
  for await (const said of output.pipeThrough(new TextDecoderStream())) uncover(), find.hidden = !byHand, console.info(`forest: ${said}`);
} finally { uncover(); }
