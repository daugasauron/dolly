import { inspectDollyfile, MAX_DOLLYFILE_BYTES } from "./dollyfile-view.mjs";
import { DOLLY_IMAGES, loadImages } from "../page/images.mjs";
import { siteReference } from "../page/static-asset.mjs";
import { inWords } from "../page/refused-storage.mjs";

await loadImages(new URL("../", import.meta.url));

const form = document.querySelector("#custom-dollyfile");
const source = document.querySelector("#source");
const status = document.querySelector("#status");
const fileInput = document.querySelector("#dollyfile-upload");
const storageKey = "dolly-custom-source";
const base = DOLLY_IMAGES.find(image => image.image === "system") ?? DOLLY_IMAGES[0];
const refuse = error => { status.textContent = `The build page reads the Dollyfile from this tab's storage, and ${inWords(error).message}.`; };
let stored = null;
try { stored = sessionStorage.getItem(storageKey); } catch (error) { refuse(error); }
source.value = stored ?? `DOLLY 8
APPLICATION custom
${base.hostRequirements.map(requirement => `REQUIRES HOST ${requirement}\n`).join("")}
FROM ${siteReference(base.dollyfile)} ${base.sha256}

FILE /usr/share/hello.txt
    Hello from your custom image. Try: cat /usr/share/hello.txt

ENTRY /bin/foreground -i /bin/slop
`;

fileInput.addEventListener("change", async () => {
  const file = fileInput.files[0];
  if (!file) return;
  const button = form.querySelector("button");
  button.disabled = true;
  try {
    if (file.size > MAX_DOLLYFILE_BYTES) throw new Error("Dollyfile exceeds 128 KiB");
    const text = new TextDecoder("utf-8", { fatal: true, ignoreBOM: true }).decode(await file.arrayBuffer());
    if (text.includes("\0")) throw new Error("Dollyfile contains NUL bytes");
    source.value = text;
    status.textContent = "";
  } catch (error) { status.textContent = error.message; }
  finally { button.disabled = false; }
});

form.addEventListener("submit", event => {
  event.preventDefault();
  try {
    inspectDollyfile(source.value);
  } catch (error) {
    status.textContent = error.message;
    return;
  }
  try { sessionStorage.setItem(storageKey, source.value); } catch (error) { return refuse(error); }
  location.assign(new URL("../custom/rebuild/", import.meta.url));
});
