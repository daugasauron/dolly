// Dolly needs cross-origin isolation. Where the host sends no COOP and COEP
// headers, coi-serviceworker.js adds them: the page registers it and loads again
// under it, once; boot() says so if that did not isolate it.
if (!crossOriginIsolated && navigator.serviceWorker && !sessionStorage.getItem("dolly-isolation-retry")) {
  sessionStorage.setItem("dolly-isolation-retry", "1");
  await navigator.serviceWorker.register("./coi-serviceworker.js");
  await navigator.serviceWorker.ready;
  location.reload();
  await new Promise(() => {});
}
sessionStorage.removeItem("dolly-isolation-retry");
const { boot } = await import("./dolly/page/browser.mjs");
const { images, image, modules } = await import("./image/index.mjs");

// The project, and what Pi reads: workspace/ is written into /workspace, agent/ (AGENTS.md, its
// instructions; models.json, Pi's docs/models.md; extensions/) into Pi's directory and each skills/NAME/ (a SKILL.md and the files it names, Pi's docs/skills.md)
// into its skills at each boot. dolly-build lists their files in workspace.json, agent.json and
// skills.json beside this page. Pi's tools can read these files; they are not for secrets.
const files = {};
for (const [tree, directory] of [["workspace", "/workspace"], ["agent", "/home/dolly/.pi/agent"], ["skills", "/home/dolly/.pi/agent/skills"]]) {
  const listing = await fetch(`./${tree}.json`, { cache: "no-cache" });
  if (!listing.ok) throw new Error(`${tree}.json must list the files under ${tree}/, as dolly-build writes it`);
  await Promise.all((await listing.json()).map(async path => {
    const url = `./${tree}/${path.split("/").map(encodeURIComponent).join("/")}`;
    files[`${directory}/${path}`] = new Uint8Array(await (await fetch(url, { cache: "no-cache" })).arrayBuffer());
  }));
}
// The sandbox's colours, all in theme.json: Pi's theme (Pi's docs/themes.md), written
// over the image's, whose background, text, accent and muted the terminal and the
// popups take too (docs/embedding.md in @daugasauron/dolly).
const theme = await (await fetch("./theme.json", { cache: "no-cache" })).text();
files["/home/dolly/.pi/agent/themes/dolly.json"] = theme;
const { vars } = JSON.parse(theme), look = document.querySelector("#dolly").style;
look.setProperty("--dolly-background", vars.background);
look.setProperty("--dolly-color", vars.text);
look.setProperty("--dolly-accent", vars.accent);
look.setProperty("--dolly-display-palette-8", vars.muted);

// With REQUIRES HOST snapshot@0 in the recipe, the page's Save (Ctrl+Shift+S) keeps the sandbox's
// state in this browser and names it in the address, ?session=NAME: the page then opens that save,
// as it was, in place of a fresh start. A save opens only in the version of Dolly that made it: after an
// update, ?recover=NAME starts afresh with its files in /workspace/recovered-NAME.
const query = new URLSearchParams(location.search), session = query.get("session") ?? undefined, recover = query.get("recover") ?? undefined;
// The requests the sandbox may make are the HTTP rows of the recipe, which boot() applies.
// A host without CORS headers goes through a relay of your own, boot()'s http: { relays }
// (docs/http.md in @daugasauron/dolly). window.dolly is what dolly-build check looks through.
window.dolly = await boot(document.querySelector("#dolly"), { images, image, modules, files, session, recover }).catch(error => {
  if (session) document.body.append(Object.assign(document.createElement("a"), { id: "recover", href: `?recover=${encodeURIComponent(session)}`,
    textContent: `Take the files of ${session} into a fresh start` }));
  throw error;
});
