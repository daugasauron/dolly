// A pack whose download breaks midway is asked for again (page/packaged-snapshot.mjs): the server
// sends half of the first pack asked for and then cuts the connection; the image still starts and
// runs a command, and that pack was asked for twice. A pack cut every time ends the start with a
// failure that names it, after a bounded number of tries.
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { browserTest } from "./browser.mjs";

const projectDir = new URL("..", import.meta.url).pathname;
let cutting = "first", cut = null, asked = new Map();
const handle = async (request, response, path, headers) => {
  if (!/^\/dist\/packs\/[0-9a-f]{64}\.snapshot\.gz$/.test(path)) return false;
  asked.set(path, (asked.get(path) ?? 0) + 1);
  const body = await readFile(projectDir + path);
  response.writeHead(200, { ...headers, "content-type": "application/octet-stream", "cache-control": "no-store",
    "content-length": String(body.length) });
  if (cutting === "every" ? path === (cut ??= path) : cutting === "first" && cut === null && (cut = path)) {
    response.write(body.subarray(0, body.length >> 1), () => response.destroy());
  } else {
    response.end(body);
  }
  return true;
};

await browserTest("pack retry", { server: { handle }, timeout: 240_000 }, async ({ browser, open }) => {
  cutting = "first", cut = null, asked = new Map();
  const { page, submit } = await open();
  assert.ok(cut, "a pack was cut");
  assert.equal(asked.get(cut), 2, "the cut pack was asked for again, once");
  assert.equal(await submit("test \"$(cat /etc/dolly/image)\" = default"), 0);
  await page.context().close();

  cutting = "every", cut = null, asked = new Map();
  const failing = await (await browser.newContext()).newPage();
  await failing.goto(new URL("/default/", page.url()).href);
  await failing.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus), null,
    { timeout: 120_000 });
  assert.equal(await failing.evaluate(() => document.documentElement.dataset.dollyStatus), "failed");
  assert.equal(asked.get(cut), 3, "a pack cut every time is asked for three times");
  assert.match(await failing.locator("#bootstrap-log").textContent(), new RegExp(cut.split("/").at(-1).slice(0, 12)));
  await failing.context().close();
});
