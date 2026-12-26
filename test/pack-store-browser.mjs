// The packs an image reads stay in the browser (page/pack-store.mjs). The server
// answers for packs itself, uncacheable, so no start reads one from the HTTP
// cache, and counts them:
// - a second start downloads none, and removes what no image of this runtime
//   names: another runtime's image's packs, and packs no image names;
// - a session saved on the image opens while the server refuses every pack;
// - a kept pack that no longer matches its digest fails the start and is
//   removed: the next start downloads it again;
// - the sessions page clears the store, after which a start downloads every pack;
// - Save asks for persistent storage (Firefox answers through a preference here);
// - a page left while its packs are being written leaves no part of one: the next start downloads
//   what is not there whole;
// - a full or refusing store holds no start up;
// - two pages that start the image at once both start, and leave its packs whole;
// - a store that opens late, or never, holds no start up, and a session opens from a late one while
//   the server refuses every pack (WebKit runs the store that never opens alone).
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { browserTest } from "./browser.mjs";
import metadata from "../dist/dolly-default-system-snapshot.json" with { type: "json" };
import terminal from "../dist/dolly-display-system-snapshot.json" with { type: "json" };

// The image's packs and the terminal's, which display@0 lays over its session.
const projectDir = new URL("..", import.meta.url).pathname, packs = [...metadata.packs, ...terminal.packs];
let refusing = false, downloads = 0;
// Source put before the runtime Worker's bundle: its storage opens after MILLISECONDS, or never.
let storage = "";
const opening = milliseconds => `{ const open = StorageManager.prototype.getDirectory, waited = new Promise(resolve => ${
  milliseconds ? `setTimeout(resolve, ${milliseconds})` : "{}"});
  StorageManager.prototype.getDirectory = async function () { await waited; return open.call(this); }; }\n`;
// The store's writes wait for ever, or are refused.
const writes = answer => `{ const write = FileSystemWritableFileStream.prototype.write;
  FileSystemWritableFileStream.prototype.write = function (data) { return data instanceof Uint8Array ? ${answer} : write.call(this, data); }; }\n`;
const handle = async (request, response, path, headers) => {
  if (storage && path === "/dist/dolly-runtime-worker.mjs") {
    response.writeHead(200, { ...headers, "content-type": "text/javascript" }).end(storage + await readFile(projectDir + path, "utf8"));
    return true;
  }
  if (!/^\/dist\/packs\/[0-9a-f]{64}\.snapshot\.gz$/.test(path)) return false;
  if (refusing) response.writeHead(404, headers).end();
  else {
    downloads++;
    response.writeHead(200, { ...headers, "content-type": "application/octet-stream" }).end(await readFile(projectDir + path));
  }
  return true;
};

// The store's directory of packs, or of image records, in the page.
const kept = (page, directory = "packs") => page.evaluate(async directory => {
  const store = await (await (await navigator.storage.getDirectory()).getDirectoryHandle("dolly-packs")).getDirectoryHandle(directory);
  return Array.fromAsync(store.keys());
}, directory);

// The packs are in the store: a start does not wait for that.
const written = page => page.waitForFunction(async () => !(await navigator.locks.query()).held.some(({ name }) => name === "dolly-packs"));
// The sizes of the store's files that are neither empty nor a whole pack.
const partial = page => page.evaluate(async whole => {
  const store = await (await (await navigator.storage.getDirectory()).getDirectoryHandle("dolly-packs")).getDirectoryHandle("packs"), sizes = [];
  for await (const [name, handle] of store) { const { size } = await handle.getFile(); if (size && size !== whole[name]) sizes.push(size); }
  return sizes;
}, Object.fromEntries(packs.map(pack => [pack.sha256, pack.encodedByteLength])));

await browserTest("pack store", { server: { handle }, timeout: 240_000,
  launch: { firefox: { "permissions.default.persistent-storage": 1 } } }, async ({ name, open }) => {
  downloads = 0;
  if (name === "webkit") {
    storage = opening();
    await open();
    assert.equal(downloads, packs.length);
    storage = "";
    return;
  }
  const { page, submit } = await open();
  assert.equal(downloads, packs.length);
  const start = async (path = "/default/") => {
    await page.goto(new URL(path, page.url()).href);
    await page.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus));
    return page.evaluate(() => document.documentElement.dataset.dollyStatus);
  };

  await written(page);

  const [stale, unnamed] = ["a", "b"].map(digit => digit.repeat(64));
  await page.evaluate(async ({ stale, unnamed }) => {
    const store = await (await navigator.storage.getDirectory()).getDirectoryHandle("dolly-packs");
    const write = async (directory, name, text) => {
      const writable = await (await (await store.getDirectoryHandle(directory)).getFileHandle(name, { create: true })).createWritable();
      await writable.write(text);
      await writable.close();
    };
    await write("packs", stale, "another runtime's pack");
    await write("packs", unnamed, "nobody's pack");
    await write("images", "c".repeat(64), JSON.stringify({ directory: location.origin + "/", image: "default",
      buildId: "sha256:another-runtime", packs: [stale] }));
  }, { stale, unnamed });
  downloads = 0;
  assert.equal(await start(), "ready");
  assert.equal(downloads, 0, "a second start downloaded packs");
  // The start removes them once it is over.
  for (const deadline = Date.now() + 10_000; (await kept(page)).length !== packs.length;) {
    assert.ok(Date.now() < deadline, "the store kept packs no image of this runtime names");
    await new Promise(resolve => setTimeout(resolve, 100));
  }
  assert.deepEqual((await kept(page)).sort(), packs.map(pack => pack.sha256).sort());
  // The image's record and the terminal's.
  assert.equal((await kept(page, "images")).length, 2);

  const session = `packs-${Date.now()}`;
  await page.evaluate(() => __dolly.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/, "shell"));
  assert.equal(await submit("echo kept > $HOME/kept"), 0);
  await page.evaluate(session => __dolly.saveSession(session), session);
  if (name === "firefox") assert.equal(await page.evaluate(() => navigator.storage.persisted()), true);
  refusing = true;
  assert.equal(await start(`/session/?name=${session}`), "ready", await page.locator("#bootstrap-log").textContent());
  await page.evaluate(() => __dolly.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/, "session shell"));
  assert.equal(await page.evaluate(() => __dolly.submit('test "$(cat $HOME/kept)" = kept')), 0);
  storage = opening(6000);
  assert.equal(await start(`/session/?name=${session}`), "ready", await page.locator("#bootstrap-log").textContent());
  refusing = false;
  storage = opening(1300);
  downloads = 0;
  assert.equal(await start(), "ready");
  assert.equal(downloads, 0, "a slow store's packs were downloaded");
  storage = opening(6000);
  // All packs are asked for before the store opens.
  downloads = 0;
  assert.equal(await start(), "ready");
  assert.equal(downloads, packs.length);
  await written(page);
  storage = opening();
  assert.equal(await start(), "ready");
  storage = "";
  downloads = 0;
  assert.equal(await start(), "ready");
  assert.equal(downloads, 0, "a late store lost its packs");

  const [damaged] = packs;
  await page.evaluate(async ({ sha256, encodedByteLength }) => {
    const store = await (await (await navigator.storage.getDirectory()).getDirectoryHandle("dolly-packs")).getDirectoryHandle("packs");
    const writable = await (await store.getFileHandle(sha256)).createWritable();
    await writable.write(new Uint8Array(encodedByteLength).fill(31));
    await writable.close();
  }, damaged);
  downloads = 0;
  assert.equal(await start(), "failed");
  assert.equal((await kept(page)).includes(damaged.sha256), false);
  assert.equal(await start(), "ready");
  assert.equal(downloads, 1);
  await written(page);

  const clear = async () => {
    await page.goto(new URL("/sessions/", page.url()).href);
    await page.waitForFunction(() => document.documentElement.dataset.sessionsStatus === "ready");
    await page.click("#clear-packs");
    await page.waitForFunction(async () => {
      const root = await navigator.storage.getDirectory();
      return !await Array.fromAsync(root.keys()).then(names => names.includes("dolly-packs"));
    });
  };
  for (const answer of ["new Promise(() => {})", 'Promise.reject(new DOMException("full", "QuotaExceededError"))']) {
    await clear();
    storage = writes(answer);
    downloads = 0;
    assert.equal(await start(), "ready");
    assert.equal(downloads, packs.length);
    assert.deepEqual(await partial(page), []);
    storage = "";
    downloads = 0;
    assert.equal(await start(), "ready");
    assert.equal(downloads, packs.length, "a pack not written whole was taken for one");
    assert.deepEqual(await partial(page), []);
  }
  await written(page);

  await clear();
  const [other] = await Promise.all([page.waitForEvent("popup"), page.evaluate(() => { open("/sessions/"); })]);
  await other.waitForURL("**/sessions/");
  await Promise.all([page, other].map(async page => {
    await page.goto(new URL("/default/", page.url()).href);
    await page.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus));
    assert.equal(await page.evaluate(() => document.documentElement.dataset.dollyStatus), "ready");
  }));
  await written(page);
  await other.close();
  downloads = 0;
  assert.equal(await start(), "ready");
  assert.equal(downloads, 0, "two pages at once left the store without packs");

  if (name === "chromium") { // The browser's own refusal: an origin with room for 1 MB.
    await clear();
    const cdp = await page.context().newCDPSession(page);
    await cdp.send("Storage.overrideQuotaForOrigin", { origin: new URL(page.url()).origin, quotaSize: 1_000_000 });
    downloads = 0;
    assert.equal(await start(), "ready");
    assert.equal(downloads, packs.length);
    await cdp.send("Storage.overrideQuotaForOrigin", { origin: new URL(page.url()).origin });
    await written(page);
  }

  await clear();
  downloads = 0;
  assert.equal(await start(), "ready");
  assert.equal(downloads, packs.length);
});
