# An image or a save too large for the device is reported as a damaged one

- STATUS: CLOSED
- PRIORITY: 110
- TAGS: audit,page,memory,mobile,ux,parked

## State
Found by reading, 24 December 2026, at main 069e5a4c0. Not run. Nothing is changed. Still so on round/0.1.12 (edf841846).

## The finding
Where the browser gives little room (every iPhone browser), the kernel gets 4 GiB (`host/runtime/runtime.mjs`, `scarceMemory`). When an image or a save does not fit, the kernel knows why and nobody passes it on:

- **An image:** `dolly_snapshot_stream_write` returns -1 for a write that found no memory and for a record that is wrong alike (`kernel/system-snapshot.c:385-433`); it sets `errno`, but the page cannot read that. The page says "Dolly rejected a snapshot stream record" (`page/runtime-worker.mjs:45`). That reads as a damaged download.
- **A save:** "Dolly session filesystem restore failed; the saved copy is unchanged" (`host/snapshot/snapshot.mjs:125`), after `restore_fail()` returned 1 for everything (`host/snapshot/kernel.c:344`). Saved on the PC, exported and opened on the phone, it looks like a broken save.
- **Recovering files:** the same, "File recovery failed; the original saved session is unchanged".

Nothing is lost, and the save's message says so. But the person cannot go on: they try again, or delete a save that is good. The other refusals are clear: the kernel's memory itself is named with its size, and a program without memory gets its own line.

The size is known beforehand: `metadata.byteLength` for an image. A save's record has only its compressed size.

## Ways to reconcile
1. **Recommended now:** on such a failure the page adds what it knows: "NAME needs 5120 MiB, and this browser gives Dolly 4096 MiB", when the image is larger than the kernel's memory; else "it may not fit in this browser's memory" where memory is scarce. Page side only, no image rebuilt.
2. **With the next core round:** both functions return the negative errno, as the kernel's other calls do, and the page says "no memory left" only for ENOMEM and ENOSPC. The right mend; it changes the kernel, so it waits for a batch.

## Done when
`boot()` with `memory: { kernel: "64M" }` and an image larger than that ends with a sentence that names memory; so does a save. A damaged pack still says that it is damaged.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
