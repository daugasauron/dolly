// The page's saves, where the recipe has REQUIRES HOST snapshot@0. A save is the whole sandbox, a key given with /login too,
// in this browser. The page saves by itself, after each answer, only where the person said so after reading that, and until
// they stop it. It asks at the first press of Save, or from the start with <footer id="saves" data-ask> in index.html.
//   the plain address   opens the newest save of this sandbox
//   ?session=NAME       opens that one
//   ?new                starts afresh
//   ?recover=NAME       starts afresh, with that save's files in /workspace/recovered-NAME
import { imageDefinition } from "./dolly/page/images.mjs";
import { sha256 } from "./dolly/page/static-asset.mjs";
import { deleteStoredSession, listStoredSessions, loadOtherVersionsSession, loadStoredSession, validSessionName } from "./dolly/host/snapshot/session-store.mjs";

const bar = document.querySelector("#saves"), button = bar.querySelector("button"), status = bar.querySelector("[role=status]");
// An offer is a link where it has an address, and a button where it has something to do.
const say = (text, ...offers) => status.replaceChildren(text, ...offers.flatMap(([words, what]) => [" ", typeof what === "string"
  ? Object.assign(document.createElement("a"), { href: what, textContent: words }) : Object.assign(document.createElement("button"), { onclick: what, textContent: words })]));
const take = name => ["Take its files into a fresh start", `?recover=${encodeURIComponent(name)}`];

export async function openSaves(image, files) {
  bar.hidden = false;
  const query = new URLSearchParams(location.search), stored = await listStoredSessions();
  const newest = stored.filter(save => save.image === image).sort((left, right) => right.updatedAt - left.updatedAt)[0]?.name;
  // What each save was made from: the page's files and the image's recipe, both by digest.
  const place = `${image} saves`, madeFrom = JSON.parse(localStorage.getItem(place) ?? "{}");
  const parts = Object.keys(files).sort().flatMap(path => [path, "\0", files[path], "\0"]);
  const digest = await sha256(await new Blob(parts).arrayBuffer());
  // A save of an earlier version of Dolly does not open in this one, but its files come along.
  const earlier = async name => validSessionName(name) && await loadOtherVersionsSession(name) !== null;
  let session = query.get("session") ?? undefined, recover = session ? undefined : query.get("recover") ?? undefined, missing;
  if (!session && !recover && !query.has("new")) session = newest;
  if (!session && !recover && !query.has("new")) for (const name of Object.keys(madeFrom)) if (await earlier(name)) recover = name;
  if (session && !stored.some(({ name }) => name === session)) [recover, session] = [session, undefined];
  if (recover && !stored.some(({ name }) => name === recover) && !await earlier(recover)) [missing, recover] = [recover, undefined];

  let dolly, last, cost = 2_500, busy = Date.now(), blocked = false, requests, shown, asking = false, deleted, savedRequests = 0;
  const alone = `${image} saves by itself`, byItself = () => localStorage.getItem(alone) !== null;
  const saving = () => ["capturing", "compressing", "storing"].includes(document.documentElement.dataset.sessionStatus);
  async function save(options) {
    const began = Date.now();
    savedRequests = dolly.httpCompletedRequestCount;
    let free = image;
    if (!dolly.sessionName) for (let count = 2; await loadStoredSession(free); count++) free = `${image}-${count}`;
    blocked = !await dolly.saveSession(dolly.sessionName ?? free, options).catch(() => null);
    last = Date.now();
    if (!blocked) cost = last - began;
  }
  const once = () => { asking = false; void save(); }, stop = () => localStorage.removeItem(alone);
  function ask() {
    asking = true;
    say("A save keeps the whole sandbox in this browser, not encrypted: the files, the conversation, and a key typed into /login. " +
      "Whoever uses this browser can open it.", ["Save after each answer", () => { localStorage.setItem(alone, ""); once(); }], ["Save once", () => { stop(); once(); }],
      ["Cancel", () => { asking = false; shown = undefined; }]);
  }
  async function remove() {
    const name = dolly.sessionName;
    if (!confirm(`Delete the save ${name} from this browser? What is open here goes on until the page closes.`)) return;
    stop();
    await deleteStoredSession(name);
    deleted = name;
    history.replaceState(null, "", location.pathname);
  }
  function started(sandbox) {
    dolly = sandbox;
    const made = `${digest} ${imageDefinition(image).sha256}`, from = session ? madeFrom[session] : made;
    const opened = missing ? [`Nothing is saved as ${missing} in this browser: the save was not finished, or its data was cleared. A fresh start.`, ...newest ? [[`Open ${newest}`, "?"]] : []]
      : recover ? [`The files saved as ${recover} are in ${dolly.recovered}. Save to keep them here.`]
      : session && from && from !== made ? [`Opened ${session}. This page has a newer version, which your save does not have.`, take(session)]
      : [session ? `Opened ${session}.` : "Nothing is saved until you press Save."];
    last = Date.now();
    savedRequests = dolly.httpCompletedRequestCount;
    if (bar.dataset.ask !== undefined && !session && !byItself()) ask();
    button.addEventListener("click", () => dolly.sessionName && !deleted ? save() : ask());
    for (const event of ["keydown", "pointerdown", "pointermove", "wheel"]) addEventListener(event, () => { busy = Date.now(); }, { capture: true, passive: true });
    // Programs wait while a save reads their files, and an upload would too. So a save takes a moment when nobody types, no
    // window is open and the agent asks nothing: after an answer, and else a fiftieth of the time at most, more only where
    // that would leave over two and a half minutes unsaved; past twice that wait it saves all the same. After one that
    // failed only the person's own goes on: the page's corner says why.
    setInterval(() => {
      const time = Date.now(), waited = (time - last) / Math.max(10 * cost, Math.min(50 * cost, 150_000)), name = dolly.sessionName;
      if (dolly.httpActive || dolly.httpCompletedRequestCount !== requests) busy = time;
      requests = dolly.httpCompletedRequestCount;
      if (name && from && madeFrom[name] !== from) {
        madeFrom[name] = from;
        localStorage.setItem(place, JSON.stringify(madeFrom));
      }
      const answered = requests !== savedRequests, quiet = time - busy > cost, due = answered && time - last > 3 * cost || waited > 1;
      if (byItself() && !asking && (name || answered) && !saving() && !blocked && dolly.sessionUnsaved && !document.querySelector("dialog[open]") &&
        (quiet && due || waited > 2)) void save({ quiet: true });
      const state = document.documentElement.dataset.sessionStatus;
      if (saving()) deleted = undefined;
      const offers = byItself() ? [["Stop saving by itself", stop], ["Delete this save", remove]] : [["Save after each answer", ask], ["Delete this save", remove]];
      const words = saving() ? ["Saving. Leave this page open until it says Saved."] : deleted ? [`${deleted} is deleted. Nothing here is saved.`] : state === "failed" ? ["Not saved."]
        : state === "saved" ? [!dolly.sessionUnsaved ? `Saved as ${name}, in this browser.` : byItself() ? `Saved as ${name}. What changed since is saved after the next answer, or now with Save.`
          : `Saved as ${name}. What changed since is not saved.`, ...offers] : session ? [...opened, ...offers]
          : byItself() && !missing && !recover ? ["Saves by itself in this browser, after each answer.", offers[0]] : opened;
      const now = words.flat().join();
      if (!asking && now !== shown) say(...words), shown = now;
    }, 500);
    // The browser asks before what no save has goes with the page, and while one is being made.
    addEventListener("beforeunload", event => { if (saving() || dolly.sessionUnsaved) event.preventDefault(); });
  }
  const failed = error => say(`${session ?? recover ?? "The sandbox"} did not open: ${error.message}${session ? " It is still kept." : ""}`, ...session ? [take(session)] : [], ["Start afresh", "?new"]);
  return { opens: { session, recover }, started, failed };
}
