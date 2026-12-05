# File lookups slow with the directory's size (stat 6 to 30 us from 1k to 40k entries), and the kernel holds 120 MiB at the prompt

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: audit,performance,kernel

## Closed, 5 December 2026

Both causes are found (State of 1 December). The lookups are fixed: `10eb27269` (in main) indexes
every directory by name (`BlockDirectory`, `kernel/file-blocks.cpp`), stat 5.3 to 5.7 us at
40,000 entries where it was 30 us. The kernel's 81 MiB not attributed are 72 MiB of display@0's
two framebuffers; whether to size them to the surface is the owner's, in `mod-display` (the
integrator's answer there: leave them). Round 5's browser suite passed on it in both browsers
(`work/night-1201/build/round-seed5-browser.log`).

From the audit of 2026-12-01 (`work/audit-1201/REPORT.md`, performance). Measured on the served
v0.1.9, headless Chromium, `work/audit-1201-evidence/perf/` (`bench.c`, `syscalls-*.log`,
`memory-*.log`, `wasm-memory.mjs`). Two measurements of the in-memory filesystem whose causes
are not established.

## Lookups in a large directory

Per operation in one directory of N files (`bench.c`):

| entries | create | stat | unlink |
|---|---|---|---|
| 1,000 | 20 us | 6.4 us | 6.5 us |
| 10,000 | 24.9 us | 12.7 us | 13.3 us |
| 40,000 | 42 us | 30.5 us | 36.4 us |

Natively on tmpfs they stay flat at 0.3 to 2.1 us. A kernel call alone is 4.7 us, so at 1,000
entries the lookup is nearly free and at 40,000 it is five calls' worth. Unchecked guess: the
directory of Emscripten's WasmFS memory backend searches its entries in a list (its source is not
on this machine). Who meets it: `node_modules`, Git's object directories, a build tree's object
directory. What would settle it: a run at 100,000 entries (a linear search gives about 60 us) and
reading the backend's directory class in the pinned Emscripten.

## The kernel's memory at the prompt

The `default` image's file contents are 12.1 MiB; the kernel has 120.4 MiB in use at the prompt
(`/proc/memory`), the renderer's RSS is 272 MiB, the whole browser's PSS 508 MiB. Of the 120 MiB,
27.2 MiB is static data and a 16 MiB stack (`-sSTACK_SIZE`, the `__stack_pointer` global);
about 81 MiB is not attributed, is the same in `system`, and does not change with the viewport.
Each sleeping process adds 2.6 to 2.8 MiB of anonymous memory in the browser and 1.0 MiB in the
kernel. What would settle it: a census of the kernel's allocator at the prompt (mimalloc's
statistics, or `/proc/memory` split by owner: module tables, the terminal's scrollback, the 512
pipes and 512 sockets of `e8ee6c423`, the mailboxes).

## The question

Both are about the substrate the Hard constraints put all state in ("Mutable userspace state
lives in WebAssembly memory"). Is the filesystem's directory structure Dolly's to choose
(`kernel/file-blocks.cpp` already replaces WasmFS's file contents), and is 1 MiB of kernel memory
per process the intended size of its bookkeeping?

## State, 1 December 2026

Both causes found, one fixed.

Lookups: WasmFS's memory directory (Emscripten 6.0.8,
`system/lib/wasmfs/backends/memory_backend.cpp`, read in the pinned build image) keeps its
entries in a vector and finds a name with `std::find_if`: lookups, unlinks and renames are
linear. Dolly's backend (`kernel/file-blocks.cpp`) now makes its own `BlockDirectory`: the entries
in the same order (readdir, images and sessions unchanged), indexed by name and by file. Every
directory of the root is one, `/tmp` and `/dev` included. Kernel only: the image inputs stay
`e6cf3b84…`. bench.c's files test in `system`, Chromium, 3 runs each, the old kernel on the
served v0.1.9 beside the new on a served checkout:

| entries | stat old | stat new | unlink old | unlink new | create old | create new |
| --- | --- | --- | --- | --- | --- | --- |
| 1,000 | 6.5 us | 5.6-6.0 us | 6.4-7.1 us | 5.7-6.3 us | 21-23 us | 21-23 us |
| 10,000 | 12.8 us | 5.7 us | 13.4 us | 5.1-5.5 us | 24-25 us | 17-18.5 us |
| 40,000 | 30.2-30.6 us | 5.3-5.7 us | 36.3 us | 5.5-5.9 us | 41-43 us | 16-17 us |

Firefox, new kernel: stat 5.0 to 5.4 us at every size. Source suite 402/402; core-browser,
session-save, session-times, snapshot-stream and session-large-file pass in both browsers. Logs:
`work/night-1201-evidence/files-*.log`, `blockdir-*.log`.

The kernel's memory at the prompt: 72 of the 81 MiB not attributed are display@0's two
framebuffers, each allocated at the largest frame (4096 x 2304 x 4 bytes = 36 MiB) when the
display installs (`host/display/kernel.c:274`), whatever the surface's size. Pages a frame never
writes are not resident, so it shows in `/proc/memory`'s "kernel" figure more than in the tab's
memory; of the kernel's 8 GiB maximum it is under 1%. Sizing them to the surface would change the
display driver's `initialize` (`host/display/display.h:211`, frames and capacity given once),
which the Ghostty plugin is built against: a question for the owner (`mod-display`).


Measured, 1 December: growing a Wasm memory by those 72 MiB in V8 (Node 22, the same engine as
Chrome) adds 1.7 MiB of resident memory; writing one 1280 x 720 frame into it adds 3.5 MiB more;
only writing all 72 MiB makes them resident (132.6 MiB against 60.6). The Ghostty driver writes
stride x height of the surface and no more (`programs/ghostty/display.c:600`) and never clears a
whole frame. So the cost is the frame shown, plus address space; Firefox not measured. Script:
`work/night-1201-evidence/grow-rss.mjs`.
