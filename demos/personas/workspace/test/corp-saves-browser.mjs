// The corp workspace's page over the workspace image of this checkout: work saved once by the Save button
// is saved again by itself as its tab is left six minutes later, when files have changed; and a save that
// fails says why. Then the browser killed outright: started again it opens the last save, with the work up
// to it and none of what came after.
// Usage: node demos/personas/workspace/test/corp-saves-browser.mjs, in each browser
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtemp, readFile, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { chromium, firefox } from "playwright-core";
import { startBrowserServer } from "../../../../test/browser-server.mjs";
import { demoTest } from "../../../browser.mjs";
import { browsers } from "../../../browsers.mjs";
import { shell, until } from "../../../landing/test/landing.mjs";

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
async function handle(request, response, path, headers) {
  if (!path.startsWith("/fixture/corp/")) return false;
  const name = path.slice("/fixture/corp/".length) || "index.html";
  if (name.startsWith("dolly/")) return response.writeHead(302, { ...headers, location: name.slice("dolly".length) }).end(), true;
  let body = built[name] ?? await readFile(new URL(name, publicFiles), "utf8");
  // The page keeps boot()'s handle to itself; the test's shell asks for it.
  if (name === "main.mjs") body = body.replace("dolly = await boot(", "dolly = globalThis.__dolly = await boot(");
  response.writeHead(200, { ...headers, "content-type": types[name.split(".").at(-1)] }).end(body);
  return true;
}

// The page's own words, its saves, the tab left so many minutes from now, and a file changed.
const corp = page => {
  const status = () => page.locator("#status").textContent();
  return { status,
    says: (what, holds) => until(what, async () => holds(await status()), 180_000),
    saves: () => page.evaluate(async () => (await (await import("/host/snapshot/session-store.mjs")).listStoredSessions()).map(({ name, updatedAt }) => [name, updatedAt])),
    leave: minutes => page.evaluate(minutes => {
      const now = Date.now;
      Date.now = () => now() + minutes * 60_000;
      Object.defineProperty(document, "hidden", { configurable: true, value: true });
      document.dispatchEvent(new Event("visibilitychange"));
      delete document.hidden;
      Date.now = now;
    }, minutes),
    async changed(text) {
      await shell(page, `echo ${text} > /workspace/work`);
      await page.waitForFunction(() => __dolly.sessionUnsaved);
    },
    work: async () => (await shell(page, "cat /workspace/work")).output };
};

for (const browser of browsers) await demoTest("the corp workspace's saves", { image: "workspace", timeout: 600_000, browser, server: { handle } }, async ({ open }) => {
  const { page } = await open({ prompt: null, path: "/fixture/corp/" });
  const { status, says, saves, leave, changed, work } = corp(page);
  await says("the page's word", text => text === "Not saved yet.");
  await changed("first");
  await leave(6);
  assert.equal(await status(), "Not saved yet.", "what nobody saved is not saved by itself");
  await page.locator("#save").click();
  await says("the first save", text => text.startsWith("Saved at"));
  const [[name, first]] = await saves();
  await changed("second");
  await leave(1);
  assert.deepEqual(await saves(), [[name, first]]);
  await leave(6);
  await until("the save by itself", async () => (await saves())[0][1] > first, 180_000);
  await says("the page's word on it", text => text.startsWith("Saved at"));

  // The browser's store refuses, as a full disk makes it.
  await page.evaluate(() => { IDBObjectStore.prototype.put = () => { throw new DOMException("", "QuotaExceededError"); }; });
  await page.locator("#save").click();
  await says("why it failed", text => /^Not saved\. .*no room/.test(text));

  await page.goto(new URL(`?session=${name}`, page.url()).href);
  await says("the save open", text => text.startsWith("Opened"));
  assert.equal(await work(), "second\n");
});

for (const browser of browsers) {
  const profile = await mkdtemp(join(tmpdir(), "dolly-killed-browser-"));
  const server = await startBrowserServer(new URL("../../../../", import.meta.url).pathname, "workspace", { handle });
  const start = async () => {
    const context = await (browser === "firefox" ? firefox.launchPersistentContext(profile, { headless: true })
      : chromium.launchPersistentContext(profile, { channel: "chrome", headless: true, args: ["--no-sandbox", "--disable-gpu"] }));
    const page = await context.newPage();
    await page.goto(`${server.origin}/fixture/corp/`);
    return { context, page, ...corp(page) };
  };
  try {
    const { context, page, says, leave, changed, saves } = await start();
    await says("the page's word", text => text === "Not saved yet.");
    await changed("morning");
    await page.locator("#save").click();
    await says("the first save", text => text.startsWith("Saved at"));
    const [[, first]] = await saves();
    await changed("noon");
    await leave(6);
    await until("the save by itself", async () => (await saves())[0][1] > first, 180_000);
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
