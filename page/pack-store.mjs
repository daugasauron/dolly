// The packs this browser has read, kept in origin-private storage so that an
// image starts again, and a session saved on it opens, without downloading
// them. A pack is a file named by its SHA-256, written as its bytes stream to
// the reader and kept only once the reader has checked them against that
// digest; a kept pack is checked the same way at every use, and removed when
// it fails. Every image read leaves a record of its packs; once no image is
// being read on the origin, what the records of this runtime's images do not
// name is removed. A build forgets the images it read that the image cache
// holds, so each is kept once. Only the page and its Workers write here, from
// an image's trusted metadata; nothing of the guest reaches it: a directory the
// guest names (packages@0's, read with the fetch its Worker gives images.mjs)
// is not kept.
import { DOLLY_IMAGE_BUILD_ID } from "./generated.mjs";
import { directoryFetch, packBase } from "./images.mjs";
import { sha256 } from "./static-asset.mjs";

const STORE = "dolly-packs", LOCK = "dolly-packs", UNWRITTEN = 64 * 1024 * 1024;
const encoder = new TextEncoder();
// A site built again keeps its packs' address, and so has one record for an image.
const recordName = image => sha256(encoder.encode(`${packBase.href}\0${image}`));

async function storeDirectories() {
  const root = await (await navigator.storage.getDirectory()).getDirectoryHandle(STORE, { create: true });
  const [packs, records] = await Promise.all(["packs", "images"].map(name => root.getDirectoryHandle(name, { create: true })));
  return { packs, records };
}

// Holds the store's lock in MODE until the function it resolves to is
// called, which resolves once the lock is released.
const hold = mode => new Promise((held, refused) => {
  const released = navigator.locks.request(LOCK, { mode }, () => new Promise(release => held(() => {
    release();
    return released;
  })));
  released.catch(refused);
});

async function writeFile(directory, name, data) {
  const writable = await (await directory.getFileHandle(name, { create: true })).createWritable();
  await writable.write(data);
  await writable.close();
}

// Where the browser refuses origin-private storage or Web Locks (and in
// Node), every pack is downloaded.
export const noStore = {
  kept: async () => null,
  keeping: async (pack, body) => ({ body, keep() {}, discard() {} }),
  close() {},
};

// The store as the reader of IMAGE's PACKS uses it: kept(pack) is a pack's
// part read from here, or null; keeping(pack, body) the part of a download,
// written here as it is read. A part's keep() is called once its bytes match
// the pack's digest, discard() otherwise. close(complete) ends the reading;
// while it lasts, nothing is removed. The browser may take a minute to open the
// store, or never do: the reader goes on without it (packaged-snapshot.mjs).
export async function openPackStore(image, packs) {
  if (directoryFetch) return noStore;
  let store, release;
  try {
    store = await storeDirectories();
    release = await hold("shared");
    const record = { buildId: DOLLY_IMAGE_BUILD_ID, packs: packs.map(pack => pack.sha256) };
    await writeFile(store.records, await recordName(image), JSON.stringify(record));
  } catch {
    release?.();
    return noStore;
  }
  const stored = new Set();
  let unwritten = 0;
  return {
    async kept(pack) {
      try {
        const file = await (await store.packs.getFileHandle(pack.sha256)).getFile();
        if (file.size !== pack.encodedByteLength) return null;
        return { body: file.stream(), keep() {}, discard: () => store.packs.removeEntry(pack.sha256).catch(() => {}) };
      } catch { return null; }
    },
    // Written beside the reading, which waits for no write: Firefox may take seconds to make a file. The
    // bytes a slow disk has not taken are held, at most UNWRITTEN of them; past that the pack goes unkept.
    async keeping(pack, body) {
      let unkept = false;
      const opening = store.packs.getFileHandle(pack.sha256, { create: true }).then(handle => handle.createWritable());
      let written = opening;
      const discard = () => {
        unkept = true;
        written = opening.then(writable => writable.abort()).catch(() => {});
        stored.add(written);
      };
      written.catch(discard);
      return {
        body: body.pipeThrough(new TransformStream({
          transform(chunk, controller) {
            if (!unkept && unwritten + chunk.byteLength > UNWRITTEN) discard();
            if (!unkept) {
              unwritten += chunk.byteLength;
              written = written.then(async () => { if (!unkept) await (await opening).write(chunk); })
                .finally(() => { unwritten -= chunk.byteLength; });
              written.catch(() => { if (!unkept) discard(); });
            }
            controller.enqueue(chunk);
          },
        })),
        // The file holds what was written only once it is closed.
        keep() { if (!unkept) stored.add(written.then(async () => { if (!unkept) await (await opening).close(); }).catch(() => {})); },
        discard,
      };
    },
    close(complete) {
      void Promise.all(stored).then(release).then(() => complete &&
        navigator.locks.request(LOCK, { ifAvailable: true }, lock => lock && prune(store))).catch(() => {});
    },
  };
}

// Stops keeping the packs of IMAGES of this image directory, which the page
// holds otherwise (a build's inputs, decoded in the site's image cache): their
// records go, and with them every pack no other record names; while an image is
// being read on the origin, the next read to complete removes those.
export async function forgetImages(images) {
  if (directoryFetch || !images.length) return;
  try {
    const store = await storeDirectories();
    for (const image of images) await store.records.removeEntry(await recordName(image)).catch(() => {});
    await navigator.locks.request(LOCK, { ifAvailable: true }, lock => lock && prune(store));
  } catch {}
}

// Removes the records of another runtime's images, then every pack the
// remaining records do not name. An image rebuilt since it was last read keeps
// its former packs until it is read again, and one its directory no longer has
// until the runtime changes: an image's page knows its own record alone
// (images.mjs), and a published directory never changes.
async function prune({ packs, records }) {
  const used = new Set(), stale = [], unused = [];
  for await (const [name, handle] of records) {
    try {
      const record = JSON.parse(await (await handle.getFile()).text());
      if (record.buildId === DOLLY_IMAGE_BUILD_ID) {
        for (const pack of record.packs) used.add(pack);
        continue;
      }
    } catch {}
    stale.push(name);
  }
  for (const name of stale) await records.removeEntry(name).catch(() => {});
  for await (const name of packs.keys()) if (!used.has(name)) unused.push(name);
  for (const name of unused) await packs.removeEntry(name).catch(() => {});
}

// What the store holds: its packs and their bytes.
export async function packStoreSize() {
  let count = 0, bytes = 0;
  try {
    const store = await (await navigator.storage.getDirectory()).getDirectoryHandle(STORE);
    for await (const handle of (await store.getDirectoryHandle("packs")).values()) {
      const { size } = await handle.getFile();
      if (size) count += 1; // A pack that went unkept leaves an empty file.
      bytes += size;
    }
  } catch (error) {
    if (error.name !== "NotFoundError") throw error;
  }
  return { count, bytes };
}

// Removes the store once no image is being read on the origin.
export async function clearPackStore() {
  await navigator.locks.request(LOCK, async () =>
    (await navigator.storage.getDirectory()).removeEntry(STORE, { recursive: true }).catch(error => {
      if (error.name !== "NotFoundError") throw error;
    }));
}
