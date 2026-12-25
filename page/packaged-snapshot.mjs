// The images of an image directory as the page and the Worker load them: each
// one's metadata, checked against the catalog and the recipes the directory
// serves, and its packs: streamed into a booting kernel, or merged in path
// order into the image's canonical snapshot.
import { DOLLY_IMAGE_BUILD_ID } from "./generated.mjs";
import { DOLLY_IMAGES, directoryFetch, directoryJSON, packBase } from "./images.mjs";
import { imageInputs, imageInputsMatch, recipesDigest } from "./image-inputs.mjs";
import { hostRequirements } from "../host/requirements.mjs";
import { siteReference, decodeStaticAsset, hex } from "./static-asset.mjs";
import { scanSnapshotRecords, validateSnapshotPacks, snapshotHeader, recordHeader, MAX_SNAPSHOT_BYTES as snapshotSizeLimit } from "./snapshot-records.mjs";
import { DOLLY_SNAPSHOT_MAX_PATHS } from "../host/runtime/abi.mjs";
import { unretainedPath } from "./image-names.mjs";
import { noStore, openPackStore } from "./pack-store.mjs";
import { Sha256 } from "./sha256.mjs";
const definitionOf = image => DOLLY_IMAGES.find(definition => definition.image === image);
const encoder = new TextEncoder();

function validSnapshotPath(path) {
  return typeof path === "string" && path.startsWith("/") && path.length > 1 &&
    path.length <= 4096 && !path.includes("\\") && !path.includes("\0") &&
    !path.includes("//") &&
    !path.split("/").some((part) => part === "." || part === "..") &&
    !unretainedPath(path);
}

// The image a FROM, COPY or INSTALL row names: its recipe at that path and pin.
const referenced = ({ location, sha256 }) => DOLLY_IMAGES.find(candidate =>
  siteReference(candidate.dollyfile) === location && candidate.sha256 === sha256);

// The images IMAGE is built from, each once and before those built from it,
// IMAGE last; a cycle is refused.
function inputClosure(image, order = [], path = []) {
  if (path.includes(image)) throw new Error("packaged image cycle");
  if (order.includes(image)) return order;
  for (const reference of definitionOf(image).artifacts) {
    const dependency = referenced(reference);
    if (!dependency) throw new Error("packaged image input is missing");
    inputClosure(dependency.image, order, [...path, image]);
  }
  order.push(image);
  return order;
}

async function importMetadata(image) {
  try {
    return await directoryJSON(`dist/dolly-${image}-system-snapshot.json`);
  } catch {
    throw new Error(`The packaged ${image} snapshot is missing. Run npm run image -- ${image} first.`);
  }
}

// The metadata an image starts from: its own, checked against its catalog
// record (its recipes, the pins of its inputs, its modules). That the snapshots
// of its inputs are the ones it was built on is the build's and the release's
// to check (loadPackagedSnapshotMetadata, scripts/site-release.mjs).
export async function loadImageMetadata(image) {
  return checkedMetadata(image, await importMetadata(image), null);
}

// An image's metadata, checked against the catalog and the metadata of every
// image it is built from, which are fetched together.
export async function loadPackagedSnapshotMetadata(image) {
  const closure = inputClosure(image);
  const loaded = await Promise.all(closure.map(importMetadata));
  const checked = new Map();
  closure.forEach((name, index) => checked.set(name, checkedMetadata(name, loaded[index], checked)));
  return checked.get(image);
}

// METADATA, checked as IMAGE's against the catalog and CHECKED, the metadata
// of the images it is built from, unless CHECKED is null.
function checkedMetadata(image, metadata, checked) {
  if (metadata === null || typeof metadata !== "object" ||
      metadata.image !== image || metadata.buildId !== DOLLY_IMAGE_BUILD_ID ||
      metadata.formatVersion !== 2 || metadata.identityVersion !== 2 ||
      !Array.isArray(metadata.recipes) || recipesDigest(metadata.recipes) !== definitionOf(image).recipesSha256 ||
      JSON.stringify(hostRequirements(metadata.hostRequirements)) !== JSON.stringify(definitionOf(image).hostRequirements) ||
      !Number.isSafeInteger(metadata.byteLength) || metadata.byteLength <= 0 ||
      metadata.byteLength > snapshotSizeLimit || metadata.encoding !== "packs" ||
      !/^[0-9a-f]{64}$/.test(metadata.sha256) ||
      !Array.isArray(metadata.manifest) || metadata.manifest.length === 0 ||
      metadata.manifest.length > DOLLY_SNAPSHOT_MAX_PATHS) {
    throw new Error("The packaged system snapshot metadata does not match this Dolly build");
  }
  validateSnapshotPacks(metadata);
  const inputs = imageInputs(metadata.inputs);
  const references = [...new Set(definitionOf(image).artifacts.map(reference => reference.sha256))].sort();
  if (JSON.stringify(inputs.map(input => input.recipeSha256)) !== JSON.stringify(references)) {
    throw new Error("The packaged system snapshot has stale image inputs");
  }
  let manifestBytes = 0;
  // The Wasm reader validates ordering by UTF-8 bytes, not JS UTF-16 strings.
  for (const path of metadata.manifest) {
    if (!validSnapshotPath(path)) {
      throw new Error("The packaged system snapshot has an invalid retained-path manifest");
    }
    manifestBytes += encoder.encode(path).byteLength + 1;
  }
  if (manifestBytes > 8 * 1024 * 1024) {
    throw new Error("The packaged system snapshot manifest is too large");
  }
  for (const required of [
    "/etc/dolly/Dollyfile",
    "/etc/dolly/environment",
    "/etc/dolly/image",
    "/etc/dolly/recipes.lock",
  ]) {
    if (!metadata.manifest.includes(required)) {
      throw new Error(`The packaged system snapshot is missing ${required}`);
    }
  }
  if (checked === null) return metadata;
  const expectedInputs = definitionOf(image).artifacts.map(reference =>
    ({ recipeSha256: reference.sha256, sha256: checked.get(referenced(reference).image).sha256 }));
  if (!imageInputsMatch(inputs, expectedInputs)) throw new Error("The packaged system snapshot has stale image inputs");
  return metadata;
}

// An image is the records of its packs, each a gzip-compressed snapshot named
// by its digest, which images that hold the same files share. Each pack's
// compressed body, kept in this browser (pack-store.mjs) or downloaded and
// checked against its declared length. The consumer checks each part against
// its digest and then calls its verified(), which keeps a downloaded pack; a
// part it does not verify is not kept, or no longer.
// Packs are asked for ahead of the one being read, at most PREFETCH_PACKS of
// them and PREFETCH_BYTES of compressed bytes (one at least), and handed over
// in order: on a network their round trips overlap instead of adding up.
// A store not open in STORE_WAIT ms is not waited for: until it opens, packs are downloaded, also
// those it holds, and not kept. One whose downloads failed, as without a network, waits
// STORE_LAST_WAIT ms for it.
const PREFETCH_PACKS = 8, PREFETCH_BYTES = 64 * 1024 * 1024, STORE_WAIT = 5000, STORE_LAST_WAIT = 60_000;
async function* packagedSnapshotParts(metadata, signal) {
  const packs = validateSnapshotPacks(metadata), opening = openPackStore(metadata.image, packs);
  const storeWithin = milliseconds => new Promise(resolve => {
    const waiting = setTimeout(resolve, milliseconds, noStore);
    void opening.then(opened => { clearTimeout(waiting); resolve(opened); });
  });
  let store = await storeWithin(STORE_WAIT);
  void opening.then(opened => { store = opened; });
  const opened = async pack => {
    const { kept, keeping } = store, part = await kept(pack);
    return part ? { part, downloaded: false }
      : { part: await keeping(pack, downloadedPack(pack, signal, async () => (await storeWithin(STORE_LAST_WAIT)).kept(pack))), downloaded: true };
  };
  const ahead = [];
  let next = 0, aheadBytes = 0, complete = false;
  try {
    while (next < packs.length || ahead.length) {
      signal?.throwIfAborted();
      while (next < packs.length && (!ahead.length ||
             ahead.length < PREFETCH_PACKS && aheadBytes + packs[next].encodedByteLength <= PREFETCH_BYTES)) {
        const pack = packs[next++], opening = opened(pack);
        opening.catch(() => {});
        ahead.push({ pack, opening });
        aheadBytes += pack.encodedByteLength;
      }
      const { pack, opening } = ahead.shift();
      aheadBytes -= pack.encodedByteLength;
      const { part } = await opening;
      let verified = false;
      try {
        yield { ...pack, body: part.body, verified: () => { verified = true; return part.keep(); } };
      } finally {
        if (!verified) await part.discard();
      }
    }
    complete = true;
  } finally {
    // Packs asked for and never read: their downloads stop and are not kept;
    // a kept one stays kept.
    for (const { opening } of ahead) {
      void opening.then(({ part, downloaded }) => {
        void part.body.cancel().catch(() => {});
        if (downloaded) void part.discard();
      }, () => {});
    }
    void opening.then(opened => opened.close(complete));
  }
}

// A pack's download that fails, before its body or midway through it, is asked for again, whole, at
// most PACK_DOWNLOADS times in all; the bytes already handed on are skipped. A network that breaks a
// long download now and then no longer ends the start (2026-11-21: 60 of 496 MiB, then "FATAL
// network error"). After the last, keptCopy() gives the store's copy, if it has one. The first
// download starts at once, as the prefetch asks.
const PACK_DOWNLOADS = 3;
function downloadedPack(pack, signal, keptCopy) {
  const url = new URL(`${pack.sha256}.snapshot.gz`, packBase), fetchRequest = directoryFetch ?? fetch;
  const init = { cache: "force-cache", credentials: "same-origin", redirect: "error", signal };
  let downloads = 0, delivered = 0, position = 0;
  const download = async () => {
    downloads++;
    position = 0;
    const response = await decodeStaticAsset(await fetchRequest(url, init), url, init, pack.encodedByteLength, fetchRequest);
    if (!response.ok || !response.body) throw new Error(`snapshot returned HTTP ${response.status}`);
    const declared = response.headers.get("content-length");
    if (declared !== null && Number(declared) !== pack.encodedByteLength) throw new Error("snapshot HTTP content length mismatch");
    return response.body.getReader();
  };
  let reader = download();
  reader.catch(() => {});
  return new ReadableStream({
    async pull(controller) {
      for (;;) {
        try {
          const { done, value } = await (await reader).read();
          if (done) {
            if (delivered !== pack.encodedByteLength) throw new Error("snapshot ended early");
            controller.close();
            return;
          }
          const skipped = Math.min(value.length, Math.max(0, delivered - position));
          position += value.length;
          if (skipped === value.length) continue;
          delivered += value.length - skipped;
          controller.enqueue(value.subarray(skipped));
          return;
        } catch (error) {
          void reader.then(broken => broken.cancel().catch(() => {}), () => {});
          if (signal?.aborted) throw error;
          if (downloads < PACK_DOWNLOADS) reader = download();
          else {
            const kept = await keptCopy?.();
            keptCopy = undefined;
            if (!kept) throw new Error(`pack ${pack.sha256} failed in ${downloads} downloads: ${error.message}`);
            position = 0;
            reader = Promise.resolve(kept.body.getReader());
          }
          reader.catch(() => {});
        }
      }
    },
    async cancel(reason) {
      await (await reader.catch(() => null))?.cancel(reason);
    },
  }, { highWaterMark: 0 });
}

const gunzip = body => body.pipeThrough(new DecompressionStream("gzip"));

// The chunks of `body`; a consumer that stops early cancels it. No reader here or in the page's other
// files calls releaseLock(): nobody reads these streams again, and a WebKit from before November 2026
// whose garbage collection falls into that call waits for itself for ever (bugs.webkit.org/330031).
async function* chunksOf(body, signal) {
  const reader = body.getReader();
  let finished = false;
  try {
    for (;;) {
      signal?.throwIfAborted();
      const { done, value } = await reader.read();
      if (done) break;
      yield value;
    }
    finished = true;
  } finally {
    if (!finished) await reader.cancel().catch(() => {});
  }
}

async function readBytes(body, length, signal) {
  const bytes = new Uint8Array(length);
  let offset = 0;
  for await (const chunk of chunksOf(body, signal)) {
    if (chunk.length > length - offset) throw new Error("snapshot exceeds declared size");
    bytes.set(chunk, offset);
    offset += chunk.length;
  }
  if (offset !== length) throw new Error("snapshot integrity mismatch");
  return bytes;
}

// The stream of `bytes` in pieces of at most 1 MiB. DecompressionStream gives a
// piece's output as one buffer, so these are a few MiB each. WebKit with iOS's
// room for memories (test/fixtures/ios-cage.js) stops making buffers under
// 512 KiB once it holds 16 to 128 MiB of them, and a pack read in 16 KiB pieces
// made about 100 MB of such buffers before they were collected: "Out of memory".
function streamOf(bytes) {
  let offset = 0;
  return new ReadableStream({
    pull(controller) {
      const end = Math.min(offset + 1024 * 1024, bytes.length);
      controller.enqueue(bytes.subarray(offset, end));
      offset = end;
      if (offset === bytes.length) controller.close();
    },
  }, { highWaterMark: 0 });
}

// WebCrypto's SHA-256 is native (1.3 GiB a second against 0.2 here) and takes one buffer:
// Chrome 156 and Firefox 155 digested 1.99 GiB and refused 2 GiB.
const WEBCRYPTO_BYTES = 2 ** 31 - 2 ** 24;

// Each part's bytes go to `write` as they arrive and are checked against the
// pack's digest before `endPart` and before another part is read; a mismatch
// ends the restore. A pack WebCrypto takes is kept for it; a larger one is
// hashed as it arrives and not kept.
export async function streamPackagedSystemSnapshot(metadata, write, endPart, signal) {
  for await (const part of packagedSnapshotParts(metadata, signal)) {
    const bytes = part.byteLength <= WEBCRYPTO_BYTES ? new Uint8Array(part.byteLength) : null;
    const hash = bytes ? null : new Sha256();
    let size = 0;
    for await (const chunk of chunksOf(gunzip(part.body), signal)) {
      if (chunk.length > part.byteLength - size) throw new Error("snapshot exceeds declared size");
      if (bytes) bytes.set(chunk, size); else hash.update(chunk);
      await write(chunk);
      size += chunk.length;
    }
    if (size !== part.byteLength || (bytes ? hex(await crypto.subtle.digest("SHA-256", bytes)) : hash.hex()) !== part.sha256) {
      throw new Error("snapshot integrity mismatch");
    }
    await endPart();
    await part.verified();
  }
}


function compareBytes(left, right) {
  for (let index = 0; index < Math.min(left.length, right.length); index += 1) {
    if (left[index] !== right[index]) return left[index] - right[index];
  }
  return left.length - right.length;
}

// One pack's bytes, decompressed again as its records are reached in path order.
class PackReader {
  constructor(compressed) {
    this.chunks = chunksOf(gunzip(streamOf(compressed)));
    this.chunk = new Uint8Array(0);
    this.position = 0; // the pack offset of this.chunk
  }

  // The pack's bytes [offset, offset + length), skipping those before it.
  async *read(offset, length) {
    const end = offset + length;
    while (this.position < end) {
      if (this.chunk.length === 0) {
        const { done, value } = await this.chunks.next();
        if (done) throw new Error("truncated snapshot pack");
        this.chunk = value;
      }
      const start = Math.max(offset - this.position, 0), taken = Math.min(this.chunk.length, end - this.position);
      if (taken > start) yield this.chunk.subarray(start, taken);
      this.chunk = this.chunk.subarray(taken);
      this.position += taken;
    }
  }

  close() { return this.chunks.return(); }
}

// Checks every pack against its hash as it decompresses, keeping only its
// compressed bytes and where its records lie; returns the image's records in
// path order, each pack's read from its bytes decompressed once more.
async function packedRecords(metadata, signal) {
  const records = [];
  for await (const part of packagedSnapshotParts(metadata, signal)) {
    const pack = { compressed: await readBytes(part.body, part.encodedByteLength, signal), unread: 0 };
    const hash = new Sha256();
    const scanned = await scanSnapshotRecords((async function* () {
      for await (const chunk of chunksOf(gunzip(streamOf(pack.compressed)), signal)) {
        hash.update(chunk);
        yield chunk;
      }
    })(), () => false);
    if (scanned.byteLength !== part.byteLength || hash.hex() !== part.sha256) throw new Error("snapshot integrity mismatch");
    await part.verified();
    for (const [path, { kind, offset, size }] of scanned.records) {
      records.push({ pack, kind, path: encoder.encode(path), offset, size });
      pack.unread += 1;
    }
  }
  records.sort((left, right) => compareBytes(left.path, right.path));
  return (async function* () {
    yield snapshotHeader(records.length);
    for (const { pack, kind, path, offset, size } of records) {
      yield recordHeader(kind, path, size);
      pack.reader ??= new PackReader(pack.compressed);
      yield* pack.reader.read(offset, size);
      if (--pack.unread === 0) {
        await pack.reader.close();
        pack.reader = pack.compressed = null;
      }
    }
  })();
}

// Joins pieces into chunks of 1 MiB, the last one shorter.
async function* joined(pieces) {
  const size = 1024 * 1024;
  let chunk = new Uint8Array(size), used = 0;
  for await (let piece of pieces) {
    while (piece.length !== 0) {
      const taken = Math.min(piece.length, size - used);
      chunk.set(piece.subarray(0, taken), used);
      used += taken;
      piece = piece.subarray(taken);
      if (used === size) {
        yield chunk;
        chunk = new Uint8Array(size);
        used = 0;
      }
    }
  }
  if (used !== 0) yield chunk.subarray(0, used);
}

// The image's canonical snapshot in chunks, merged from its packs as they are
// read: the page holds the packs' compressed bytes, not the image. Every pack
// matches its hash before the first chunk; the chunks end in an error, not
// their end, unless together they match the image's hash.
export async function packagedSystemSnapshot(metadata, signal) {
  const pieces = await packedRecords(metadata, signal);
  return (async function* () {
    const hash = new Sha256();
    let size = 0;
    for await (const chunk of joined(pieces)) {
      if (chunk.length > metadata.byteLength - size) throw new Error("snapshot exceeds declared size");
      size += chunk.length;
      hash.update(chunk);
      yield chunk;
    }
    if (size !== metadata.byteLength || hash.hex() !== metadata.sha256) throw new Error("packed snapshot integrity mismatch");
  })();
}
