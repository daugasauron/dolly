#!/usr/bin/env node
import { createHash, randomUUID } from "node:crypto";
import { readLargeFile, sha256 as digest } from "./sha256.mjs";
import { createWriteStream } from "node:fs";
import { link, mkdir, readFile, readdir, rename, rm, stat, writeFile } from "node:fs/promises";
import { resolve } from "node:path";
import { pipeline } from "node:stream/promises";
import { createGzip } from "node:zlib";
import { decodeSnapshotRecords, decodeSnapshotHeader, decodeRecordHeader, snapshotHeader, recordHeader,
  validateSnapshotPacks } from "../page/snapshot-records.mjs";
import { DOLLY_SNAPSHOT_HEADER_BYTES, DOLLY_SNAPSHOT_RECORD_HEADER_BYTES } from "../host/runtime/abi.mjs";
import { metadataJson } from "./image-directory.mjs";
import { openSnapshot, sequence } from "./image-snapshot.mjs";

// A record is either decoded (`data`) or indexed in a snapshot file on disk
// (`byteLength`, `source`, `offset`); the catalog is never held in memory.
const CHUNK_BYTES = 4 * 1024 * 1024;
const decoder = new TextDecoder("utf-8", { fatal: true, ignoreBOM: true });
const recordLength = record => record.byteLength ?? record.data.length;
const recordKey = (kind, path) => createHash("sha256").update(`${kind}\0${path}\0`);

export function splitSnapshotRecords(records) {
  const entries = [...records].map(([path, record]) => ({ path, record, encodedPath: Buffer.from(path) }))
    .sort((left, right) => Buffer.compare(left.encodedPath, right.encodedPath));
  const parts = [];
  let part = new Map(), size = DOLLY_SNAPSHOT_HEADER_BYTES;
  const finish = () => {
    if (part.size) parts.push(part);
    part = new Map(); size = DOLLY_SNAPSHOT_HEADER_BYTES;
  };
  for (const { path, record, encodedPath } of entries) {
    const length = DOLLY_SNAPSHOT_RECORD_HEADER_BYTES + encodedPath.length + recordLength(record);
    if (size + length > 4 * 1024 * 1024) finish();
    part.set(path, record);
    size += length;
    // Large files stand alone. Path landmarks let later packs stabilize after
    // small edits without tying their boundaries to the catalog's image names.
    if (size >= 4 * 1024 * 1024 || (size >= 2 * 1024 * 1024 &&
        (createHash("sha256").update(encodedPath).digest()[0] & 31) === 0)) finish();
  }
  finish();
  return parts;
}

async function* indexedData(record) {
  const hash = recordKey(record.kind, record.path);
  for await (const chunk of record.source.range(record.offset, record.byteLength)) {
    hash.update(chunk);
    yield chunk;
  }
  if (hash.digest("hex") !== record.key) throw new Error(`${record.source.metadata.image}: packed record mismatch: ${record.path}`);
}

async function* decodedData(record) {
  for (let at = 0; at < record.data.length; at += CHUNK_BYTES) yield record.data.subarray(at, at + CHUNK_BYTES);
}

// Encodes like encodeSnapshotRecords, as chunks of at least CHUNK_BYTES.
async function* snapshotChunks(records, readData) {
  const entries = [...records].map(([path, record]) => ({ encodedPath: Buffer.from(path), record }))
    .sort((left, right) => Buffer.compare(left.encodedPath, right.encodedPath));
  let pending = [snapshotHeader(entries.length)], size = pending[0].length;
  for (const { encodedPath, record } of entries) {
    pending.push(recordHeader(record.kind, encodedPath, recordLength(record)));
    size += pending.at(-1).length;
    for await (const chunk of readData(record)) {
      pending.push(chunk);
      size += chunk.length;
      if (size >= CHUNK_BYTES) { yield Buffer.concat(pending); pending = []; size = 0; }
    }
  }
  if (size) yield Buffer.concat(pending);
}

// Writes PACKS/SHA256.snapshot.gz.
async function writeSnapshotPack(packs, records, readData) {
  const hash = createHash("sha256"), temporary = resolve(packs, `${randomUUID()}.tmp`);
  let byteLength = 0;
  try {
    await pipeline(async function* () {
      for await (const chunk of snapshotChunks(records, readData)) {
        hash.update(chunk);
        byteLength += chunk.length;
        yield chunk;
      }
    }, createGzip({ level: 6 }), createWriteStream(temporary));
    const sha256 = hash.digest("hex"), path = resolve(packs, `${sha256}.snapshot.gz`);
    await rename(temporary, path);
    return { sha256, byteLength, encodedByteLength: (await stat(path)).size };
  } finally { await rm(temporary, { force: true }); }
}

// A pack is named by its digest, so one the STORE already holds, from a build or an
// earlier packaging, is linked into DIRECTORY rather than compressed again.
async function linkSnapshotPack(store, directory, records) {
  const hash = createHash("sha256");
  let byteLength = 0;
  for await (const chunk of snapshotChunks(records, indexedData)) {
    hash.update(chunk);
    byteLength += chunk.length;
  }
  const sha256 = hash.digest("hex");
  const pack = await stat(resolve(store, `${sha256}.snapshot.gz`)).then(({ size }) => ({ sha256, byteLength, encodedByteLength: size }),
    error => { if (error.code === "ENOENT") return writeSnapshotPack(store, records, indexedData); throw error; });
  await link(resolve(store, `${pack.sha256}.snapshot.gz`), resolve(directory, "packs", `${pack.sha256}.snapshot.gz`)).catch(error => {
    if (error.code !== "EEXIST") throw error;
  });
  return pack;
}

export async function snapshotPacksPresent(directory, metadata) {
  if (metadata.encoding !== "packs") return false;
  const present = await Promise.all(validateSnapshotPacks(metadata).map(async pack => {
    try { return (await stat(resolve(directory, "packs", `${pack.sha256}.snapshot.gz`))).size === pack.encodedByteLength; }
    catch (error) { if (error.code === "ENOENT") return false; throw error; }
  }));
  return present.every(Boolean);
}

export async function ensureSnapshotPacks(directory, metadata) {
  if (await snapshotPacksPresent(directory, metadata)) return metadata;
  const bytes = await readLargeFile(resolve(directory, `dolly-${metadata.image}-system.snapshot`));
  if (bytes.length !== metadata.byteLength || digest(bytes) !== metadata.sha256) throw new Error("snapshot mismatch");
  await mkdir(resolve(directory, "packs"), { recursive: true });
  const packs = [];
  for (const records of splitSnapshotRecords(decodeSnapshotRecords(bytes))) {
    packs.push(await writeSnapshotPack(resolve(directory, "packs"), records, decodedData));
  }
  const result = { ...metadata, encoding: "packs", packs };
  validateSnapshotPacks(result);
  return result;
}

// Reads the snapshot SOURCE once, sequentially, keeping one chunk and the record
// index: path, kind, size, offset and content key. The structure is
// validated in full by the acceptance step, which merges the packs again.
async function indexSnapshot(source) {
  const { image, byteLength: length } = source.metadata, bytes = sequence(source.chunks(), image), records = [];
  let position = DOLLY_SNAPSHOT_HEADER_BYTES;
  for (let left = decodeSnapshotHeader(await bytes.exact(DOLLY_SNAPSHOT_HEADER_BYTES)); left; left -= 1) {
    const { kind, pathLength, size: byteLength } = decodeRecordHeader(await bytes.exact(DOLLY_SNAPSHOT_RECORD_HEADER_BYTES));
    const offset = position + DOLLY_SNAPSHOT_RECORD_HEADER_BYTES + pathLength;
    if (offset + byteLength > length) throw new Error(`${image}: invalid snapshot record size`);
    const path = decoder.decode(await bytes.exact(pathLength)), hash = recordKey(kind, path);
    for await (const chunk of bytes.take(byteLength)) hash.update(chunk);
    records.push({ key: hash.digest("hex"), path, kind, byteLength, source, offset });
    position = offset + byteLength;
  }
  if (!await bytes.ended()) throw new Error(`${image}: trailing snapshot bytes`);
  return records;
}

// Packs the images whose metadata DIRECTORY holds, from their snapshots in
// SNAPSHOTS (image-snapshot.mjs), into DIRECTORY/packs as hard links to the store SNAPSHOTS/packs,
// where a pack not yet there is written: both on one filesystem.
export async function shareSnapshots(directory, snapshots) {
  const images = [], identical = new Map();
  try {
    for (const name of (await readdir(directory)).sort()) {
      if (!/^dolly-.+-system-snapshot\.json$/.test(name)) continue;
      const metadata = JSON.parse(await readFile(resolve(directory, name), "utf8"));
      const image = { metadata, name, packs: [], records: 0, packed: 0, source: await openSnapshot(snapshots, metadata) };
      images.push(image);
      for (const record of await indexSnapshot(image.source)) {
        image.records += 1;
        let shared = identical.get(record.key);
        if (!shared) { shared = { ...record, images: [] }; identical.set(record.key, shared); }
        shared.images.push(image);
      }
    }
    // Group identical records by the images that need them. This keeps request
    // counts small while each file's bytes appear in exactly one published pack.
    const groups = new Map();
    for (const shared of identical.values()) {
      const key = shared.images.map(image => image.metadata.image).join(",");
      if (!groups.has(key)) groups.set(key, { images: shared.images, records: new Map() });
      groups.get(key).records.set(shared.path, shared);
    }
    const store = resolve(snapshots, "packs");
    await Promise.all([store, resolve(directory, "packs")].map(path => mkdir(path, { recursive: true })));
    const packs = new Set();
    let packedBytes = 0;
    for (const group of groups.values()) {
      for (const records of splitSnapshotRecords(group.records)) {
        const pack = await linkSnapshotPack(store, directory, records);
        packs.add(pack.sha256);
        packedBytes += pack.encodedByteLength;
        for (const image of group.images) {
          image.packs.push(pack);
          image.packed += records.size;
        }
      }
    }
    for (const image of images) {
      if (image.packed !== image.records) throw new Error(`${image.name}: packed reconstruction mismatch`);
      image.packs.sort((left, right) => left.sha256.localeCompare(right.sha256));
      const metadata = { ...image.metadata, encoding: "packs", packs: image.packs };
      validateSnapshotPacks(metadata);
      await writeFile(resolve(directory, image.name), metadataJson(metadata));
    }
    console.log(`dolly: ${images.length} images share ${packs.size} packs (${packedBytes} compressed bytes)`);
    return { images: images.length, packs: packs.size, packedBytes };
  } finally { await Promise.all(images.map(image => image.source.close())); }
}
if (process.argv[1] === import.meta.filename) await shareSnapshots(resolve(process.argv[2]), resolve(process.argv[3]));
