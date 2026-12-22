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

// The project and Pi's skills: workspace/ is written into /workspace and each
// skills/NAME/ (a SKILL.md and the files it names, Pi's docs/skills.md) into Pi's
// skills at each boot. dolly-build lists their files in workspace.json and skills.json
// beside this page. Pi's tools can read these files; they are not for secrets.
const files = {};
for (const [tree, directory] of [["workspace", "/workspace"], ["skills", "/home/dolly/.pi/agent/skills"]]) {
  const listing = await fetch(`./${tree}.json`);
  if (!listing.ok) throw new Error(`${tree}.json must list the files under ${tree}/, as dolly-build writes it`);
  await Promise.all((await listing.json()).map(async path => {
    const url = `./${tree}/${path.split("/").map(encodeURIComponent).join("/")}`;
    files[`${directory}/${path}`] = new Uint8Array(await (await fetch(url)).arrayBuffer());
  }));
}
// The sandbox's colours, all in theme.json: Pi's theme (Pi's docs/themes.md), written
// over the image's, whose background, text, accent and muted the terminal and the
// popups take too (docs/embedding.md in @daugasauron/dolly).
const theme = await (await fetch("./theme.json")).text();
files["/home/dolly/.pi/agent/themes/dolly.json"] = theme;
const { vars } = JSON.parse(theme), look = document.querySelector("#dolly").style;
look.setProperty("--dolly-background", vars.background);
look.setProperty("--dolly-color", vars.text);
look.setProperty("--dolly-accent", vars.accent);
look.setProperty("--dolly-display-palette-8", vars.muted);

// The work is kept in this browser when it is saved: Save below, or Ctrl+Shift+S. The address then
// names the save (?session=NAME), and the page without one opens the last save, unless ?new asks for
// a fresh start. A save opens on the version of Dolly that made it alone: after an update the page offers
// a fresh start with its files (?recover=NAME), which has the site's new programs and instructions too.
const kept = "corp-workspace-session", status = document.querySelector("#status");
const query = new URLSearchParams(location.search);
const recover = query.has("session") ? undefined : query.get("recover") ?? undefined;
const session = recover ? undefined : query.get("session") ?? (query.has("new") ? undefined : localStorage.getItem(kept) ?? undefined);
const say = text => { status.textContent = text; };
// The requests the sandbox may make are the HTTP rows of the recipe, which boot() applies.
let dolly;
try {
  dolly = await boot(document.querySelector("#dolly"), { images, image, modules, files, session, recover });
} catch (error) {
  say(session ? `The work saved as ${session} did not open: ${error.message} It is still kept. ` : `${error.message} `);
  document.querySelector("#fresh").hidden = false;
  if (session) Object.assign(document.querySelector("#recover"), { hidden: false, href: `?recover=${encodeURIComponent(session)}` });
  throw error;
}
say(session ? `Opened what you saved as ${session}.` : recover
  ? `The files you saved as ${recover} are in the folder recovered-${recover}. Save to keep them here.` : "Not saved yet.");
let last = Date.now();
async function save(name) {
  say("Saving...");
  let why = "";
  const saved = await dolly.saveSession(name).catch(error => { why = ` ${error.message}`; return null; });
  if (saved) localStorage.setItem(kept, saved);
  last = Date.now();
  say(saved ? `Saved at ${new Date(last).toLocaleTimeString()}, in this browser.` : `Not saved.${why}`);
}
document.querySelector("#save").addEventListener("click", () => save(dolly.sessionName ?? `work-${new Date().toISOString().slice(0, 10)}`));
// Work saved once is saved again as the person turns to another tab or window over this one, at most
// every five minutes: every program waits while a save reads the files, so not under their hands.
document.addEventListener("visibilitychange", () => {
  if (document.hidden && dolly.sessionName && dolly.sessionUnsaved && Date.now() - last > 5 * 60_000) void save(dolly.sessionName);
});
// Leaving asks first, always: what changed since the last save would go with the tab.
addEventListener("beforeunload", event => event.preventDefault());
