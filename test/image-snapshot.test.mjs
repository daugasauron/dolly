import assert from "node:assert/strict";
import { execFile as execFileCallback } from "node:child_process";
import { mkdir, mkdtemp, readFile, readdir, rename, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { promisify } from "node:util";
import { gunzipSync, gzipSync } from "node:zlib";
import { encodeSnapshotRecords, scanSnapshotRecords } from "../page/snapshot-records.mjs";
import { metadataJson } from "../scripts/image-directory.mjs";
import { checkSnapshot, readSnapshot, withSnapshot } from "../scripts/image-snapshot.mjs";
import { secretsInImage } from "../scripts/secrets.mjs";
import { sha256 } from "../scripts/sha256.mjs";
import { ensureSnapshotPacks, shareSnapshots } from "../scripts/share-pages-snapshots.mjs";

const execFile = promisify(execFileCallback);
const file = data => ({ kind: 2, data: Buffer.from(data) });
const token = `sk-ant-${"a".repeat(30)}`;
const common = [["/lib/large", file(Buffer.alloc(6 * 1024 * 1024, "large"))], ["/usr", { kind: 1, data: Buffer.alloc(0) }]];
const images = new Map([
  ["first", new Map([["/a", file("one")], ["/empty", file("")], ...common, ["/z/key", file(`x ${token}`)]])],
  ["second", new Map([["/a", file("two")], ...common, ["/zz", file("")]])],
]);

// A dist/ of two packed images, and each image's bytes.
async function withDist(use) {
  const root = await mkdtemp(join(tmpdir(), "dolly-image-snapshot-")), dist = join(root, "dist"), bytes = new Map();
  try {
    await mkdir(dist);
    for (const [image, records] of images) {
      const snapshot = Buffer.from(encodeSnapshotRecords(records));
      bytes.set(image, snapshot);
      await writeFile(join(dist, `dolly-${image}-system.snapshot`), snapshot);
      const metadata = await ensureSnapshotPacks(dist, { image, byteLength: snapshot.length, sha256: sha256(snapshot) });
      await writeFile(join(dist, `dolly-${image}-system-snapshot.json`), metadataJson(metadata));
    }
    await writeFile(join(dist, "dolly-images.json"), JSON.stringify({ images: [...images.keys()].map(image => ({ image })) }));
    await use({ root, dist, bytes,
      drop: image => rm(join(dist, `dolly-${image}-system.snapshot`)),
      packs: async image => JSON.parse(await readFile(join(dist, `dolly-${image}-system-snapshot.json`), "utf8")).packs
        .map(({ sha256: name }) => join(dist, `packs/${name}.snapshot.gz`)) });
  } finally { await rm(root, { recursive: true, force: true }); }
}

// The site's packs and metadata, as packaging makes them.
async function share({ root, dist }) {
  const site = await mkdtemp(join(root, "site-"));
  for (const image of images.keys()) {
    const name = `dolly-${image}-system-snapshot.json`;
    await writeFile(join(site, name), await readFile(join(dist, name)));
  }
  await shareSnapshots(site, dist);
  return { packs: (await readdir(join(site, "packs"))).sort(),
    metadata: await Promise.all([...images.keys()].map(image => readFile(join(site, `dolly-${image}-system-snapshot.json`), "utf8"))) };
}
const searchCommand = ({ dist }) => execFile(process.execPath, [join(import.meta.dirname, "../scripts/secrets.mjs"), "images", dist]);

test("a dropped image reads, is searched and is packaged from its packs as from its snapshot", () => withDist(async held => {
  const { dist, bytes, drop } = held;
  const site = await share(held);
  for (const image of images.keys()) await drop(image);
  for (const [image, snapshot] of bytes) {
    assert.ok(snapshot.equals(await readSnapshot(dist, image)));
    await withSnapshot(dist, image, async ({ chunks, range }) => {
      const records = [...(await scanSnapshotRecords(chunks(), () => false)).records];
      for (const [path, { offset, size }] of [...records, ...records.toReversed()]) {
        const parts = [];
        for await (const part of range(offset, size)) parts.push(part);
        assert.ok(Buffer.concat(parts).equals(images.get(image).get(path).data), path);
      }
    });
  }
  assert.deepEqual(await secretsInImage(dist, "first"), [["/z/key", "a token that begins sk-ant-"]]);
  assert.deepEqual(await secretsInImage(dist, "second"), []);
  await assert.rejects(searchCommand(held), ({ code, stderr }) => code === 1 && /first: \/z\/key/.test(stderr) && !stderr.includes(token));
  assert.deepEqual(await share(held), site);
}));

// Every reader refuses IMAGE; none passes over it.
async function refused(held, image, reason) {
  for (const read of [() => readSnapshot(held.dist, image), () => checkSnapshot(held.dist, image), () => secretsInImage(held.dist, image), () => share(held)]) {
    await assert.rejects(read, reason, `${read}`);
  }
  await assert.rejects(searchCommand(held), ({ code, stderr }) => code === 1 && reason.test(stderr));
}

test("a dropped image with a pack missing is refused by every reader", () => withDist(async held => {
  await held.drop("second");
  for (const pack of await held.packs("second")) {
    await rename(pack, `${pack}.aside`);
    await refused(held, "second", /ENOENT/);
    await rename(`${pack}.aside`, pack);
  }
  await checkSnapshot(held.dist, "second");
}));

test("a dropped image with a changed byte in a pack is refused by every reader", () => withDist(async held => {
  await held.drop("second");
  for (const pack of await held.packs("second")) {
    const right = await readFile(pack), records = gunzipSync(right);
    records[records.length - 1] ^= 1;
    await writeFile(pack, gzipSync(records));
    await refused(held, "second", /is not what its name says|invalid|truncated/);
    await writeFile(pack, right.subarray(0, right.length - 9));
    await refused(held, "second", /unexpected end of file/);
    await writeFile(pack, right);
  }
}));

test("a snapshot that differs from its metadata is refused, whole packs beside it or not", () => withDist(async held => {
  const path = join(held.dist, "dolly-second-system.snapshot"), wrong = Buffer.from(held.bytes.get("second"));
  wrong[wrong.length - 4 * 1024 * 1024] ^= 1;
  await writeFile(path, wrong);
  await refused(held, "second", /snapshot mismatch/);
  await writeFile(path, wrong.subarray(0, -1));
  await refused(held, "second", /snapshot mismatch/);
}));

test("the search fails on an image the catalog names and the directory lacks", () => withDist(async held => {
  await rm(join(held.dist, "dolly-second-system-snapshot.json"));
  await assert.rejects(searchCommand(held), ({ code, stderr }) => code === 1 && /dolly-second-system-snapshot\.json/.test(stderr));
  await held.drop("second");
  await assert.rejects(searchCommand(held), ({ code, stderr }) => code === 1 && /dolly-second-system-snapshot\.json/.test(stderr));
}));
