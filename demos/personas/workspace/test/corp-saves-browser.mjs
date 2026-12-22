// The corp workspace's page over the workspace image of this checkout: work saved once by the Save button
// is saved again by itself as its tab is left six minutes later, when files have changed; and a save that
// fails says why.
// Usage: node demos/personas/workspace/test/corp-saves-browser.mjs, in each browser
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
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

for (const browser of browsers) await demoTest("the corp workspace's saves", { image: "workspace", timeout: 600_000, browser, server: { handle } }, async ({ open }) => {
  const { page } = await open({ prompt: null, path: "/fixture/corp/" });
  const status = () => page.locator("#status").textContent();
  await until("the page's word", async () => await status() === "Not saved yet.", 120_000);
  const saves = () => page.evaluate(async () => (await (await import("/host/snapshot/session-store.mjs")).listStoredSessions()).map(({ name, updatedAt }) => [name, updatedAt]));
  // The tab left, or come back to, so many minutes from now.
  const leave = minutes => page.evaluate(minutes => {
    const now = Date.now;
    Date.now = () => now() + minutes * 60_000;
    Object.defineProperty(document, "hidden", { configurable: true, value: true });
    document.dispatchEvent(new Event("visibilitychange"));
    delete document.hidden;
    Date.now = now;
  }, minutes);
  const changed = async text => {
    await shell(page, `echo ${text} > /workspace/work`);
    await page.waitForFunction(() => __dolly.sessionUnsaved);
  };

  await changed("first");
  await leave(6);
  assert.equal(await status(), "Not saved yet.", "what nobody saved is not saved by itself");
  await page.locator("#save").click();
  await until("the first save", async () => (await status()).startsWith("Saved at"), 180_000);
  const [[name, first]] = await saves();
  await changed("second");
  await leave(1);
  assert.deepEqual(await saves(), [[name, first]]);
  await leave(6);
  await until("the save by itself", async () => (await saves())[0][1] > first, 180_000);
  await until("the page's word on it", async () => (await status()).startsWith("Saved at"));

  // The browser's store refuses, as a full disk makes it.
  await page.evaluate(() => { IDBObjectStore.prototype.put = () => { throw new DOMException("", "QuotaExceededError"); }; });
  await page.locator("#save").click();
  await until("why it failed", async () => /^Not saved\. .*no room/.test(await status()), 180_000);

  await page.goto(new URL(`?session=${name}`, page.url()).href);
  await until("the save open", async () => (await status()).startsWith("Opened"), 180_000);
  assert.equal((await shell(page, "cat /workspace/work")).output, "second\n");
});
