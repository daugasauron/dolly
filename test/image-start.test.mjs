// What an image starts from (page/packaged-snapshot.mjs): its metadata against the catalog, and each
// pack's bytes against its name before the kernel is told the part is whole.
import assert from "node:assert/strict";
import { mkdir, mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { resolve } from "node:path";
import test from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import { gunzipSync, gzipSync } from "node:zlib";
import { DOLLY_IMAGE_BUILD_ID } from "../page/generated.mjs";
import { recipesDigest } from "../page/image-inputs.mjs";
import { loadImages } from "../page/images.mjs";
import { loadImageMetadata, loadPackagedSnapshotMetadata, streamPackagedSystemSnapshot } from "../page/packaged-snapshot.mjs";
import { decodeSnapshotRecords, encodeSnapshotRecords } from "../page/snapshot-records.mjs";
import { sha256 as digest } from "../scripts/sha256.mjs";
import { shareSnapshots } from "../scripts/share-pages-snapshots.mjs";

const directory = await mkdtemp(resolve(tmpdir(), "dolly-image-start-")), dist = resolve(directory, "dist");
const nodeFetch = globalThis.fetch;
test.after(async () => { globalThis.fetch = nodeFetch; await rm(directory, { recursive: true, force: true }); });

const pin = name => digest(Buffer.from(name));
const manifest = ["/etc/dolly/Dollyfile", "/etc/dolly/environment", "/etc/dolly/image", "/etc/dolly/recipes.lock"];
const records = new Map(manifest.map((path, index) =>
  [path, { kind: 2, data: Uint8Array.from({ length: 200000 + index }, (_, at) => at * (index + 3) >>> 4) }]));
const recipes = name => [{ sha256: pin(name), byteLength: 9, sourcePath: `Dollyfile-${name}` }];
const definition = (image, from = []) => ({ image, dollyfile: `Dollyfile-${image}`, sha256: pin(image), hostRequirements: [],
  recipesSha256: recipesDigest(recipes(image)), artifacts: from.map(name => ({ location: `/Dollyfile-${name}`, sha256: pin(name) })) });
await mkdir(resolve(directory, "inputs"));
await mkdir(dist);
const metadata = {};
for (const [image, extra] of [["base", 1], ["child", 2]]) {
  const bytes = encodeSnapshotRecords(new Map([...records, ["/x", { kind: 2, data: Uint8Array.of(extra) }]]));
  await writeFile(resolve(directory, "inputs", `dolly-${image}-system.snapshot`), bytes);
  metadata[image] = { image, byteLength: bytes.length, sha256: digest(bytes), buildId: DOLLY_IMAGE_BUILD_ID, formatVersion: 2, identityVersion: 2,
    recipes: recipes(image), hostRequirements: [], manifest: [...manifest, "/x"], inputs: [] };
}
metadata.child.inputs = [{ recipeSha256: pin("base"), sha256: metadata.base.sha256 }];
const files = image => resolve(dist, `dolly-${image}-system-snapshot.json`);
for (const image of ["base", "child"]) await writeFile(files(image), JSON.stringify(metadata[image]));
await shareSnapshots(dist, resolve(directory, "inputs"));
for (const image of ["base", "child"]) metadata[image] = JSON.parse(await readFile(files(image), "utf8"));

// The directory's files, but for what CHANGED says of one: read as JSON or a pack.
let changed = {};
const serve = async url => {
  const name = fileURLToPath(url).split("/").at(-1);
  return typeof changed[name] === "function" ? changed[name](await readFile(fileURLToPath(url)))
    : new Response(changed[name] ? JSON.stringify(changed[name]) : await readFile(fileURLToPath(url)));
};
const images = [definition("base"), definition("child", ["base"])];
await loadImages(pathToFileURL(`${directory}/`), serve, images);

test("an image's metadata is the catalog's, or the image does not start", async () => {
  assert.equal((await loadImageMetadata("child")).sha256, metadata.child.sha256);
  assert.equal((await loadPackagedSnapshotMetadata("child")).sha256, metadata.child.sha256);
  const refused = async (change, error, load = loadImageMetadata, image = "child") => {
    changed = { [`dolly-${image}-system-snapshot.json`]: { ...metadata[image], ...change } };
    try { await assert.rejects(load("child"), error, JSON.stringify(change).slice(0, 80)); } finally { changed = {}; }
  };
  for (const change of [{ image: "base" }, { buildId: "0" }, { formatVersion: 1 }, { recipes: recipes("base") }, { hostRequirements: ["http@0"] },
    { byteLength: -1 }, { encoding: "raw" }, { sha256: "../../x" }, { manifest: [] }])
    await refused(change, /does not match this Dolly build/);
  await refused({ inputs: [] }, /stale image inputs/);
  for (const path of ["etc/x", "/etc/../x", "//x", "/etc/./x", "/a\0b", "/"])
    await refused({ manifest: [...metadata.child.manifest, path] }, /invalid retained-path/);
  await refused({ manifest: ["/x"] }, /is missing \/etc\/dolly/);
  await refused({ manifest: [...metadata.child.manifest, ...Array.from({ length: 2100 }, (_, index) => `/${index}${"a".repeat(4090)}`)] }, /manifest is too large/);
  // An input built again since: its own metadata is right, and the image's is of the one before.
  await refused({ sha256: "0".repeat(64) }, /stale image inputs/, loadPackagedSnapshotMetadata, "base");
});

// The parts the kernel is told are whole, and the bytes it was given.
async function start(image = metadata.child) {
  const given = [], whole = [];
  let error = null;
  try { await streamPackagedSystemSnapshot(image, bytes => { given.push(bytes.slice()); }, () => whole.push(Buffer.concat(given.splice(0)))); }
  catch (thrown) { error = thrown.message; }
  return { whole, error };
}

test("a part whose bytes are not the ones its pack is named by is never called whole", async () => {
  const fine = await start();
  assert.equal(fine.error, null);
  assert.deepEqual(fine.whole.map(digest), metadata.child.packs.map(pack => pack.sha256));
  const [first, ...rest] = metadata.child.packs, name = `${first.sha256}.snapshot.gz`, bytes = gunzipSync(await readFile(resolve(dist, "packs", name)));
  const flipped = Uint8Array.from(bytes);
  flipped[[...decodeSnapshotRecords(flipped).values()].find(({ kind }) => kind === 2).data.byteOffset - flipped.byteOffset] ^= 1;
  for (const [wrong, error] of [[flipped, /integrity mismatch/], [bytes.subarray(0, -1), /integrity mismatch/], [Buffer.concat([bytes, Buffer.alloc(1)]), /exceeds declared/]]) {
    const packed = gzipSync(wrong);
    changed = { [name]: () => new Response(packed) };
    const { whole, error: message } = await start({ ...metadata.child, packs: [{ ...first, encodedByteLength: packed.length }, ...rest] });
    assert.match(message, error);
    assert.equal(whole.length, 0);
  }
  changed = {};
});

test("a pack's download that breaks is taken up again without a byte twice, and given up at the third", async () => {
  const [{ sha256: name }] = metadata.child.packs;
  const half = (bytes, end) => new Response(new ReadableStream({
    start(controller) { controller.enqueue(new Uint8Array(bytes.subarray(0, bytes.length >> 1))); end(controller); },
  }));
  for (const [end, broken] of [[controller => controller.error(new Error("the network")), 1], [controller => controller.close(), 2],
    [controller => controller.close(), 3]]) {
    let asked = 0;
    changed = { [`${name}.snapshot.gz`]: bytes => asked++ < broken ? half(bytes, end) : new Response(bytes) };
    const { whole, error } = await start();
    assert.equal(asked, Math.min(broken + 1, 3));
    if (broken < 3) assert.deepEqual([error, ...whole.map(digest)], [null, ...metadata.child.packs.map(pack => pack.sha256)]);
    else assert.match(error, /failed in 3 downloads/);
  }
  let asked = 0;
  changed = { [`${name}.snapshot.gz`]: bytes => { asked++; return new Response(bytes, { headers: { "content-length": "5" } }); } };
  assert.match((await start()).error, /content length mismatch/);
  assert.equal(asked, 3);
  changed = {};
});
