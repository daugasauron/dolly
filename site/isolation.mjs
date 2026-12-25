// Whether this page may have shared memory. A host that sends no isolation headers has them from
// the site's service worker, which controls a page from its next load: that load is made here, once.
import { inWords } from "../page/refused-storage.mjs";

const assets = new URL("../", import.meta.url);

// Resolves once the page is isolated, throws where it cannot be, and stays pending while it reloads.
export async function isolated() {
  if (crossOriginIsolated) {
    try { sessionStorage.removeItem("dolly-isolation-retry"); } catch {} // No storage, no mark.
    return;
  }
  if (!("serviceWorker" in navigator)) throw new Error("Dolly requires cross-origin isolation and service workers are unavailable.");
  await navigator.serviceWorker.register(new URL("coi-serviceworker.js", assets), { scope: assets.pathname }).catch(error => {
    throw new Error(`Dolly needs a service worker on this host, which sends no isolation headers, and ${inWords(error).message}`);
  });
  if (navigator.serviceWorker.controller) {
    if (sessionStorage.getItem("dolly-isolation-retry") === "1") throw new Error("Dolly could not establish cross-origin isolation.");
    sessionStorage.setItem("dolly-isolation-retry", "1");
  } else await navigator.serviceWorker.ready;
  location.reload();
  return new Promise(() => {});
}
