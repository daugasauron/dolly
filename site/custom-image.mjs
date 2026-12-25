import { DOLLY_IMAGE_BUILD_ID } from "../page/generated.mjs";
import { checkedImageArtifact, loadImageArtifact, sha256 } from "./image-artifact.mjs";
import { inspectDollyfile } from "./dollyfile-view.mjs";
import { inWords } from "../page/refused-storage.mjs";

export async function loadCustomImage(source, descriptor) {
  inspectDollyfile(source);
  if (descriptor?.buildId !== DOLLY_IMAGE_BUILD_ID ||
      descriptor.recipeSha256 !== await sha256(new TextEncoder().encode(source))) {
    throw new Error("Completed custom image does not match this Dollyfile/runtime. Rebuild it.");
  }
  const artifact = await loadImageArtifact(descriptor);
  if (!artifact) throw new Error("Completed custom image is missing or changed in the browser cache. Rebuild the exact image, or open /sessions to recover saved files. Saved sessions have not been changed.");
  return artifact;
}

export async function checkedCustomArtifact(source, candidate) {
  inspectDollyfile(source);
  return checkedImageArtifact(candidate, await sha256(new TextEncoder().encode(source)));
}

// Call only from the user's Open image gesture after a build completes.
// Only a fixed app route is navigable; the recipe never supplies a host URL.
// With the Dollyfile, the tab inherits the completed artifact and what the
// host modules of the building page hand down (their restrictions).
export function openCustomImage({ source, ...inherited }) {
  const target = window.open("about:blank", "_blank");
  if (!target) throw new Error("Popup blocked. Choose Open image to retry.");
  try {
    target.sessionStorage.setItem("dolly-custom-source", source);
    target.sessionStorage.setItem("dolly-custom-inherited", JSON.stringify(inherited));
    target.opener = null;
    target.location.replace(new URL("../custom/run/", import.meta.url));
  } catch (error) {
    target.close();
    throw inWords(error);
  }
}

// The custom image this tab was opened with: its Dollyfile and, after a build,
// what it inherits; undefined when the tab has none.
export function storedCustomImage() {
  let source;
  try { source = sessionStorage.getItem("dolly-custom-source"); } catch (error) { throw inWords(error); }
  if (!source) return undefined;
  return { source, ...JSON.parse(sessionStorage.getItem("dolly-custom-inherited") ?? "{}") };
}
