// A route of the site, the page terminal.html makes for an image (scripts/generate-routes.mjs).
// It has no inline script or style, so a site's Content-Security-Policy needs no
// 'unsafe-inline'; its main element names the image, how it opens and whether it opens the
// saved session, carries the catalog records its session reads where the route runs an image
// from its packs (data-image-records, a JSON list), and may name fewer host modules than the route's (data-modules, names
// separated by spaces) and an HTTP policy and relays other than the site's
// (data-http-policy, data-http-relays: JSON, as boot() takes them; docs/http.md). The links out
// of the page that href@0 offers by name are the site's (data-links, a JSON object of
// NAME: { href, text }, each href a path of the site or a whole URL); an address a program gives is
// offered too; in the front page's own frame they are that page's, as are files it starts with (front.mjs). With data-ask-before-leaving the
// browser asks before the page is left without a save; after the first, snapshot@0 asks for later changes.
import { isolated } from "./isolation.mjs";

const assets = new URL("../", import.meta.url);
const terminal = document.querySelector("#terminal");
// The popup's font file, as a URL a route under any path resolves alike.
terminal.style.setProperty("--dolly-html-font-file", `url("${new URL("dist/IosevkaTerm-SemiBold.woff2", assets)}")`);
const failed = text => {
  terminal.firstElementChild.textContent = `FATAL\n${text}\n`;
  document.documentElement.dataset.dollyStatus = "failed";
};
void import("../page/file-drops.mjs").then(({ refuseDrops }) => refuseDrops(window), () => {});
let ready = false;
try {
  await isolated();
  ready = true;
} catch (error) {
  failed(error.message);
}
if (ready) {
  // The site is an embedding: its route names the host modules it uses (site/site.mjs).
  const { image, mode, loadSession, imageRecords, modules, httpPolicy, httpRelays, links } = terminal.dataset;
  const json = text => text === undefined ? undefined : JSON.parse(text);
  let bootRoute, options;
  try {
    // What the address's fragment names, for a program that opens it: a name and nothing else of the address.
    const named = /^#([a-z0-9-]{1,48})$/.exec(location.hash)?.[1];
    options = { image, mode, files: { ...named && { "/tmp/opened-with": named }, ...window.frameElement?.dollyFiles }, loadSession: loadSession === "true", records: json(imageRecords), images: assets.href, site: assets.href,
      named: modules?.split(" "), http: { policy: json(httpPolicy), relays: json(httpRelays) },
      openLinks: true, links: window.frameElement?.dollyLinks ?? Object.fromEntries(Object.entries(json(links) ?? {}).map(([name, { href, text }]) => [name, { href: new URL(href, assets).href, text }])) };
    ({ bootRoute } = await import("./site.mjs"));
  } catch (error) {
    failed(`Dolly failed to load.\n${error instanceof Error ? error.stack ?? error.message : String(error)}`);
  }
  if (terminal.dataset.askBeforeLeaving !== undefined) addEventListener("beforeunload", event => {
    if (document.documentElement.dataset.session === undefined) event.preventDefault();
  });
  // The route shows its own failure in the terminal.
  if (bootRoute) window.__dolly = await bootRoute(terminal, options).catch(error => console.error(error));
}
