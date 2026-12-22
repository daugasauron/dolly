# Restoring the same files can use 22 MiB more guest memory

[Session overview](README.md) · [Workspace trial](workspace.md) · [Reproduction](restore-replay.md) · Dolly follow-up `20261222-073914-session-restore-transfer` for 0.1.12

**Fill the existing 1 MiB transfer area before asking the kernel to take it.** On the integrated agent workspace, this reduced the median capacity held by guest files after restart by **16.00 MiB in Chrome and 22.28 MiB in Firefox**. The space stayed allocated for as long as those files did. Closing and reopening the session did not add that amount again each time. There is no need to change the kernel, image contents, storage format or guest tools to get most of the benefit.

These are `/proc/memory` counters. The kernel total includes file capacity. Never sum the two. Neither measures resident memory on the PC. In the repeated Chrome trial, the median of all renderer anonymous memory samples after restart was 750.32 MiB with the current code and 747.43 MiB with the trial. Individual samples overlapped. The browser may keep pages for later use, and the active processes vary. I did not measure Firefox resident memory. This is a capacity improvement with no demonstrated typing speedup.

## How it happens

1. An image load knows each file's length and sizes it at open in `kernel/system-snapshot.c`. The saved-session path in `host/snapshot/kernel.c`, functions `restore_open_record` and `restore_take`, opens an empty file and hands each arriving piece to `dolly_fs_write_exact`.
2. `host/snapshot/snapshot.mjs` reads the save through `DecompressionStream`. A full 1 MiB transfer is the maximum. Today a short inflater output becomes a short transfer immediately. Chrome and Firefox produced different lengths even with the same input.
3. `kernel/fs.c` stores 1 MiB blocks. Within a block, `reserve` grows to the larger of the requested end and twice the previous capacity, up to a full block. That is good for ordinary appends. Two equal files can therefore keep different amounts of unused space in their last blocks. Closing a descriptor leaves the file and its capacity alive.
4. The trial retains only a count between reads. It copies bytes directly into the existing transfer area, obtains a new view on the current memory buffer for every piece, flushes full transfers and then a short tail, and sends the existing final marker. It never collects the whole decompressed save in the page. The same path handles selective file recovery. A failed write still stops the operation.

## One input, four delivery schedules

Workspace `c3d266caf`, release runtime `b1669676…`, a real Pi GPUI conversation with one local answer, and a staged Git file. I made a single save in Firefox, transferred its unchanged byte blob and record to the other browser's isolated profile, and verified its digest on every load. Both browsers were fully closed between restores. Pi's answer and the exact staged file had to come back without a model call on every boot. The runtime stayed available locally. No offline claim is involved.

* Compressed save of 59,975,444 bytes, SHA-256 `1cc64d3e62bf223fd73bba4a6ff03beb8bf4bb534cb90eab2ac47e7d71bb6631`.
* Expanded v4 payload of 200,168,959 bytes. The 10,026 records included 8,036 ordinary files, 1,735 directories and 255 symbolic links. Ordinary file contents totalled 199,308,091 bytes, or 190.08 MiB. Before saving, the guest reported 193.66 MiB of file capacity.

| Delivery after inflation | Transfers into kernel | Files with unused space in last block | Unused capacity in replay, MiB | Guest files once running, MiB |
|---|---:|---:|---:|---:|
| Chrome, unmodified boundaries, twice | 3,068 | 442 / 447 | 18.44 / 18.68 | 211.84 / 212.08 |
| Firefox, unmodified boundaries, twice | 12,670 | 1,247 / 1,224 | 25.52 / 26.81 | 219.00 / 220.12 |
| 4 KiB, either browser | 48,870 | 2,782 | 29.69 | 223.05 |
| 64 KiB, either browser | 3,055 | 448 | 18.43 | 211.66 |
| 1 MiB, twice per browser | 191 | 43 | 3.63 | 197.07 |

Setting the transfer boundaries made both browsers give **exactly** 233,886,099, 221,943,283 and 206,646,006 file bytes respectively. There are still 43 padded files at 1 MiB because transfer boundaries can fall inside a file. The browser measurements include a further 3.15–3.41 MiB beyond what replaying the saved regular files explains. This trial did not attribute that remainder.

I independently walked the valid record lengths and recorded every decompressor boundary. Then a native harness used the unchanged `kernel/fs.c`, its open, write, seek, read and unlink entry points and the real decompressed file contents. Replaying one file at a time and adding its capacity isolates the file blocks. The harness read every file back, compared every byte, checked EOF and required the counter to return to baseline after unlink. The predicted unused space matched the real counter byte for byte for all 12 schedules.

An earlier Chrome-created save produced the same effect on all six Chrome schedules. Its run stopped when the logging helper wanted Chrome-only renderer columns from Firefox. I removed that dependency and ran the complete cross-browser experiment above. The first run is separate evidence.

## Changing the saved workspace twelve times

I then used a newer build at `bb25536e6` and **the actual proposed module** without instrumentation. Each browser had a new persistent profile, a single named save and one Pi answer. Before each save I changed a staged file to a unique numbered value. I closed the browser process completely, swapped only the module on the private site, reopened it and verified the save timestamp, compressed length, visible answer, working file, staged content and Git status. Every run kept the model blocked after the first prompt. All 24 generations passed.

A is the original module and B the trial. Chrome took `ABBABAABABBA` and Firefox `BAABABBABAAB`. Each browser saw six restores with each module, including consecutive restores with the same code. Both expanded saves grew from 200,155,249 to 200,157,285 bytes over the twelve generations. The changing numbered files and Git objects are part of that workload.

| Browser | Module | File capacity median MiB | Kernel median MiB | Median seconds from launch to workspace check |
|---|---|---:|---:|---:|
| Chrome | A | 213.37 | 336.85 | 1.75 |
| Chrome | B | 197.37 | 320.85 | 1.67 |
| Firefox | A | 219.64 | 343.12 | 2.56 |
| Firefox | B | 197.37 | 320.85 | 2.45 |

The capacity followed the module, even after switching back. The 12 trial observations across both browsers spanned just 206,955,708 to 206,955,971 bytes. Startup timings include the browser driver, the first frame, reaching the Agent window and a screenshot. They are descriptive and too close for a speed claim.

## Alternatives and scope

* **Choose the page change for the next maintenance batch.** Its focused test fails on the original module and passes on the trial. It compares restored content, covers exact and partial ranges, checks a kernel memory growth between writes, tests both entry points and checks refusal of a full transfer, short tail and end marker. The end-to-end trial covered whole-session restore. Selective recovery was exercised with the test kernel in the unit check.
* **A kernel option could save the last 3.63 MiB.** In the native replay, pre-sizing each ordinary file at open reduced unused payload capacity to zero in all twelve schedules. A second approach waited until the incoming piece left less than one block still to arrive, then sized once before that write. It also reached zero. This limits the amount sized ahead of incoming data. Neither trial exercised the full restore parser, failed pre-sizing or interrupted recovery. Sizing calls can zero memory about to be overwritten. Any kernel change requires an all-image rebuild. I would defer it.
* **Keep regression testing small.** Require one deterministic mailbox test in the source suite and retain normal browser saves, large-file restores and recovery as integration coverage. Avoid a machine-specific RSS or boot-time threshold.

## Proposed patch

`git apply --check` passed at `ca6ac9516`. The same source was present at `bb25536e6`. Check the patch in a private checkout with `node --test test/session-restore-chunks.test.mjs`. The complete patch's SHA-256 is `8af901205174c7f314fa05971d070addc03079f90b949c65aeedb4acb2325812`. No release checkout was modified.


### `session-fill.patch`

```diff
--- a/host/snapshot/snapshot.mjs
+++ b/host/snapshot/snapshot.mjs
@@ -95,14 +95,23 @@
   async function stream({ kernel, memory, stage }, doing, failed) {
     const address = Number(kernel.dolly_session_transfer_address());
     const reader = save.stream().pipeThrough(new DecompressionStream("gzip")).getReader();
-    let taken = 0, reported = performance.now();
+    // The filesystem grows a file's last block on each short write. Fill
+    // the transfer range so decompressor chunks don't dictate how much
+    // space the restored files keep.
+    let used = 0, taken = 0, reported = performance.now();
+    function flush() {
+      if (used && kernel.dolly_session_restore_write(BigInt(used), 0) !== 0) throw failed();
+      used = 0;
+    }
     for (;;) {
       const { done, value } = await reader.read();
       if (done) break;
-      for (let offset = 0; offset < value.length; offset += DOLLY_SESSION_TRANSFER_CAPACITY) {
-        const piece = value.subarray(offset, offset + DOLLY_SESSION_TRANSFER_CAPACITY);
-        new Uint8Array(memory.buffer, address, piece.length).set(piece);
-        if (kernel.dolly_session_restore_write(BigInt(piece.length), 0) !== 0) throw failed();
+      for (let offset = 0; offset < value.length;) {
+        const count = Math.min(DOLLY_SESSION_TRANSFER_CAPACITY - used, value.length - offset);
+        new Uint8Array(memory.buffer, address + used, count).set(value.subarray(offset, offset + count));
+        used += count;
+        offset += count;
+        if (used === DOLLY_SESSION_TRANSFER_CAPACITY) flush();
       }
       taken += value.length;
       if (performance.now() - reported >= 1000) {
@@ -110,6 +119,7 @@
         reported = performance.now();
       }
     }
+    flush();
     if (kernel.dolly_session_restore_write(0n, 1) !== 0) throw failed();
     save = undefined;
   }
--- /dev/null
+++ b/test/session-restore-chunks.test.mjs
@@ -0,0 +1,56 @@
+import assert from "node:assert/strict";
+import test from "node:test";
+import { gzipSync } from "node:zlib";
+import { DOLLY_SESSION_TRANSFER_CAPACITY as capacity } from "../host/snapshot/abi.mjs";
+import { worker } from "../host/snapshot/snapshot.mjs";
+
+// The kernel's file allocator can keep the slack from growing a file in many
+// short writes. Transfer in whole ranges even if inflation returns small chunks.
+function replay(length, recover, refuse = -1) {
+  const data = Buffer.alloc(length);
+  for (let i = 0; i < length; ++i) data[i] = (i * 7 + (i >> 13)) & 255;
+  const save = new Blob([gzipSync(data)]);
+  const service = worker({ configuration: { save, recover } });
+  const memory = new WebAssembly.Memory({ initial: Math.ceil((capacity + 64) / 65536) });
+  const parts = [], calls = [];
+  const transfer = size => Buffer.from(new Uint8Array(memory.buffer, 64, Number(size)));
+  const kernel = {
+    dolly_session_transfer_address: () => 64n,
+    dolly_session_recover_begin(size) {
+      assert.equal(transfer(size).toString(), "/workspace/recovered-demo\0/home\0/workspace\0");
+      return 0;
+    },
+    dolly_session_restore_begin: () => 0,
+    dolly_session_restore_write(size, last) {
+      calls.push([Number(size), last]);
+      if (calls.length === refuse) return -1;
+      parts.push(transfer(size));
+      memory.grow(1);
+      return 0;
+    },
+  };
+  const context = { kernel, memory, image: "system", stage() {} };
+  return { data, calls, parts, run: () => recover ? service.imageRestored(context) : service.restoreFilesystem(context) };
+}
+
+test("session restore and recovery fill each transfer except the tail", async () => {
+  for (const recover of [undefined, "demo"]) {
+    for (const length of [13, capacity - 1, capacity, 2 * capacity, 2 * capacity + 19]) {
+      const { data, calls, parts, run } = replay(length, recover);
+      await run();
+      const expected = [];
+      for (let i = 0; i < length; i += capacity) expected.push([Math.min(capacity, length - i), 0]);
+      expected.push([0, 1]);
+      assert.deepEqual(calls, expected);
+      assert.deepEqual(Buffer.concat(parts), data);
+    }
+  }
+});
+
+test("a refused full transfer, tail or final marker fails the restore", async () => {
+  for (const refuse of [1, 2, 3]) {
+    const { calls, run } = replay(capacity + 3, undefined, refuse);
+    await assert.rejects(run, /filesystem restore failed/);
+    assert.equal(calls.length, refuse);
+  }
+});
```
