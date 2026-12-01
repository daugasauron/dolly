# File lookups slow with the directory's size (stat 6 to 30 us from 1k to 40k entries), and the kernel holds 120 MiB at the prompt

- STATUS: OPEN
- PRIORITY: 170
- TAGS: audit,performance,kernel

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
