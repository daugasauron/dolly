// How a start uses the packs' store (page/pack-store.mjs, page/packaged-snapshot.mjs) when the
// browser opens it at once, late, never or not at all. The storage and the locks here are this
// file's, as strict as the browser's: a file holds what was written once it is closed.
// pack-store-browser.mjs runs the same over the browsers' own.
import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import { mkdtemp, mkdir, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { resolve } from "node:path";
import test, { after, before } from "node:test";
import { pathToFileURL } from "node:url";
import { gzipSync } from "node:zlib";
import { loadImages } from "../page/images.mjs";
import { streamPackagedSystemSnapshot } from "../page/packaged-snapshot.mjs";
import { sha256 as digest } from "../scripts/sha256.mjs";

const HEADER = 16, wait = milliseconds => new Promise(resolve => setTimeout(resolve, milliseconds));
const absent = () => Object.assign(new Error("no such file"), { name: "NotFoundError" });

class Directory {
  entries = new Map();
  async getDirectoryHandle(name, { create } = {}) {
    if (!this.entries.has(name)) { if (!create) throw absent(); this.entries.set(name, new Directory()); }
    return this.entries.get(name);
  }
  async getFileHandle(name, { create } = {}) {
    if (!this.entries.has(name)) { if (!create) throw absent(); this.entries.set(name, new File()); }
    return this.entries.get(name);
  }
  async removeEntry(name) { if (!this.entries.delete(name)) throw absent(); }
  async *keys() { yield* [...this.entries.keys()]; }
  async *[Symbol.asyncIterator]() { yield* [...this.entries]; }
}
class File {
  contents = new Blob([]);
  async getFile() { return this.contents; }
  async createWritable() {
    await making();
    const pieces = [];
    return {
      write: async data => { await writing(); pieces.push(typeof data === "string" ? data : data.slice()); },
      close: async () => { this.contents = new Blob(pieces); },
      abort: async () => {},
    };
  }
}
class Locks { // of one name
  holders = 0; exclusive = false;
  async request(name, options, callback = options) {
    const shared = options.mode === "shared";
    if (this.exclusive || !shared && this.holders) { if (options.ifAvailable) return callback(null); throw new Error("not in these tests"); }
    this.holders++; this.exclusive = !shared;
    try { return await callback({}); } finally { this.holders--; this.exclusive = false; }
  }
}

let directory, root, fetches, serving, opening, making, writing;
const nodeFetch = globalThis.fetch, nodeNavigator = Object.getOwnPropertyDescriptor(globalThis, "navigator"), unhandled = [];
const onUnhandled = error => unhandled.push(error);
before(async () => {
  directory = await mkdtemp(resolve(tmpdir(), "dolly-pack-store-"));
  await mkdir(resolve(directory, "dist"));
  await writeFile(resolve(directory, "dist/dolly-images.json"), JSON.stringify({ images: [], staticSources: [] }));
  await loadImages(pathToFileURL(`${directory}/`));
  process.on("unhandledRejection", onUnhandled);
});
after(async () => {
  process.off("unhandledRejection", onUnhandled);
  globalThis.fetch = nodeFetch;
  Object.defineProperty(globalThis, "navigator", nodeNavigator);
  await rm(directory, { recursive: true, force: true });
});

// A browser with an empty store, whose getDirectory waits for open().
function browser(open = async () => {}) {
  root = new Directory();
  fetches = [];
  serving = async () => {};
  opening = open;
  making = writing = async () => {};
  const locks = new Locks();
  Object.defineProperty(globalThis, "navigator", { configurable: true,
    value: { locks, storage: { getDirectory: async () => { await opening(); return root; } } } });
  return locks;
}
function image(name, lengths) {
  const packs = lengths.map(length => {
    const bytes = randomBytes(length), body = gzipSync(bytes, { level: 0 });
    return { sha256: digest(bytes), byteLength: length, encodedByteLength: body.length, bytes, body };
  });
  globalThis.fetch = async (url, { signal } = {}) => {
    const index = packs.findIndex(({ sha256 }) => String(url).includes(sha256));
    const asked = { index, sent: 0, cancelled: false };
    fetches.push(asked);
    await serving(index);
    signal?.throwIfAborted();
    const { body } = packs[index];
    return new Response(new ReadableStream({
      start(controller) {
        signal?.addEventListener("abort", () => { asked.cancelled = true; controller.error(signal.reason); });
      },
      async pull(controller) {
        await serving(index, asked.sent);
        if (asked.sent === body.length) return controller.close();
        const piece = body.subarray(asked.sent, asked.sent + 65536);
        asked.sent += piece.length;
        controller.enqueue(new Uint8Array(piece));
      },
      cancel() { asked.cancelled = true; },
    }, { highWaterMark: 0 }));
  };
  return { image: name, packs, byteLength: HEADER + packs.reduce((sum, pack) => sum + pack.byteLength - HEADER, 0) };
}
// Reads the image as a start does; resolves to the milliseconds it took.
async function start(metadata, onPart = async () => {}) {
  const began = performance.now(), chunks = [];
  let parts = 0;
  await streamPackagedSystemSnapshot(metadata, async chunk => { chunks.push(chunk.slice()); }, () => onPart(parts++));
  assert.ok(Buffer.concat(chunks).equals(Buffer.concat(metadata.packs.map(({ bytes }) => bytes))));
  return performance.now() - began;
}
const files = async () => (await (await root.getDirectoryHandle("dolly-packs", { create: true })).getDirectoryHandle("packs", { create: true })).entries;
const kept = async ({ packs }) => {
  const entries = await files(), indexes = [];
  for (const [index, { sha256, body }] of packs.entries()) {
    const file = entries.get(sha256)?.contents;
    if (!file?.size) continue;
    assert.ok(Buffer.from(await file.arrayBuffer()).equals(body), "a kept file is the pack");
    indexes.push(index);
  }
  return indexes;
};
async function settled(locks) {
  for (const deadline = Date.now() + 10_000; locks.holders;) { assert.ok(Date.now() < deadline, "the lock is let go"); await wait(5); }
}

test("a first visit keeps every pack and a second one asks for none, also of a slow store; a pack no image names goes", async () => {
  const locks = browser(), metadata = image("a", [100, 70_000, 200_000]);
  (await files()).set("f".repeat(64), Object.assign(new File(), { contents: new Blob(["nobody's"]) }));
  await start(metadata);
  await settled(locks);
  assert.deepEqual(await kept(metadata), [0, 1, 2]);
  assert.equal((await files()).size, 3);
  fetches = [];
  await start(metadata);
  opening = () => wait(1300);
  await start(metadata);
  assert.deepEqual(fetches, []);
});

test("a store that never opens, or is refused, holds nothing up", async () => {
  for (const open of [() => new Promise(() => {}), async () => { throw new Error("refused"); }]) {
    browser(open);
    const metadata = image("a", [100, 70_000, 200_000]);
    assert.ok(await start(metadata) < 10_000);
    assert.equal(fetches.length, 3);
    await wait(20);
    assert.deepEqual(unhandled, []);
  }
});

test("a late store hands over and keeps the packs asked for after it opened, and lets its lock go", async () => {
  const locks = browser(), metadata = image("a", Array(12).fill(70_000));
  await start(metadata);
  await settled(locks);
  (await files()).delete(metadata.packs[11].sha256);
  (await files()).delete(metadata.packs[2].sha256);
  let open;
  opening = () => new Promise(resolve => { open = resolve; });
  fetches = [];
  await start(metadata, async part => {
    if (part !== 0) return;
    open();
    await wait(50);
  });
  // Eight are under way while the first is read.
  assert.deepEqual(fetches.map(({ index }) => index), [0, 1, 2, 3, 4, 5, 6, 7, 11]);
  await settled(locks);
  assert.deepEqual(await kept(metadata), [0, 1, 3, 4, 5, 6, 7, 8, 9, 10, 11]);
  assert.deepEqual(unhandled, []);
});

test("without a network a start waits for a late store's packs", async () => {
  const locks = browser(), metadata = image("a", [100, 70_000, 200_000]);
  await start(metadata);
  await settled(locks);
  opening = () => wait(5500);
  serving = async () => { throw new TypeError("no network"); };
  await start(metadata);
  await settled(locks);
  assert.deepEqual(unhandled, []);
});

// The disk's answer for the packs, not for the image's record before them.
const packs = answer => async () => { if ((await files()).size) await answer(); };

test("a disk that takes a file late holds no start up, and has every pack in the end", async () => {
  const locks = browser(), metadata = image("a", [100, 70_000, 200_000]);
  let take;
  const taken = new Promise(resolve => { take = resolve; });
  making = packs(() => taken);
  assert.ok(await start(metadata) < 5000);
  assert.deepEqual(await kept(metadata), []);
  assert.equal(locks.holders, 1);
  take();
  await settled(locks);
  assert.deepEqual(await kept(metadata), [0, 1, 2]);
  assert.deepEqual(unhandled, []);
});

test("a pack the disk does not take, or whose write fails, goes unkept and holds nothing up", async () => {
  const locks = browser(), metadata = image("a", [40_000_000, 40_000_000]);
  let take;
  const taken = new Promise(resolve => { take = resolve; });
  writing = packs(() => taken);
  await start(metadata);
  take();
  await settled(locks);
  // The second would have been more than 64 MiB not yet written.
  assert.deepEqual(await kept(metadata), [0]);
  const failing = image("b", [100, 70_000]);
  root = new Directory();
  writing = packs(async () => { throw new Error("over the quota"); });
  await start(failing);
  await settled(locks);
  assert.deepEqual(await kept(failing), []);
  assert.deepEqual(unhandled, []);
});
