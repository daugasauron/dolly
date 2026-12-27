// A page of one's own after an update: a save that an earlier version of Dolly made does not open there
// any more, but recover takes its files into the page's new image, beside what the page itself brings
// (a restored session keeps the old files of that kind), and saves again under the name.
import assert from "node:assert/strict";
import { browserTest } from "./browser.mjs";

const page = `<!doctype html><meta charset="utf-8"><main id="dolly" style="position:fixed;inset:0"></main><script type="module">
import { boot } from "/page/browser.mjs";
const { images } = await (await fetch("/dist/dolly-images.json")).json(), query = new URLSearchParams(location.search);
const needed = new Set([...images.find(({ image }) => image === "system").hostRequirements, "snapshot@0"]);
try {
  window.dolly = await boot(document.querySelector("#dolly"), { images: location.origin, image: "system",
    modules: [...needed].map(name => new URL("/host/" + name.replace(/@.*/, "") + "/module.json", location.href).href),
    files: { "/workspace/instructions": query.get("site") + "\\n" },
    session: query.get("session") ?? undefined, recover: query.get("recover") ?? undefined });
  document.title = "ready";
} catch (error) { document.title = "failed: " + error.message; }
</script>`;

await browserTest("session on a page of one's own", { image: "system", timeout: 240_000, server: { handle: (request, response, path, headers) => {
  if (path !== "/fixture/own.html") return false;
  response.writeHead(200, { ...headers, "content-type": "text/html" }).end(page);
  return true;
} } }, async ({ browser, server }) => {
  const context = await browser.newContext(), tab = await context.newPage(), name = `own-${Date.now()}`;
  tab.setDefaultTimeout(60_000);
  tab.on("dialog", dialog => void dialog.accept());
  const open = async query => {
    await tab.goto(`${server.origin}/fixture/own.html?${new URLSearchParams(query)}`);
    await tab.waitForFunction(() => /^(ready|failed)/.test(document.title));
    if (await tab.title() === "ready") await tab.evaluate(() => dolly.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/, "shell"));
    return tab.title();
  };
  const submit = command => tab.evaluate(command => dolly.submit(command), command);

  assert.equal(await open({ site: "first" }), "ready");
  assert.equal(await submit("mkdir -p ~/notes && echo kept > ~/notes/plan && echo mine > /workspace/work"), 0);
  assert.equal(await tab.evaluate(name => dolly.saveSession(name), name), name);
  // The save as an earlier version's page left it: in that version's database, of that version's build.
  await tab.evaluate(async name => {
    const open = (database, version) => new Promise((done, failed) => {
      const request = indexedDB.open(database, version);
      request.onupgradeneeded = () => request.result.createObjectStore("sessions", { keyPath: "name" });
      request.onsuccess = () => done(request.result);
      request.onerror = () => failed(request.error);
    });
    const { loadStoredSession, deleteStoredSession } = await import("/host/snapshot/session-store.mjs");
    const save = await loadStoredSession(name);
    const older = await open("dolly-sessions-v0.0.1", 1), saves = older.transaction("sessions", "readwrite");
    saves.objectStore("sessions").put({ ...save, buildId: "an-older-build" });
    await new Promise((done, failed) => { saves.oncomplete = done; saves.onabort = () => failed(saves.error); });
    older.close();
    await deleteStoredSession(name);
  }, name);

  assert.match(await open({ site: "second", session: name }), /^failed: .*another version/);
  assert.equal(await open({ site: "second", recover: name }), "ready");
  assert.equal(await submit(`cd /workspace/recovered-${name} && grep -qx kept home/dolly/notes/plan && grep -qx mine workspace/work`), 0);
  assert.equal(await submit("grep -qx second /workspace/instructions && test ! -e /workspace/work"), 0);
  // The page is told of the files once all of them are there.
  assert.equal(await tab.evaluate(() => dolly.recovered), `/workspace/recovered-${name}`);
  // The new version's own save of that name, and the older one still there.
  assert.equal(await tab.evaluate(name => dolly.saveSession(name), name), name);
  assert.equal(await open({ site: "third", session: name }), "ready");
  assert.equal(await submit(`grep -qx second /workspace/instructions && test -e /workspace/recovered-${name}/workspace/work`), 0);
  assert.ok((await tab.evaluate(() => indexedDB.databases())).some(({ name }) => name === "dolly-sessions-v0.0.1"));
  assert.equal(await tab.evaluate(() => dolly.recovered), undefined);
  // A save cut short, whose first files came: none counts. (Its bytes read out: Firefox stores a part of a stored
  // Blob as the whole.)
  await tab.evaluate(async name => {
    const { loadOtherVersionsSession } = await import("/host/snapshot/session-store.mjs"), save = await loadOtherVersionsSession(name);
    const bytes = new Blob([await save.bytes.slice(0, save.bytes.size - 1000).arrayBuffer()]);
    const database = await new Promise((done, failed) => Object.assign(indexedDB.open("dolly-sessions-v0.0.1"), { onsuccess: event => done(event.target.result), onerror: failed }));
    const saves = database.transaction("sessions", "readwrite");
    saves.objectStore("sessions").put({ ...save, name: "cut", bytes });
    await new Promise((done, failed) => Object.assign(saves, { oncomplete: done, onabort: failed }));
    database.close();
  }, name);
  assert.match(await open({ site: "third", recover: "cut" }), /^failed: /);
  assert.match(await open({ site: "third", recover: "nothing" }), /^failed: .*was not found/);
});
