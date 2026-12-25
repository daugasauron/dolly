// The page's saves, where the recipe has REQUIRES HOST snapshot@0. A save is the whole sandbox, a key given with /login too,
// in this browser. The first is the person's own, with Save or Ctrl+Shift+S; from then on the page saves by itself.
//   the plain address   opens the newest save of this sandbox
//   ?session=NAME       opens that one
//   ?new                starts afresh
//   ?recover=NAME       starts afresh, with that save's files in /workspace/recovered-NAME
import { imageDefinition } from "./dolly/page/images.mjs";
import { sha256 } from "./dolly/page/static-asset.mjs";
import { listStoredSessions, loadOtherVersionsSession, loadStoredSession, validSessionName } from "./dolly/host/snapshot/session-store.mjs";

const bar = document.querySelector("#saves"), button = bar.querySelector("button"), status = bar.querySelector("[role=status]");
const say = (text, ...links) => status.replaceChildren(text, ...links.flatMap(([words, href]) => [" ", Object.assign(document.createElement("a"), { href, textContent: words })]));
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

  let dolly, last, cost = 2_500, busy = Date.now(), blocked = false, requests, shown;
  const saving = () => ["capturing", "compressing", "storing"].includes(document.documentElement.dataset.sessionStatus);
  async function save(options) {
    const began = Date.now();
    let free = image;
    if (!dolly.sessionName) for (let count = 2; await loadStoredSession(free); count++) free = `${image}-${count}`;
    blocked = !await dolly.saveSession(dolly.sessionName ?? free, options).catch(() => null);
    last = Date.now();
    if (!blocked) cost = last - began;
  }
  function started(sandbox) {
    dolly = sandbox;
    const now = `${digest} ${imageDefinition(image).sha256}`, from = session ? madeFrom[session] : now;
    const opened = missing ? [`Nothing is saved as ${missing} in this browser: the save was not finished, or its data was cleared. A fresh start.`, ...newest ? [[`Open ${newest}`, "?"]] : []]
      : recover ? [`The files saved as ${recover} are in ${dolly.recovered}. Save to keep them here.`]
      : session && from && from !== now ? [`Opened ${session}. This page has a newer version, which your save does not have.`, take(session)]
      : [session ? `Opened ${session}.` : "Not saved yet."];
    last = Date.now();
    button.addEventListener("click", () => save());
    for (const event of ["keydown", "pointerdown", "pointermove", "wheel"]) addEventListener(event, () => { busy = Date.now(); }, { capture: true, passive: true });
    // Programs that write files wait while a save reads them: it takes a fiftieth of the time at most, more only where that
    // would leave over two and a half minutes unsaved, and a moment when nobody types and the agent asks nothing; past twice
    // that wait it saves all the same. After one that failed only the person's own goes on: the page's corner says why.
    setInterval(() => {
      const time = Date.now(), waited = (time - last) / Math.max(10 * cost, Math.min(50 * cost, 150_000)), name = dolly.sessionName;
      if (dolly.httpActive || dolly.httpCompletedRequestCount !== requests) busy = time;
      requests = dolly.httpCompletedRequestCount;
      if (name && from && madeFrom[name] !== from) {
        madeFrom[name] = from;
        localStorage.setItem(place, JSON.stringify(madeFrom));
      }
      if (name && !saving() && !blocked && dolly.sessionUnsaved && (waited > 2 || waited > 1 && time - busy > cost)) void save({ quiet: true });
      const state = document.documentElement.dataset.sessionStatus;
      const words = saving() ? ["Saving. Leave this page open until it says Saved."] : state === "failed" ? ["Not saved."]
        : state === "saved" ? [dolly.sessionUnsaved ? `Saved as ${name}. What changed since is saved in a few minutes, or now with Save.` : `Saved as ${name}, in this browser.`] : opened;
      if (words[0] !== shown) say(...words), [shown] = words;
    }, 500);
    // The browser asks before what no save has goes with the page, and while one is being made.
    addEventListener("beforeunload", event => { if (saving() || dolly.sessionUnsaved) event.preventDefault(); });
  }
  const failed = error => say(`${session ?? recover ?? "The sandbox"} did not open: ${error.message}${session ? " It is still kept." : ""}`, ...session ? [take(session)] : [], ["Start afresh", "?new"]);
  return { opens: { session, recover }, started, failed };
}
