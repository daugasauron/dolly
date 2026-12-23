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

// The work is kept in this browser when it is saved: Save below, or Ctrl+Shift+S. The address then
// names the save (?session=NAME), and the page without one opens the last save, unless ?new asks for
// a fresh start. A save opens on the version of Dolly that made it alone: after an update the page offers
// a fresh start with its files (?recover=NAME), which has the site's new programs and instructions too.
const kept = "corp-workspace-session", status = document.querySelector("#status");
const query = new URLSearchParams(location.search);
// The last save is the newest the browser holds. The name kept beside it reaches the disk some seconds
// later, too late where the browser was killed; it is what names a save of another version of Dolly.
const { listStoredSessions } = await import("./dolly/host/snapshot/session-store.mjs");
const newest = (await listStoredSessions()).sort((left, right) => right.updatedAt - left.updatedAt)[0]?.name;
const recover = query.has("session") ? undefined : query.get("recover") ?? undefined;
const session = recover ? undefined : query.get("session") ?? (query.has("new") ? undefined : newest ?? localStorage.getItem(kept) ?? undefined);
const say = text => { status.textContent = text; };
// A save is the whole filesystem, unencrypted, whatever keys the work put there included, and each version
// of Dolly keeps its own: this removes them all, one that no longer opens too. The page then saves by
// itself again only once the person has saved: blocked, which a save that failed sets as well.
let blocked = false;
const removed = name => new Promise((done, failed) => {
  const request = indexedDB.deleteDatabase(name);
  request.addEventListener("success", done);
  request.addEventListener("error", () => failed(request.error));
  request.addEventListener("blocked", () => failed(new Error("another tab is using them; close it first")));
});
document.querySelector("#forget").addEventListener("click", async () => {
  if (!confirm("Delete all work saved in this browser for this site? What is open here stays until you close the tab, and is not saved again unless you press Save.")) return;
  // A save under way would come after the deletion.
  if (["capturing", "compressing", "storing"].includes(document.documentElement.dataset.sessionStatus)) return say("Nothing deleted: a save is being made. Try again in a moment.");
  blocked = true;
  try {
    const saves = (await indexedDB.databases()).filter(({ name }) => name.startsWith("dolly-sessions-v"));
    await Promise.all(saves.map(({ name }) => removed(name)));
    localStorage.removeItem(kept);
    history.replaceState(null, "", location.pathname);
    document.querySelector("#recover").hidden = true;
    say("Nothing is saved in this browser.");
  } catch (error) { say(`Not all of it was deleted: ${error.message}.`); }
});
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
say(session ? `Opened what you saved as ${session}.` : dolly.recovered
  ? `The files you saved as ${recover} are in the folder ${dolly.recovered}. Save to keep them here.` : "Not saved yet.");
// What a save cost, which the times below follow from: until one is made, what the workspace's first takes.
let last = Date.now(), cost = 2_500, busy = last;
async function save(name, options) {
  if (!options) say("Saving...");
  const began = performance.now();
  let why = "";
  const saved = await dolly.saveSession(name, options).catch(error => { why = ` ${error.message}.`; return null; });
  last = Date.now();
  blocked = !saved;
  if (saved) {
    cost = performance.now() - began;
    localStorage.setItem(kept, saved);
  }
  say(saved ? `Saved at ${new Date(last).toLocaleTimeString()}, in this browser.` : `Not saved.${why}`);
}
const name = () => dolly.sessionName ?? `work-${new Date().toISOString().slice(0, 16).replace(/[T:]/g, "-")}`;
document.querySelector("#save").addEventListener("click", () => save(name()));

// The page saves by itself what changed since the last save. Programs that write files wait while a save
// reads them, nothing else does; so it takes a fiftieth of the time, more where that would be longer than
// two and a half minutes, and never over a tenth; and a moment when nobody typed or pointed and no request
// of the agent's ran for as long as a save takes. Where no such moment comes in twice that wait it saves
// all the same: five minutes of work are lost at most, unless a save takes over fifteen seconds. After a save that failed only the person's own
// goes on: another tab's work is in the way, or the browser is full.
for (const event of ["keydown", "pointerdown", "pointermove", "wheel"]) addEventListener(event, () => { busy = Date.now(); }, { capture: true, passive: true });
let requests = 0;
setInterval(() => {
  const now = Date.now(), count = dolly.httpCompletedRequestCount;
  if (dolly.httpActive || count !== requests) busy = now;
  requests = count;
  const waited = (now - last) / Math.max(10 * cost, Math.min(50 * cost, 150_000));
  if (!blocked && dolly.sessionUnsaved && (waited > 2 || waited > 1 && now - busy > cost)) {
    last = now;
    void save(name(), { quiet: true });
  }
}, 500);
// Leaving asks first, always: what changed since the last save would go with the tab.
addEventListener("beforeunload", event => event.preventDefault());
