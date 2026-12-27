import { createHash } from "node:crypto";
import { createReadStream } from "node:fs";
import { open, readFile } from "node:fs/promises";
import { join, resolve } from "node:path";
import { createGunzip } from "node:zlib";
import { decodeSnapshotHeader, snapshotHeader, validateSnapshotPacks } from "../page/snapshot-records.mjs";
import { DOLLY_SNAPSHOT_HEADER_BYTES as HEADER } from "../host/runtime/abi.mjs";

// An image's snapshot as a directory holds it: dolly-IMAGE-system.snapshot or, once that file is gone, the packs its
// metadata names. Whatever reads a snapshot reads it here: bytes that are missing or not the metadata's are an error,
// so no check passes over an image.
const CHUNK = 4 * 1024 * 1024;

// CHUNKS taken in pieces of the caller's length.
export function sequence(chunks, name) {
  const iterator = chunks[Symbol.asyncIterator]();
  let held = Buffer.alloc(0);
  // At most LENGTH bytes, at least one.
  const some = async length => {
    while (!held.length) {
      const { value, done } = await iterator.next();
      if (done) throw new Error(`${name}: truncated snapshot record`);
      held = value;
    }
    const bytes = held.subarray(0, length);
    held = held.subarray(bytes.length);
    return bytes;
  };
  async function* take(length) {
    for (let done = 0; done < length;) {
      const bytes = await some(Math.min(CHUNK, length - done));
      done += bytes.length;
      yield bytes;
    }
  }
  return { take,
    exact: async length => { const parts = []; for await (const part of take(length)) parts.push(part); return parts.length === 1 ? parts[0] : Buffer.concat(parts); },
    ended: async () => !held.length && (await iterator.next()).done };
}

const decompressed = (directory, pack) => {
  const file = createReadStream(resolve(directory, `packs/${pack.sha256}.snapshot.gz`)), bytes = createGunzip({ chunkSize: 1024 * 1024 });
  file.on("error", error => bytes.destroy(error));
  bytes.on("close", () => file.destroy());
  return file.pipe(bytes);
};

// PACK's bytes after its header, checked as they end.
async function* packRecords(directory, pack, name) {
  const hash = createHash("sha256");
  let at = 0;
  for await (const chunk of decompressed(directory, pack)) {
    hash.update(chunk);
    if (at + chunk.length > HEADER) yield chunk.subarray(Math.max(0, HEADER - at));
    at += chunk.length;
  }
  if (at !== pack.byteLength || hash.digest("hex") !== pack.sha256) throw new Error(`${name}: pack ${pack.sha256} is not what its name says`);
}

async function packCount(directory, pack, name) {
  const stream = decompressed(directory, pack);
  try { return decodeSnapshotHeader(await sequence(stream, name).exact(HEADER)); }
  finally { stream.destroy(); }
}

// The snapshot METADATA describes, in DIRECTORY: chunks(), all its bytes in order, whose end throws if they are not the
// metadata's, and range(offset, length), of one record's data. Ranges in rising order read each pack once.
export async function openSnapshot(directory, metadata) {
  const name = metadata.image;
  const handle = await open(resolve(directory, `dolly-${name}-system.snapshot`)).catch(error => {
    if (error.code === "ENOENT" && metadata.encoding === "packs") return null;
    throw error;
  });
  const packs = handle ? [] : validateSnapshotPacks(metadata);
  async function* fileRange(offset, length) {
    for (let done = 0; done < length;) {
      const { buffer, bytesRead } = await handle.read(Buffer.allocUnsafe(Math.min(CHUNK, length - done)), 0, Math.min(CHUNK, length - done), offset + done);
      if (!bytesRead) throw new Error(`${name}: truncated snapshot record`);
      done += bytesRead;
      yield buffer.subarray(0, bytesRead);
    }
  }
  async function* merged() {
    let records = 0;
    for (const pack of packs) records += await packCount(directory, pack, name);
    yield Buffer.from(snapshotHeader(records));
    for (const pack of packs) yield* packRecords(directory, pack, name);
  }
  // Where each pack's records begin in the snapshot: its packs are its records in order, cut in pieces.
  let end = HEADER;
  const parts = packs.map(pack => { const start = end; end += pack.byteLength - HEADER; return { pack, start, end }; });
  let cursor = null;
  async function* packRange(offset, length) {
    if (!length) return;
    const part = parts.find(({ start, end }) => offset >= start && offset < end);
    if (cursor?.part !== part || cursor.at > offset) {
      await cursor?.bytes.return();
      const bytes = packRecords(directory, part.pack, name);
      cursor = { part, at: part.start, bytes, sequence: sequence(bytes, name) };
    }
    const here = cursor;
    for await (const skipped of here.sequence.take(offset - here.at)) here.at += skipped.length;
    for await (const bytes of here.sequence.take(length)) { here.at += bytes.length; yield bytes; }
  }
  async function* chunks() {
    if (handle && (await handle.stat()).size !== metadata.byteLength) throw new Error(`${name}: snapshot mismatch`);
    const hash = createHash("sha256");
    let size = 0;
    for await (const chunk of handle ? fileRange(0, metadata.byteLength) : merged()) {
      hash.update(chunk);
      size += chunk.length;
      yield chunk;
    }
    if (size !== metadata.byteLength || hash.digest("hex") !== metadata.sha256) throw new Error(`${name}: snapshot mismatch`);
  }
  return { metadata, chunks, range: handle ? fileRange : packRange,
    close: async () => { await handle?.close(); await cursor?.bytes.return(); } };
}

const readMetadata = async (directory, image) => {
  const metadata = JSON.parse(await readFile(join(directory, `dolly-${image}-system-snapshot.json`), "utf8"));
  if (metadata.image !== image) throw new Error(`${image}: its metadata is of ${metadata.image}`);
  return metadata;
};

export async function withSnapshot(directory, image, use) {
  const snapshot = await openSnapshot(directory, await readMetadata(directory, image));
  try { return await use(snapshot); } finally { await snapshot.close(); }
}

// IMAGE's whole snapshot in one Buffer.
export const readSnapshot = (directory, image) => withSnapshot(directory, image, async snapshot => {
  const bytes = Buffer.allocUnsafe(snapshot.metadata.byteLength);
  let at = 0;
  for await (const chunk of snapshot.chunks()) {
    if (at + chunk.length > bytes.length) throw new Error(`${image}: snapshot mismatch`);
    at += chunk.copy(bytes, at);
  }
  return bytes;
});

// Throws unless DIRECTORY holds IMAGE's bytes whole.
export const checkSnapshot = (directory, image) => withSnapshot(directory, image, async snapshot => {
  for await (const chunk of snapshot.chunks()) void chunk;
});
