// The own page of Draw me: the program over all of it, with the host modules it asks for. The network is there for the model's
// file alone, which draw-me-fetch asks for once the button is pressed; the public site's policy, though, admits any address.
// An image that declared Hugging Face alone could not have the file: explicit rules refuse its redirect (docs/http.md).
import { hostManifests } from "../host/manifests.mjs";
import { boot } from "../page/browser.mjs";

const declared = ["runtime", "display", "input", "touch", "clipboard", "gpu", "aretha", "threads", "http", "console"];
const modules = hostManifests.filter(({ name }) => declared.includes(name)).map(({ url }) => url);
// Words in the program's own place until its first picture is shown, whose fineness it notes in its session.
const until = document.getElementById("until"), since = document.getElementById("since");
const clock = setInterval(() => { since.textContent = `Starting, ${Math.floor(performance.now() / 1000)}\u00a0s.`; }, 1000);
const drawn = () => { clearInterval(clock); until.remove(); };
window.__dolly = await boot(document.getElementById("dolly"), { images: new URL("../", location.href).href, image: "draw-me", modules });
// With a finger the wish is typed on the phone's keyboard, from the moment there is a card for the model.
const wish = document.getElementById("wish"), byHand = navigator.maxTouchPoints > 0 && matchMedia("(any-pointer: coarse) and (orientation: portrait)").matches;
wish.addEventListener("click", () => { const keyboard = document.getElementById("keyboard"); keyboard.blur(), keyboard.focus({ preventScroll: true }); });
// A browser short of memory ends the whole page, and nothing in it can say so. So there is a mark while the model is loaded:
// one that is still there at the next start says that it was too much. A page left or loaded anew by hand takes its mark away.
const MARK = "draw-me-loading", mark = on => { try { on ? localStorage.setItem(MARK, "1") : localStorage.removeItem(MARK); } catch {} };
const slop = async line => (await window.__dolly.openConsole({ pipes: true, argv: ["/bin/slop", "-c", line] })).output.pipeThrough(new TextDecoderStream());
slop(`until grep -q " level " /tmp/draw-me/session; do sleep 0.1; done`).then(async words => { for await (const _ of words); setTimeout(drawn, 300); });
let ended = false; try { ended = localStorage.getItem(MARK) !== null; } catch {}
if (ended) mark(false), await slop("mkdir -p /tmp/draw-me; touch /tmp/draw-me/ended");
addEventListener("pagehide", () => mark(false));
let last = "";
while (last !== "ready") {
  let said = ""; for await (const part of await slop(`until grep -E '^[0-9]+ (able|choose|load|ready|failed)( |$)' /tmp/draw-me/session | tail -n 1 | grep -v ' ${last || "none"}'; do sleep 1; done`)) said += part;
  last = said.trim().split(" ")[1]; if (!last) break;
  if (byHand) wish.hidden = false;
  mark(last === "load");
}
