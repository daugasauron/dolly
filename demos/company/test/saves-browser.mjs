// Nobody loses work in an example that saves (open.mjs), the model scripted: work saved once is saved again by itself
// as its tab is left six minutes later; the address opens it again; and after an update of the site, whose version of
// Dolly cannot open it, the page offers a fresh start with its files, which the agent finds and which is saved again.
// Usage, after `npm run build` with packages that hold boot()'s recover and sessionUnsaved (later than 0.1.11):
//   [DOLLY_BROWSER=chromium|firefox] node demos/company/test/saves-browser.mjs [EXAMPLE]
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { scriptedModel } from "../../workspace/test/workspace.mjs";
import { built, openWorkspace, origin } from "./open.mjs";

const example = process.argv[2] ?? "support";
if (!built(example)) {
  console.log(`skipped: needs ${example}'s site, from npm install and npm run build`);
  process.exit(77);
}
const bash = command => ["bash", { command, timeout: 60 }];
const model = await scriptedModel([
  { says: "Note the first", answer: "Noted.", calls: [bash("echo first > /workspace/notes.txt")] },
  { says: "Note the second", answer: "Noted.", calls: [bash("echo second > /workspace/notes.txt")] },
  { says: "Read my notes", answer: "Read.", calls: [bash("cat /workspace/notes.txt")] },
  { says: "Read my earlier notes", answer: "Read.", calls: [bash("cat /workspace/recovered-*/workspace/notes.txt; test -e /workspace/notes.txt; echo \"here $?\"")] },
]);

try {
  for (const browserName of browsers) {
    const at = await openWorkspace(browserName, example, model);
    try {
      await at.open();
      const status = () => at.status.textContent();
      const store = `new URL("dolly/host/snapshot/session-store.mjs", location.href).href`;
      const saves = () => at.page.evaluate(`import(${store}).then(async ({ listStoredSessions }) => (await listStoredSessions()).map(({ name, updatedAt }) => [name, updatedAt]))`);
      const leaveIn = minutes => at.page.evaluate(minutes => {
        const now = Date.now;
        Date.now = () => now() + minutes * 60_000;
        Object.defineProperty(document, "hidden", { configurable: true, value: true });
        document.dispatchEvent(new Event("visibilitychange"));
        delete document.hidden;
        Date.now = now;
      }, minutes);

      await at.say("Note the first");
      await leaveIn(6);
      assert.deepEqual(await saves(), [], "what nobody saved is not saved by itself");
      await at.page.locator("#save").click();
      await at.until("the save never ended", async () => /Saved at/.test(await status()), 180);
      const [[name, first]] = await saves();
      await at.say("Note the second");
      await leaveIn(1);
      assert.deepEqual(await saves(), [[name, first]]);
      await leaveIn(6);
      await at.until("it was never saved by itself", async () => (await saves())[0][1] > first, 180);
      await at.until("the page never said so", async () => /Saved at/.test(await status()));

      const again = async query => {
        await at.renew();
        await at.page.goto(`${origin}/${query}`);
      };
      await again("");
      await at.until("the save never opened", async () => /Opened what you saved/.test(await status()), 180);
      await at.ready();
      assert.equal((await at.say("Read my notes"))[0].trim(), "second");

      // The save as an earlier version's page left it: in that version's database, of that version's build.
      await at.page.evaluate(`import(${store}).then(async ({ loadStoredSession, deleteStoredSession }) => {
        const name = ${JSON.stringify(name)}, save = await loadStoredSession(name);
        const older = await new Promise((done, failed) => {
          const request = indexedDB.open("dolly-sessions-v0.0.1", 1);
          request.onupgradeneeded = () => request.result.createObjectStore("sessions", { keyPath: "name" });
          request.onsuccess = () => done(request.result);
          request.onerror = () => failed(request.error);
        });
        const saves = older.transaction("sessions", "readwrite");
        saves.objectStore("sessions").put({ ...save, buildId: "an-older-build" });
        await new Promise((done, failed) => { saves.oncomplete = done; saves.onabort = () => failed(saves.error); });
        older.close();
        await deleteStoredSession(name);
      })`);
      await again("");
      await at.until("the page never said it cannot open it", async () => /did not open: .*another version/.test(await status()), 180);
      await at.page.getByRole("link", { name: "Take its files into a fresh start" }).click();
      await at.until("the files never came", async () => (await status()).includes(`/workspace/recovered-${name}`), 180);
      await at.ready();
      assert.match((await at.say("Read my earlier notes"))[0], /^second\s+here 1/);
      await at.page.locator("#save").click();
      await at.until("the save never ended", async () => /Saved at/.test(await status()), 180);
      assert.deepEqual((await saves()).map(([name]) => name).length, 1);
      console.log(`${example} saves: ${browserName}: passed`);
    } finally {
      await at.close();
    }
  }
} finally {
  model.close();
}
