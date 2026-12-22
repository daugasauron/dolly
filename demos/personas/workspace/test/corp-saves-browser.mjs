// The corp workspace's page over the workspace image of this checkout. Work nobody saved is saved by the
// page itself, once some minutes have passed and nobody types; a save that fails says why. Work forgotten
// stays so: the page saves again once the person has. A turn of the
// agent's and a message typed meanwhile come through saves made one after another. Then the browser
// killed outright, in a tab nobody left or saved: started again it opens the page's own last save.
// Usage: node demos/personas/workspace/test/corp-saves-browser.mjs, in each browser
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtemp, readFile, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { chromium, firefox } from "playwright-core";
import { startBrowserServer } from "../../../../test/browser-server.mjs";
import { delay, demoTest } from "../../../browser.mjs";
import { browsers } from "../../../browsers.mjs";
import { firstFrame, seconds, shell, until } from "../../../landing/test/landing.mjs";
import { agentReady, ask, clickField, scriptedModel } from "../../../workspace/test/workspace.mjs";

const publicFiles = new URL("../public/", import.meta.url);
const types = { html: "text/html", mjs: "text/javascript", css: "text/css", svg: "image/svg+xml", json: "application/json" };
// What dolly-build puts beside the page: the image, here the checkout's, and the lists of its files.
const built = {
  "image/index.mjs": `const { images: [...all] } = await (await fetch("/dist/dolly-images.json")).json();
export const images = location.origin, image = "workspace";
export const modules = [...all.find(({ image }) => image === "workspace").hostRequirements, "console@0"].filter(name => name !== "nena@0")
  .map(name => new URL("/host/" + name.replace(/@.*/, "") + "/module.json", location.href).href);`,
  "workspace.json": "[]", "skills.json": "[]",
};
const typed = "Now count to three while the page saves, and lose no letter";
const model = await scriptedModel([
  { says: "Write twenty lines", answer: "Twenty lines are there.", calls: [
    ["bash", { command: "for n in $(seq 20); do echo $n >> /workspace/lines; sleep 0.5; done; wc -l < /workspace/lines" }],
    ["write", { path: "/workspace/after.txt", content: "after\n" }], ["bash", { command: "cat /workspace/after.txt" }]] },
  { says: typed, answer: "One, two, three.", calls: [["bash", { command: "echo COUNTED" }]] },
]);
// Pi's files, which Corp's recipe writes.
const agent = JSON.stringify({
  "/home/dolly/.pi/agent/models.json": JSON.stringify({ providers: { corp: { baseUrl: `${model.origin}/v1`, api: "openai-completions",
    apiKey: "none", models: [{ id: "corp", name: "Corp's model", input: ["text"], maxTokens: 4_096 }] } } }),
  "/home/dolly/.pi/agent/settings.json": JSON.stringify({ defaultProvider: "corp", defaultModel: "corp", enableInstallTelemetry: false,
    shellPath: "/bin/slop", theme: "dolly", tuiMode: "regular" }),
});
async function handle(request, response, path, headers) {
  if (path === "/page/browser.mjs") {
    // The test's shell is console@0's, which no image declares: this page gives it to any.
    const page = await readFile(new URL("../../../../page/browser.mjs", import.meta.url), "utf8");
    return response.writeHead(200, { ...headers, "content-type": "text/javascript" }).end(page.replace("const given = [];", 'const given = ["console@0"];')), true;
  }
  if (!path.startsWith("/fixture/corp/")) return false;
  const name = path.slice("/fixture/corp/".length);
  if (name.startsWith("dolly/")) return response.writeHead(302, { ...headers, location: name.slice("dolly".length) }).end(), true;
  let body = built[name] ?? await readFile(new URL(name, publicFiles), "utf8");
  // The page keeps boot()'s handle to itself; the test's shell asks for it.
  if (name === "main.mjs") body = body.replace("dolly = await boot(", "dolly = globalThis.__dolly = await boot(")
    .replace("files, session", `files: { ...files, ...${agent} }, session`);
  response.writeHead(200, { ...headers, "content-type": types[name.split(".").at(-1)] }).end(body);
  return true;
}

// The page's own words, its saves, minutes gone by, and a file changed.
const corp = page => {
  const status = () => page.locator("#status").textContent();
  return { status,
    says: (what, holds) => until(what, async () => holds(await status()), 180_000)
      .catch(async error => { throw new Error(`${error.message}; the page says: ${await status()}`); }),
    saves: () => page.evaluate(async () => (await (await import("/host/snapshot/session-store.mjs")).listStoredSessions()).map(({ name, updatedAt }) => [name, updatedAt])),
    // So many minutes go by, at whose end the pointer moves.
    pass: minutes => page.evaluate(minutes => {
      const now = Date.now;
      Date.now = () => now() + minutes * 60_000;
      dispatchEvent(new PointerEvent("pointermove"));
    }, minutes),
    async changed(text) {
      await shell(page, `echo ${text} > /workspace/work`);
      await page.waitForFunction(() => __dolly.sessionUnsaved);
    },
    work: async () => (await shell(page, "cat /workspace/work")).output };
};

for (const browser of browsers) await demoTest("the corp workspace's saves", { image: "workspace", timeout: 600_000, browser, server: { handle } }, async ({ server, open }) => {
  const { page } = await open({ prompt: null, path: "/fixture/corp/index.html" });
  model.pageOrigin = server.origin;
  const { status, says, saves, pass, changed, work } = corp(page);
  await says("the page's word", text => text === "Not saved yet.");
  await firstFrame(page);
  await agentReady(page);
  await changed("first");
  assert.deepEqual(await saves(), []);
  // Longer than the page waits at first, and shorter than it waits for a quiet moment.
  await pass(3);
  await says("a save by itself", text => text.startsWith("Saved at"));
  const [[name, first]] = await saves();
  assert.equal(await page.evaluate(() => __dolly.sessionName), name);

  // Saves one after another, through a turn and a message typed letter by letter.
  await page.evaluate(() => {
    globalThis.saving = { times: [], on: true };
    saving.done = (async () => {
      while (saving.on) {
        const began = performance.now();
        await __dolly.saveSession(__dolly.sessionName, { quiet: true });
        saving.times.push(performance.now() - began);
      }
    })();
  });
  await clickField(page);
  const results = await ask(page, model, "Write twenty lines, please", 240_000);
  assert.match(results[0], /^20$/m);
  assert.match(results[2], /after/);
  await clickField(page);
  assert.match((await ask(page, model, typed, 240_000))[0], /COUNTED/);
  const times = await page.evaluate(async () => { saving.on = false; await saving.done; return saving.times; });
  assert.ok(times.length > 1);
  console.log(`${browser}: ${times.length} saves, of ${times.map(seconds).join(", ")} s; ${(await page.evaluate(() => document.documentElement.dataset.sessionBytes) / 1024 / 1024).toFixed()} MB`);
  assert.equal((await shell(page, "wc -l < /workspace/lines")).output.trim(), "20");

  await changed("second");
  await pass(60);
  await until("the next save by itself", async () => (await saves())[0][1] > first + 3_000_000, 180_000);
  await says("the page's word on it", text => text.startsWith("Saved at"));

  // The browser's store refuses, as a full disk makes it.
  await page.evaluate(() => { IDBObjectStore.prototype.put = () => { throw new DOMException("", "QuotaExceededError"); }; });
  await page.locator("#save").click();
  await says("why it failed", text => /^Not saved\. .*no room/.test(text));

  await page.goto(new URL(`?session=${name}`, page.url()).href);
  await says("the save open", text => text.startsWith("Opened"));
  assert.equal(await work(), "second\n");

  // Forgotten: this version's saves and another's go, and an hour of changes does not bring one back.
  const databases = () => page.evaluate(async () => (await indexedDB.databases()).filter(({ name }) => name.startsWith("dolly-sessions-v")).length);
  await page.evaluate(() => new Promise(done => {
    indexedDB.open("dolly-sessions-v0.0.1").onsuccess = event => { event.target.result.close(); done(); };
  }));
  assert.equal(await databases(), 2);
  page.on("dialog", dialog => dialog.accept());
  await page.locator("#forget").click();
  await says("nothing kept", text => text === "Nothing is saved in this browser.");
  assert.equal(new URL(page.url()).search, "");
  await changed("third");
  await pass(60);
  // Longer than the page's look at whether to save, every half second, and a save after it.
  await delay(8_000);
  assert.equal(await databases(), 0);
  assert.equal(await status(), "Nothing is saved in this browser.");
  await page.locator("#save").click();
  await says("the person's save", text => text.startsWith("Saved at"));
  const [[, own]] = await saves();
  await changed("fourth");
  await pass(60);
  await until("a save by itself again", async () => (await saves())[0][1] > own, 180_000);

  // A save that does not open can be forgotten too.
  await says("its end", text => text.startsWith("Saved at"));
  await page.goto(new URL("?session=no-such-save", page.url()).href);
  await says("that it did not open", text => text.includes("did not open"));
  await page.locator("#forget").click();
  await says("nothing kept", text => text === "Nothing is saved in this browser.");
  assert.equal(await databases(), 0);
});

for (const browser of browsers) {
  const profile = await mkdtemp(join(tmpdir(), "dolly-killed-browser-"));
  const server = await startBrowserServer(new URL("../../../../", import.meta.url).pathname, "workspace", { handle });
  const start = async () => {
    const context = await (browser === "firefox" ? firefox.launchPersistentContext(profile, { headless: true })
      : chromium.launchPersistentContext(profile, { channel: "chrome", headless: true, args: ["--no-sandbox", "--disable-gpu"] }));
    const page = await context.newPage();
    await page.goto(`${server.origin}/fixture/corp/index.html`);
    return { context, page, ...corp(page) };
  };
  try {
    const { context, says, pass, changed, saves } = await start();
    await says("the page's word", text => text === "Not saved yet.");
    await changed("noon");
    await pass(3);
    await says("a save by itself", text => text.startsWith("Saved at"));
    assert.equal((await saves()).length, 1);
    await changed("evening");
    // The profile's path is in the browser's command line and in no other program's.
    const closed = new Promise(done => context.once("close", done));
    assert.equal(spawnSync("pkill", ["-KILL", "-f", profile]).status, 0);
    await closed;
    const again = await start();
    await again.says("the last save open", text => text.startsWith("Opened"));
    assert.equal(await again.work(), "noon\n");
    await again.context.close();
    console.log(`the corp workspace after its browser was killed: ${browser} passed`);
  } finally {
    await server.close();
    await rm(profile, { recursive: true, force: true, maxRetries: 5 });
  }
}
model.close();
