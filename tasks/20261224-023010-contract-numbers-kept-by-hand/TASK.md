# Some contract numbers are kept by hand on both sides, and two contracts list what nobody uses

- STATUS: CLOSED
- PRIORITY: 60
- TAGS: audit,abi,cleanup,parked

## State
Found by reading, 24 December 2026, at main 069e5a4c0. Item 3 was measured on the display image in `dist/` (5 December) by a script that lists its plugin's imports; the rest was not run. Nothing is changed.
Still so on round/0.1.12 (edf841846). The stale names in these same contracts are in tasks/20261224-021939-contract-and-code-disagree and are left out here.

## The finding
Of the exports of every WAT, only what is named here is unused or doubled; the mailbox layouts looked at are held by `_Static_assert`.

1. **The block size of files.** The page copies every executable out of the kernel in blocks of `DOLLY_FS_BLOCK_SIZE` (`abi/dolly-supervisor-0.wat:141`, `page/process-supervisor.mjs:609-611`). The kernel cuts files by its own
   `BLOCK = 1 << 20` (`kernel/fs.c:60`, `:1187`), and nothing compares the two. If someone changes one, programs load with wrong bytes. They are equal today.
2. **A save's limits.** 16 GiB and version 4 stand in `kernel/session-records.h:12,21` and again in `host/snapshot/session-store.mjs:8-9`; the 1,000,000 records are written out in the page's message (`host/snapshot/transport.mjs:114-116`), with a
   comment that points at the header. The save's layout is described in that header alone; the image's, its near twin, has a contract (`abi/dolly-image-0.wat`).
3. **`strncmp` and `bcmp`** are imports of `abi/dolly-kernel-plugin-0.wat:26,31`, which calls itself "the exact surface required" by the display driver. The driver in `dist/` imports neither. The others are all used.
4. **`DOLLY_GPU_HEADER_BYTES`** (`host/gpu/dolly-gpu-0.wat:13`) and **`DOLLY_PACKAGES_HEADER_SIZE`** (`host/packages/dolly-packages-0.wat:25`) are read by nobody. The gpu's Worker writes 32 itself (`host/gpu/worker.mjs:335-338`).
5. `abi/dolly-process-0.wat:8`: "Every process receives a distinct shared memory64 object". A program without threads gets an unshared one (`page/process-supervisor.mjs:520`, `page/process-abi.mjs:81-84`). The import's type is still shared, so only the sentence is wrong.

## Ways to reconcile
1. Recommended: in `kernel/fs.c`, `BLOCK = DOLLY_FS_BLOCK_SIZE` from `dolly-kernel-contracts.h`; a save's three limits as constants of the snapshot module's WAT, used on both sides; the gpu's Worker uses its header constant and the packages' one goes; the
   two imports and the sentence are mended. All of it in the next core batch: it touches the kernel and contracts, though no behaviour changes.
2. Only item 1, with a `_Static_assert`: the one whose drift would give wrong results.

## Done when
`kernel/fs.c` has no block size of its own, a save's limits are written once, and `scratch-A2/contract-use.mjs` (each export's users) lists no constant without a user.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
