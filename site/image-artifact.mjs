// Built images in this browser: an artifact's identity read from its own
// snapshot, and the bounded cache of the images the site builds: each one's
// snapshot a file of origin-private storage, indexed in IndexedDB.
//
// A snapshot is written to its file as it streams out of Wasm memory or out
// of its packs, and the artifact's bytes is that file. A Blob built from
// parts in memory is unreadable in Chrome once the parts exceed its
// in-memory blob space (500 MiB before the browser has been idle after
// starting, whatever the machine), a file is not. A file is deleted when its
// entry is replaced or evicted; a page that still holds the file then reads
// nothing, so an entry's bytes are read only for a build the entry outlives.
import { DOLLY_IMAGE_BUILD_ID } from "../page/generated.mjs";
import { imageInputs, imageInputsMatch } from "../page/image-inputs.mjs";
import { loadRecipeGraph } from "./dollyfile-graph.mjs";
import { recipeFileName } from "./dollyfile-view.mjs";
import { sha256 } from "../page/static-asset.mjs";
import { Sha256 } from "../page/sha256.mjs";
import { scanSnapshotRecords, MAX_SNAPSHOT_BYTES as snapshotSizeLimit } from "../page/snapshot-records.mjs";
import { DOLLY_SNAPSHOT_RECORD_FILE } from "../host/runtime/abi.mjs";
export { sha256 };

const STORE_DIRECTORY = "dolly-images";
// The store's files this page reads: a build may still read one whose entry
// was evicted, so it is left for a later sweep.
const held = new Set();

async function storeDirectory() {
  try {
    return await (await navigator.storage.getDirectory()).getDirectoryHandle(STORE_DIRECTORY, { create: true });
  } catch { return null; }
}

// A new file of the store for BYTELENGTH bytes, written piece by piece: write(piece), then
// close() for its File or abort() to delete it. Its room is taken at once, so that no later write meets
// the browser's limit for this site: where there is too little, the cached images go. Null without a store or room.
async function openStoreFile(byteLength) {
  return await roomyStoreFile(byteLength) ?? (await forgetCachedImages() ? roomyStoreFile(byteLength) : null);
}

async function roomyStoreFile(byteLength) {
  const directory = await storeDirectory(), name = crypto.randomUUID();
  let handle, writable;
  try {
    handle = await directory.getFileHandle(name, { create: true });
    writable = await handle.createWritable();
    await writable.truncate(byteLength);
    await writable.seek(0);
  } catch {
    await writable?.abort().catch(() => {});
    await directory?.removeEntry(name).catch(() => {});
    return null;
  }
  return {
    write: piece => writable.write(piece),
    async close() {
      await writable.close();
      return handle.getFile();
    },
    async abort() {
      await writable.abort().catch(() => {});
      await directory.removeEntry(name).catch(() => {});
    },
  };
}

// The File of a store file written through OPENED, which this page then holds.
async function storeFile(opened) {
  const file = await opened.close();
  held.add(file.name);
  return file;
}

// An artifact's identity read from its snapshot, SOURCE: a Blob, or the
// snapshot's bytes in pieces (an iterable of Uint8Array), which become a file
// of the store (a Blob in memory where the browser has no origin-private
// storage, or too little room). The snapshot is digested and checked as it passes; only the
// identity's files under /etc/dolly are held.
// A completed image the page hands a Worker, of this runtime and built from the
// recipe RECIPESHA256: its identity read again from its bytes.
export async function checkedImageArtifact(candidate, recipeSha256) {
  if (candidate?.buildId !== DOLLY_IMAGE_BUILD_ID || !(candidate.bytes instanceof Blob) || candidate.recipeSha256 !== recipeSha256) {
    throw new Error("Invalid completed image");
  }
  const artifact = await describeImageArtifact(candidate.bytes, candidate.recipeSha256, candidate.inputs);
  if (candidate.sha256 !== artifact.sha256) throw new Error("Completed image integrity mismatch");
  return artifact;
}

export async function describeImageArtifact(source, recipeSha256, inputs = [], byteLength = 0) {
  const blob = source instanceof Blob ? source : null, hash = new Sha256(), parts = [];
  const file = blob ? null : await openStoreFile(byteLength);
  const pieces = (async function* () {
    for await (const piece of blob ? blob.stream() : source) {
      hash.update(piece);
      if (file) await file.write(piece);
      else if (!blob) parts.push(new Blob([piece]));
      yield piece;
    }
  })();
  try {
    const { records, byteLength: scanned } = await scanSnapshotRecords(pieces, path => path.startsWith("/etc/dolly/"));
    const recipe = records.get("/etc/dolly/Dollyfile");
    if (recipe?.kind !== DOLLY_SNAPSHOT_RECORD_FILE || await sha256(recipe.data) !== recipeSha256 ||
        records.get("/etc/dolly/artifact")?.kind !== DOLLY_SNAPSHOT_RECORD_FILE) throw new Error("artifact recipe identity mismatch");
    // The artifact retains every recipe it was built from, by file name.
    const graph = await loadRecipeGraph(reference => {
      if (reference === "Dollyfile") return recipe.data;
      const path = `/etc/dolly/recipes/${recipeFileName(reference)}`;
      const record = records.get(path);
      if (record?.kind !== DOLLY_SNAPSHOT_RECORD_FILE) throw new Error(`artifact does not retain recipe ${reference}`);
      return record.data;
    }, "Dollyfile");
    return { buildId: DOLLY_IMAGE_BUILD_ID, recipeSha256, sha256: hash.hex(),
      inputs: imageInputs(inputs), hostRequirements: graph.root.hostRequirements,
      byteLength: scanned, manifest: [...records.keys()], bytes: blob ?? (file ? await storeFile(file) : new Blob(parts)) };
  } catch (error) {
    await file?.abort();
    throw error;
  }
}

async function databaseOperation(mode, operation) {
  const database = await new Promise((resolve, reject) => {
    const request = indexedDB.open("dolly-image-artifacts-v3", 3);
    request.onupgradeneeded = () => {
      // This database contains rebuildable images, never named user sessions.
      if (request.result.objectStoreNames.contains("images")) request.result.deleteObjectStore("images");
      request.result.createObjectStore("images", { keyPath: "id" });
      // Other runtime versions' pages keep their images' bytes here; this
      // version's are files of the store, named by their entries.
      request.result.createObjectStore("payloads");
    };
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
  try {
    return await new Promise((resolve, reject) => {
      const transaction = database.transaction(["images", "payloads"], mode);
      let request;
      transaction.oncomplete = () => resolve(request.result);
      transaction.onerror = transaction.onabort = () => reject(transaction.error ?? new Error("image cache transaction aborted"));
      try { request = operation(transaction.objectStore("images"), transaction.objectStore("payloads")); }
      catch (error) { transaction.abort(); reject(error); }
    });
  } finally { database.close(); }
}

export async function loadImageArtifactDescriptor(recipeSha256, inputs = []) {
  try {
    const id = `${DOLLY_IMAGE_BUILD_ID}:${recipeSha256}`;
    const record = await databaseOperation("readonly", store => store.get(id));
    if (record?.id !== id || record.buildId !== DOLLY_IMAGE_BUILD_ID || record.recipeSha256 !== recipeSha256 ||
        !/^[0-9a-f]{64}$/.test(record.sha256) || !Number.isSafeInteger(record.byteLength) ||
        record.byteLength <= 0 || record.byteLength > snapshotSizeLimit || typeof record.file !== "string" ||
        !imageInputsMatch(record.inputs, inputs)) return null;
    return record;
  } catch { return null; }
}

// The cached artifact DESCRIPTOR (its recipe, digest, size and inputs) names,
// its bytes the entry's file, or null when the entry holds another image or
// its file is missing or holds other bytes. Loading marks the entry used: the
// entries a build reads are evicted last.
export async function loadImageArtifact(descriptor) {
  try {
    const id = `${DOLLY_IMAGE_BUILD_ID}:${descriptor.recipeSha256}`;
    const entry = await databaseOperation("readwrite", store => {
      const request = store.get(id);
      request.onsuccess = () => {
        if (request.result?.sha256 === descriptor.sha256 && request.result.file) store.put({ ...request.result, usedAt: now() });
      };
      return request;
    });
    if (entry?.sha256 !== descriptor.sha256 || typeof entry.file !== "string") return null;
    const payload = await (await (await storeDirectory()).getFileHandle(entry.file)).getFile();
    if (payload.size !== descriptor.byteLength || payload.size <= 0 || payload.size > snapshotSizeLimit) return null;
    held.add(entry.file);
    const artifact = await describeImageArtifact(payload, descriptor.recipeSha256, descriptor.inputs);
    return artifact.sha256 === descriptor.sha256 ? artifact : null;
  } catch { return null; }
}

const now = () => performance.timeOrigin + performance.now();

// Rebuildable images only; a bounded cache so builds cannot fill browser storage.
export const IMAGE_CACHE_MAX_ENTRIES = 32;
const IMAGE_CACHE_MAX_BYTES = 8 * 1024 ** 3;

// The name of the store's file holding BLOB: its own name when it is one of
// the store's files, else a new file written from it.
async function storeFileOf(directory, blob) {
  if (blob instanceof File && held.has(blob.name)) return blob.name;
  const file = await openStoreFile(blob.size);
  if (!file) throw new Error("no room for the image");
  try {
    for await (const piece of blob.stream()) await file.write(piece);
    return (await file.close()).name;
  } catch (error) {
    await file.abort();
    throw error;
  }
}

export async function saveImageArtifact(artifact, slot = artifact.recipeSha256) {
  try {
    if (artifact.buildId !== DOLLY_IMAGE_BUILD_ID || !(artifact.bytes instanceof Blob) ||
        artifact.bytes.size !== artifact.byteLength || artifact.byteLength <= 0 ||
        artifact.byteLength > snapshotSizeLimit) return false;
    const directory = await storeDirectory();
    if (!directory) return false;
    const file = await storeFileOf(directory, artifact.bytes);
    const id = `${DOLLY_IMAGE_BUILD_ID}:${artifact.recipeSha256}`;
    const { buildId, recipeSha256, sha256, inputs, hostRequirements, byteLength } = artifact;
    const removed = [];
    try {
      await databaseOperation("readwrite", (store, payloads) => {
        const remove = entry => { store.delete(entry.id); payloads.delete(entry.id); if (entry.file) removed.push(entry.file); };
        const previous = store.get(id);
        previous.onsuccess = () => {
          if (previous.result && previous.result.file !== file) remove(previous.result);
          store.put({ buildId, recipeSha256, sha256, inputs, hostRequirements, byteLength, slot, id, file, usedAt: now() });
          // Publish and prune atomically: failed writes preserve the previous
          // entry, and concurrent writers cannot prune each other's newly
          // published data. This runtime's previous image in the slot goes
          // first, then the least recently used images beyond the entry and
          // byte bounds. Other versions' pages keep their images here too, so
          // another runtime's are only bounded.
          const kept = [], cursor = store.openCursor();
          cursor.onsuccess = () => {
            const entry = cursor.result?.value;
            if (entry) {
              if (entry.id !== id) {
                if (entry.buildId === DOLLY_IMAGE_BUILD_ID && entry.slot === slot) remove(entry);
                else kept.push(entry);
              }
              cursor.result.continue();
              return;
            }
            kept.sort((left, right) => (right.usedAt ?? right.savedAt ?? 0) - (left.usedAt ?? left.savedAt ?? 0));
            let total = byteLength;
            kept.forEach((entry, index) => {
              total += entry.byteLength;
              if (index + 1 >= IMAGE_CACHE_MAX_ENTRIES || total > IMAGE_CACHE_MAX_BYTES) remove(entry);
            });
          };
        };
        return previous;
      });
    } catch (error) {
      if (file !== artifact.bytes.name) await directory.removeEntry(file).catch(() => {});
      return false;
    }
    await deleteStoreFiles(directory, removed.filter(name => !held.has(name)));
    await sweepStore(directory).catch(() => {});
    return true;
  } catch { return false; }
}

// Every cached image but those this page reads, of whichever version: whether any went.
async function forgetCachedImages() {
  try {
    const names = [];
    await databaseOperation("readwrite", (store, payloads) => {
      const cursor = store.openCursor();
      cursor.onsuccess = () => {
        const entry = cursor.result?.value;
        if (!entry) return;
        if (!held.has(entry.file)) { store.delete(entry.id); payloads.delete(entry.id); names.push(entry.file); }
        cursor.result.continue();
      };
      return cursor;
    });
    await deleteStoreFiles(await storeDirectory(), names.filter(Boolean));
    return names.length > 0;
  } catch { return false; }
}

async function deleteStoreFiles(directory, names) {
  for (const name of names) await directory.removeEntry(name).catch(() => {});
}

// Files no entry names and this page does not hold, an hour after they were
// written: what a failed save or a closed page left, and the evicted files
// pages still read. Chrome lists a file being written under another name.
const SWEEP_AGE = 60 * 60 * 1000;
async function sweepStore(directory) {
  const named = new Set(await databaseOperation("readonly", store => store.getAll()).then(entries => entries.map(entry => entry.file)));
  for await (const [name, handle] of directory) {
    if (handle.kind !== "file" || named.has(name) || held.has(name) ||
        !/^[0-9a-f-]{36}$/.test(name) || (await handle.getFile()).lastModified > now() - SWEEP_AGE) continue;
    await directory.removeEntry(name).catch(() => {});
  }
}
