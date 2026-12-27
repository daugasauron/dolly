// The page's saves, where the recipe has REQUIRES HOST snapshot@0. A save is the whole sandbox, a key given with /login too,
// in this browser. The page saves by itself, after each answer, only where the person said so after reading that, and until
// they stop it. It asks at the first press of Save, or from the start with <footer id="saves" data-ask> in index.html.
//   the plain address   opens the newest save of this sandbox
//   ?session=NAME       opens that one
//   ?new                starts afresh
//   ?recover=NAME       starts afresh, with that save's files in /workspace/recovered-NAME
import { imageDefinition } from "./dolly/page/images.mjs";
import { sha256 } from "./dolly/page/static-asset.mjs";
import { DOLLY_VERSION } from "./dolly/page/version.mjs";
import { listStoredSessions, loadStoredSession } from "./dolly/host/snapshot/session-store.mjs";

const bar = document.querySelector("#saves"), button = bar.querySelector("button"), status = bar.querySelector("[role=status]");
// A press on this line leaves the keyboard where it was, with the program.
bar.addEventListener("mousedown", event => event.preventDefault());
// An offer is a link where it has an address, and a button where it has something to do.
const say = (text, ...offers) => status.replaceChildren(text, ...offers.flatMap(([words, what]) => [" ", typeof what === "string"
  ? Object.assign(document.createElement("a"), { href: what, textContent: words }) : Object.assign(document.createElement("button"), { onclick: what, textContent: words })]));
const take = (name, words = "Take its files into a fresh start") => [words, `?recover=${encodeURIComponent(name)}`];

// Each version of Dolly has a database of its own for its saves (session-store.mjs). This one opens only its own, but can
// take the files of the others', and deletes a save wherever it is.
const PREFIX = "dolly-sessions-v", OURS = PREFIX + DOLLY_VERSION;
const databases = async () => (await indexedDB.databases()).map(({ name }) => name).filter(name => name.startsWith(PREFIX));
async function within(database, mode, work) {
  const opened = await new Promise((resolve, reject) => Object.assign(indexedDB.open(database), { onsuccess: event => resolve(event.target.result), onerror: event => reject(event.target.error) }));
  try {
    const active = opened.transaction("sessions", mode, { durability: "strict" }), request = work(active.objectStore("sessions"));
    return await new Promise((resolve, reject) => Object.assign(active, { oncomplete: () => resolve(request.result), onabort: () => reject(active.error) }));
  } finally { opened.close(); }
}
const newestFirst = (left, right) => right.updatedAt - left.updatedAt;
const everyVersionsSaves = async image => (await Promise.all((await databases()).map(async database =>
  (await within(database, "readonly", saves => saves.getAll()).catch(() => [])).filter(save => save.image === image).map(({ name, updatedAt }) => ({ name, updatedAt, database })))))
  .flat().sort(newestFirst);

export async function openSaves(image, files) {
  bar.hidden = false;
  const query = new URLSearchParams(location.search), place = `${image} saves`;
  let stored, older, madeFrom; // madeFrom: what each save was made from, the page's files and the image's recipe, both by digest
  try {
    stored = await listStoredSessions();
    older = (await everyVersionsSaves(image)).filter(save => save.database !== OURS && !stored.some(({ name }) => name === save.name));
    madeFrom = JSON.parse(localStorage.getItem(place) ?? "{}");
  } catch {
    for (const offer of bar.querySelectorAll("button, a")) offer.remove();
    const words = "This browser keeps no data for this page: nothing here can be saved.";
    say(words);
    return { opens: {}, started() {}, failed(error) { say(`The sandbox did not open: ${error.message}. ${words}`); } };
  }
  const newest = stored.filter(save => save.image === image).sort(newestFirst)[0], earlier = [...new Set(older.map(({ name }) => name))];
  const parts = Object.keys(files).sort().flatMap(path => [path, "\0", files[path], "\0"]);
  const digest = await sha256(await new Blob(parts).arrayBuffer());
  let session = query.get("session") ?? undefined, recover = session ? undefined : query.get("recover") ?? undefined, missing;
  if (!session && !recover && !query.has("new")) [session, recover] = [newest?.name, newest ? undefined : earlier[0]];
  if (session && !stored.some(({ name }) => name === session)) [recover, session] = [session, undefined];
  if (recover && !stored.some(({ name }) => name === recover) && !earlier.includes(recover)) [missing, recover] = [recover, undefined];

  let dolly, last, cost = 2_500, busy = Date.now(), requests, shown, asking = false, deleted, told, failure, savedRequests = 0;
  const alone = `${image} saves by itself`, byItself = () => localStorage.getItem(alone) !== null;
  const saving = () => ["capturing", "compressing", "storing"].includes(document.documentElement.dataset.sessionStatus);
  async function save(options) {
    const began = Date.now();
    savedRequests = dolly.httpCompletedRequestCount;
    deleted = told = failure = undefined;
    try {
      let free = image;
      if (!dolly.sessionName) for (let count = 2; await loadStoredSession(free); count++) free = `${image}-${count}`;
      if (await dolly.saveSession(dolly.sessionName ?? free, options)) cost = Date.now() - began;
    } catch (error) { failure = `Not saved: ${error.message}.${byItself() ? " It is not tried again before you press Save." : ""}`; }
    last = Date.now();
  }
  const once = () => { asking = false; void save(); }, stop = () => localStorage.removeItem(alone);
  function ask() {
    asking = true;
    say("A save keeps files, conversation and a key typed into /login in this browser, not encrypted: whoever uses it can open them.",
      ["Save after each answer", () => { localStorage.setItem(alone, ""); once(); }], ["Once", () => { stop(); once(); }],
      ["No", () => { asking = false; shown = undefined; }]);
  }
  async function remove(name) {
    if (!confirm(`Delete the save ${name} from this browser? What is open here goes on until the page closes.`)) return;
    stop();
    const left = [], erase = saves => {
      const found = saves.get(name);
      found.onsuccess = () => { if (found.result?.image === image) saves.delete(name); };
      return found;
    };
    const byHand = "Clear this site's data in the browser to delete it.";
    let kept;
    try {
      for (const database of await databases()) await within(database, "readwrite", erase).catch(() => left.push(database));
      kept = [...new Set((await everyVersionsSaves(image)).map(save => save.name))].filter(other => other !== name);
    } catch (error) { told = [`${name} may still be saved: ${error.message}. ${byHand}`]; return; }
    const others = kept.map(other => [`Delete ${other}`, () => remove(other)]), still = kept.length ? `Still saved here: ${kept.join(", ")}.` : "Nothing here is saved.";
    told = left.length ? [`${name} is still among the saves of Dolly ${left.map(database => database.slice(PREFIX.length)).join(", ")}. ${byHand}`, ...others] : [`${name} is deleted. ${still}`, ...others];
    if (left.includes(OURS)) return;
    if (name === dolly.sessionName) deleted = true;
    delete madeFrom[name];
    localStorage.setItem(place, JSON.stringify(madeFrom));
    if (name === (dolly.sessionName ?? recover)) history.replaceState(null, "", location.pathname);
  }
  function started(sandbox) {
    dolly = sandbox;
    const made = `${digest} ${imageDefinition(image).sha256}`, from = session ? madeFrom[session] : made;
    const behind = session && from && from !== made, opens = stored.find(({ name }) => name === session), later = opens && older.find(save => save.updatedAt > opens.updatedAt)?.name;
    const opened = missing ? [`Nothing is saved as ${missing} in this browser: the save was not finished, or its data was cleared. A fresh start.`, ...newest ? [[`Open ${newest.name}`, "?"]] : []]
      : recover ? [`The files ${earlier.includes(recover) ? "an earlier version of Dolly saved" : "saved"} as ${recover} are in ${dolly.recovered}. A key typed into /login may be among them. Save to keep them here.`,
        ...earlier.includes(recover) ? [["Delete that save", () => remove(recover)]] : [], ...earlier.filter(name => name !== recover).map(name => take(name, `Take the files of ${name}`))]
      : session ? [`Opened ${session}.${behind ? " This page has a newer version, which your save does not have." : ""}${later ? ` An earlier version of Dolly saved ${later} after it.` : ""}`,
        ...behind ? [take(session)] : [], ...later ? [take(later, `Take the files of ${later}`)] : []] : ["Nothing is saved until you press Save."];
    last = Date.now();
    savedRequests = dolly.httpCompletedRequestCount;
    if (bar.dataset.ask !== undefined && !session && !recover && !missing && !byItself()) ask();
    button.addEventListener("click", () => dolly.sessionName && !deleted ? save() : ask());
    for (const event of ["keydown", "pointerdown", "pointermove", "wheel"]) addEventListener(event, () => { busy = Date.now(); }, { capture: true, passive: true });
    // Programs wait while a save reads their files, and an upload would too. So a save takes a moment when nobody types, no
    // window is open and the agent asks nothing: after an answer, and else a fiftieth of the time at most, more only where
    // that would leave over two and a half minutes unsaved; past twice that wait it saves all the same. After one that
    // failed it says so, and only the person's own goes on.
    setInterval(() => {
      const time = Date.now(), waited = (time - last) / Math.max(10 * cost, Math.min(50 * cost, 150_000)), name = dolly.sessionName;
      if (dolly.httpActive || dolly.httpCompletedRequestCount !== requests) busy = time;
      requests = dolly.httpCompletedRequestCount;
      if (name && !deleted && from && madeFrom[name] !== from) {
        madeFrom[name] = from;
        localStorage.setItem(place, JSON.stringify(madeFrom));
      }
      const answered = requests !== savedRequests, quiet = time - busy > cost, due = answered && time - last > 3 * cost || waited > 1;
      const state = document.documentElement.dataset.sessionStatus;
      if (byItself() && !asking && (name || answered) && !saving() && !told && !failure && state !== "failed" && dolly.sessionUnsaved && !document.querySelector("dialog[open]") &&
        (quiet && due || waited > 2)) void save({ quiet: true });
      if (saving()) deleted = told = failure = undefined;
      const erase = ["Delete this save", () => remove(name)], offers = byItself() ? [["Stop saving by itself", stop], erase] : [["Save after each answer", ask], erase];
      const words = saving() ? ["Saving. Leave this page open until it says Saved."] : told ?? (failure || state === "failed" ? [failure ?? "Not saved.", ...name && !deleted ? offers : []]
        : state === "saved" ? [!dolly.sessionUnsaved ? `Saved as ${name}, in this browser.` : byItself() ? `Saved as ${name}. What changed since is saved after the next answer, or now with Save.`
          : `Saved as ${name}. What changed since is not saved.`, ...offers] : session ? [...opened, ...offers]
          : byItself() && !missing && !recover ? ["Saves by itself in this browser, after each answer.", offers[0]] : opened);
      const now = words.flat().join();
      if (!asking && now !== shown) say(...words), shown = now;
    }, 500);
    // The browser asks before what no save has goes with the page, and while one is being made.
    addEventListener("beforeunload", event => { if (saving() || dolly.sessionUnsaved) event.preventDefault(); });
  }
  const failed = error => say(`${session ?? recover ?? "The sandbox"} did not open: ${error.message}${session ? " It is still kept." : ""}`, ...session ? [take(session)] : [], ["Start afresh", "?new"]);
  return { opens: { session, recover }, started, failed };
}
