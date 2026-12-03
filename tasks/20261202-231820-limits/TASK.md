# Dolly's hard-coded limits, removed or derived, for the largest local models

- STATUS: OPEN
- PRIORITY: 230
- TAGS: core,memory,gpu,local-llm,owner

Owner (2026-12-03): "What is the benefit of having a limit in dolly? It still just crashes which
I assume is the same as would happen without a limit as well?.. I want to remove these kind of
arbitrary hard codings. It seems the same problem exists in the gpu host module some arbitrary
limit. In the next rebuild, I want you to remove these kind of limits (or increase if they are
actually needed). The main goal is to be able to run the largest possible local models (qwen
etc) in dolly."

Done when: every limit below is removed, derived from the host, raised to a measured host
maximum, or listed with the reason it stays; round 2 (the next full rebuild) builds the branch;
and a model larger than today's largest loads and answers in Chrome, Firefox and Donna.

## State (2026-12-03, branch `feature/limits` from `round/seed-1` `fbb5f7aaa`)

- Done and committed, all four stages and what followed them: the driver (`e7aa79b99`); A, 262144 pages
  (`86c2f6c52`); B, gpu@0 from the device (`738630d73`, `6eb7beccf`, `390175fb2`); C, sizes
  past 2 GiB (`3021edb20`); D, tables as allocations (`328cb71a5`). The driver, B and the
  task went into round 1; A, C and D wait for round 2. Donna's branch `feature/limits`
  (`work/limits-scratch/donna`) follows each: `5d8063f`, `ce1f466`, `7e3a711`.
- Shown: Qwen3.5-4B Q8_0 (4.48 GB), refused before, answers in Chrome, Firefox and on Donna;
  and Qwen3.5-4B Q4_K_M (3.01 GB) is one package of one file that `amy install qwen3.5-4b`
  installs in Chrome and Firefox with the upstream hash and `dolly-llama` answers from, on
  images built here with all four stages (below).
- Verified in browsers on images built here with A, C and D (default's closure, `system`,
  the workbench's packages, `llama`, `qwen3.5-4b`; a restamped seed compiler): sockets, process (its
  locks), threads and its refusal, upload, fs-growth at 16 GiB, and an upload of 4.7 GB and a
  download of 1.1 GB, in Chrome and Firefox; with a hardware adapter gpu-render, gpu-explicit
  and thread-workers in both. Not built here, so not run: every other demo, pointer, pi-local
  with the new package.
- Left for the round: the whole catalog; pi-local and the agent task with the Q4_K_M package
  (the README's row says "not run again"): pi-local's closure holds `rust-llvm` and
  `rust-build` (for `fd` and `ripgrep`), hours of building this tree could not hold beside the
  round. `dolly-build.mjs` now streams what it serves and reads its snapshot in pieces, not
  run: its test (`test/npm-browser.mjs`) needs the whole catalog.
- For the round:
  - One restamp, no second pass (`4651ba43b`): A changed the kernel-plugin contract too (its
    memory), whose digest the compiler stamps into a plugin. `npm run build:runtime` now
    stops at a seed compiler that carries another kernel-plugin digest as it does at another
    process stamp, and `scripts/restamp-seed-compiler.mjs` replaces both. It reads the
    compiler's kernel-plugin digest from `build/generated/`, which the stopped build leaves
    as the build before wrote it: run it in the tree that built round 1, after the first
    `build:runtime` stops, before anything else writes there. Run here that way (round 1's
    seed compiler and digests, this branch's contracts): one restamp gave the archive the two
    steps by hand had given, and the build passed.
  - Pins to renew: `compiler.cpp`, Go's patch, `webgpu.cpp`, `dollyfile.c`, `help.c`, the
    transfer and dso clients, the four model recipes' sources (each model is one `.gguf`
    in `dist/static/llm/ID/`; the staged `.part` files can go) and the docs package.
  - `test/process-browser.mjs` fails on `round/seed-1` itself where it appends a second
    `dolly.libc` section to a program `cc` already stamps ("more than one dolly.libc
    section"); nothing of this branch. Skipped by hand to reach the lock checks.
  - A threaded program takes its maximum as it starts, now 16 GiB. Chrome with its sandbox
    on commits under 32 GiB of grown memories to a page: one of 16 GiB, three of 8, seven of
    4 (`measure/sandbox-grow.mjs`). So beside one threaded program a second gets 8 GiB and a
    third 4, where three got 8 each before; the tests run without the sandbox and do not
    see it. The Worker's halving is unchanged.

## Measured (2026-12-03)

Scripts and outputs in `work/limits-scratch/measure/` (this machine: 16 cores, 60 GB, RTX 5070
with 12 GiB; Chrome 156.0.8078.47; Firefox 155.0 headless as the tests launch it, Firefox
159.0.1 in a window for WebGPU).

| What (`host-limits.mjs`, `grow.mjs`) | Chrome | Firefox |
| --- | --- | --- |
| Largest maximum of a 64-bit shared memory | 262144 pages (16 GiB); 262145 is a `RangeError` | 2^32 pages (256 TiB) taken; 2^37 refused |
| A module whose memory import declares more than 262144 pages | `CompileError`: it does not compile | compiles to 2^32 pages |
| How far such a memory grows | 16 GiB | 16 GiB: declared at 17 or 64 GiB, growth stops there |
| Growing 1 page to 8 GiB, and to 16 GiB, at once | 2 ms, 1 ms | 1 ms, 2 ms |
| A module declaring 8 GiB given a memory of 16 GiB | `LinkError` | `LinkError` |
| One `ArrayBuffer` | 8 GiB made, 16 GiB refused | 16 GiB made, 32 GiB refused |
| Shared memories held at once (the integrator's `measure.mjs`) | 62, of 8 or of 16 GiB | 400+ of 8 GiB, 261 of 16 GiB |

`wasm-ld` at the compiler's LLVM commit refuses a wasm64 maximum above 2^34 bytes
(`lld/wasm/Writer.cpp`, `maxMemorySetting`). So 16 GiB is the bound of both browsers and of the
linker; only wasmtime (Donna) takes more.

| What (`gpu-limits.mjs`, a window on a private Xvfb, the RTX 5070) | Chrome on Vulkan | Firefox 159 |
| --- | --- | --- |
| `maxBufferSize` | 4294967292 (4 GiB - 4) | 2147483644 (2 GiB - 4) |
| `maxStorageBufferBindingSize` | 2147483644 | 2147483644 |
| `maxComputeWorkgroupStorageSize` | 49152 | 49152 |
| `maxBindingsPerBindGroup` | 1000 | 4294967295 |
| One buffer of `maxBufferSize` | made | made |
| Buffers of 1 GiB written and held at once (the test stops at 9; the desktop shares the card) | 9 | 9 |
| Past the card's memory (7 GiB just destroyed, then a fourth GiB) | `GPUOutOfMemoryError` in the error scope, the device kept | not reached |

gpu@0 gives 1 GiB a buffer and 4 GiB in all: the device gives four (Chrome) or two times the
first and more than twice the second. WebGPU reports no memory size: the device's answer to an
allocation is the only report there is, and `host/gpu/worker.mjs` already turns it into
`ENOMEM` at the scope's next WAIT (`validated`).

### The models (`work/limits-scratch/model/`: `run.mjs`, `budget.mjs`, `donna.mjs` and their logs)

Round 1's `system`, `llama` and `curl` images as a page-built image with http@0, the file
fetched by `curl` from the test's own server, one question to `dolly-llama FILE 16384` (Pi's
context size). "Old" is `round/seed-1`'s GPU Worker, "new" is stage B's. GPU memory is
`nvidia-smi`'s peak less its value before; the card is shared with what ran before, so it is
an upper figure. There is no CPU path: `dolly-llama` asks for every layer on the GPU and one
thread.

| Model (Qwen3.5-4B) | Chrome, f32, old | Chrome, f32, new | Firefox 159, f16, old | Firefox, f16, new |
| --- | --- | --- | --- | --- |
| Q3_K_S, 2.11 GB, context 4096 | answers; 2.8 GiB | | | |
| Q4_K_M, 3.01 GB, context 4096 | answers | | | |
| Q4_K_M, context 16,384 | refused: "GPU allocation quota", status 134 | answers; 4.4 GiB | answers | answers |
| Q8_0, 4.48 GB, context 16,384 | refused at its ninth buffer, status 134 | answers, 52 tokens/s; 5.9 GiB | refused the same | answers, 24 tokens/s; 8.6 GiB |

- The largest that ran before is therefore Q4_K_M at a small context, or at Pi's context
  with f16; in Chrome without `shader-f16` (this machine's) the 4 GiB stopped it at Pi's
  context. What stopped the next was the 4 GiB alone. With the device's sizes Q8_0 answers:
  "The three primary colours of light are red, green, and blue; the sky appears blue because
  molecules in the atmosphere scatter shorter wavelengths of sunlight ... more effectively
  than longer wavelengths."
- Q8_0 is `unsloth/Qwen3.5-4B-GGUF` at the commit the 4B package already pins
  (`e87f1764…`), SHA-256 `10cc391b403021dd11c614679d2fd92f611c3681d29e29651b717316965d61e1`,
  fetched with `scripts/fetch-verified-file.sh` into `work/limits-scratch/models/`. The same
  commit's BF16 is 8.42 GB: larger than the kernel's 8 GiB, so it is the model that needs
  stage A's images, and it is not fetched.
- On Donna (`work/limits-scratch/donna`, `5d8063f`; round 1's `pi-local`, wgpu on Vulkan, f16)
  Q8_0 answers at 15 tokens/s. Two things unrelated to limits stood in the way and are fixed on
  that branch: Donna took OPEN's old 8-byte body, and reported `subgroups`, whose `enable`
  line Naga does not parse.
- No way in but `curl` holds these files today: a package holds 2 GiB
  (`tasks/20261013-143039-qwen-4b-out`) and `upload` 1 GiB. That is stage C.
- The supervisor's 4 GiB budget did not stop a spawn: with the engine holding Q4_K_M the
  engine's process counts 1.54 GiB, with Q8_0 2.12 GiB (`/proc/memory`; the weights are on the
  GPU), and the shell's next spawn started at once (25.1 s after a 25 s sleep). By those two
  points an engine would count 4 GiB at a file of about 9 GB, which no card here holds. The
  budget stays as it is.

### Stages C and D (`work/limits-scratch/`: `images-c*.log`, `model/amy.mjs`, `model/upload.mjs`, `tests-d*.log`)

- The kernel and the page already moved an image a piece at a time; what read whole files was
  the build's Node side. `readFile` refuses 2 GiB and more and a hash takes less than that in
  one call: the first build of the package stopped in `update-recipe-pins.mjs`, the second in
  `build-system-snapshot.mjs`, the third where a pack's record went to gzip in one piece. All
  three now go in pieces (`scripts/sha256.mjs`).
- The package, one `SOURCE` row of 3,013,027,808 bytes: built in the page in 106 s, kernel
  memory 5.9 GiB at capture, 6.6 GB at the peak of Node and Chrome together; its snapshot is
  3,013,193,526 bytes and its one large pack 2.95 GB compressed.
- `amy install qwen3.5-4b` in an image of `core`, `posix` and `amy`: status 0, one file of
  3,013,027,808 bytes whose SHA-256 is the upstream's (`13c16f42…`), the kernel at 3.05 GB of
  its 17,179,869,184; 158 s in Chrome and 181 s in Firefox from opening the page.
- An upload of 4,719,592,000 bytes (over 2^32, so both size words): status 0 in 73 s
  (Chrome) and 74 s (Firefox), size and hash the same in the session. A download of
  1,153,433,607 bytes: offered and saved whole in both.
- Workers a page starts and holds (`measure/workers.mjs`): Chrome 2048 in 2.4 s, where the
  test stopped; Firefox 512, then the next 64 did not answer in 20 s (its limit for an
  origin). The thread Workers' limit is 384, which leaves 128.
- With the tables allocated: `sockets.c` takes socket pairs until its descriptors end
  (`EMFILE`, more than 256 pairs); `threads-quota.c` holds 384 threads over five processes,
  is refused the next and gets one back after a join; `fs-growth` refuses 17,000 MiB, fills
  over 12 GiB and appends again, 26 s in Chrome.
- End to end on this tree's contracts (`model/package.mjs`; `system` with `llama`, `curl` and
  `amy` built here, the RTX 5070): `amy install qwen3.5-4b` (80 s in Chrome, 91 s in Firefox
  159), then `dolly-llama /usr/share/dolly/llm/qwen3.5-4b.gguf 16384` answers: Chrome with f32
  at 48 tokens/s in 4.7 GB of the card, Chrome with f16
  (`--enable-dawn-features=vulkan_enable_f16_on_nvidia`) at 43 in 4.0 GB, Firefox with f16 at
  27. The kernel holds 3.3 GB of its 16 GiB with the model installed.
- The release check (`scripts/site-release.mjs`) read each pack whole: on the 2.95 GB pack,
  reading it in pieces, `gunzipSync` and the chunked hash take 1.0, 8.5 and 1.2 s in Node 22
  (`measure/node-large.mjs`).
- Whole buffers over 2 GiB (`49bd986c8`): WebCrypto digests one buffer, and Chrome 156 and
  Firefox 155 refuse one of 2 GiB (both took 1.99 GiB; `measure/webcrypto-large.mjs`), so an
  image bundling a pack of that size could not boot. The boot path hashes such a pack as it
  arrives (the page's SHA-256 runs at 0.2 GiB a second in V8, WebCrypto at 1.3, which smaller
  packs keep). `model/boot-pack.mjs` reads qwen3.5-4b's three packs as a boot does, in a page
  without a kernel: all checked in 20 s (Chrome) and 24 s (Firefox); with the module as it
  was, the digest's `RangeError` and `TypeError`. The release export's asset step on the
  3.01 GB file (`measure/export-large.mjs`): 3.0 s, Brotli given up early, 144 parts, the
  manifest's hash the file's.
- Donna against this tree's contracts: `cargo check` with gpu, 36 unit tests, `tests/abi.rs`
  and `tests/engine.rs` pass. Its tests that need images were not run.

## Design

1. **A memory's maximum is the hosts' maximum, 262144 pages.** A shared memory must declare
   one, and Chrome compiles no module that declares more, so the number stays in the contracts
   (`abi/*.wat`, the modules' WATs) as the measured host bound it is. A program declares it too:
   a module's import must cover the memory it is given. `cc` no longer names it: it reads the
   process contract's memory import from its sysroot
   (`/usr/lib/dolly/process/dolly-process-0.wasm`), so the number is in the WAT alone and a
   seed compiler links for the contract of the round it builds in. The session file's maximum
   follows the kernel's memory, which is the filesystem it saves.
2. **Firefox and Donna do not go further.** Firefox grows no memory past 16 GiB whatever it
   declares. Donna could, at the price of executables no browser compiles (Chrome refuses the
   declaration) and a patched `wasm-ld`: two kinds of program for one platform. Not proposed.
3. **gpu@0 counts and the device bounds.** The count of bytes stays (`usedBytes`, reported by
   INFO and to the page) and so does each scope's ownership. A buffer may be as large as the
   device's `maxBufferSize` and a binding as its `maxStorageBufferBindingSize`; the total is
   what the device gives, whose out-of-memory answer is the program's `ENOMEM`. The reply's
   `max_total_bytes` field stays and holds the largest count (2^53 - 1). The object count per
   scope goes: an object's id is 32 bits already.
4. **A size that crosses the page is a 64-bit number.** `packages@0`, `upload@0` and
   `download@0` hold a file's size in one 32-bit word, which is where 2 GiB - 1 and 1 GiB come
   from; an image's size is a count of MiB in an i32 for the same reason. With two words a
   file is bounded by the filesystem (`ENOSPC`), and an image by the kernel's memory, which
   restores it (16 GiB). The kernel and the page already moved images a piece at a time; the
   build's Node side did not, and does now.
5. **A table that answers with an errno is not a crash**, and is no obstacle to a model. The
   fixed arrays that nothing in the contract names (pipes, local sockets, file locks, threads
   a process) become allocations; the ones a contract or the libc names stay and say why.

## Inventory

What a limit protects: **C** a hard constraint or rule of AGENTS.md; **H** a measured limit of
a browser, of Wasm or of the linker; **L** the fixed layout of a contract (a buffer's size:
larger things go through it in pieces, so it bounds no program); **T** a table's size, answered
with an errno; **N** nothing found. Stage: A to D as in the plan, or "stays".

### Memory and processes

| Limit | Value | Where | Protects | Proposal |
| --- | --- | --- | --- | --- |
| Kernel memory, so the whole filesystem | 8 GiB | `abi/dolly-browser-0.wat`, `-image-0`, `-kernel-plugin-0`, `-process-gate-0`, 14 modules' WATs, `host/runtime/runtime.mjs`, `toolchain/CMakeLists.txt` | H, at half the hosts' maximum | A: 16 GiB |
| A process's memory | 8 GiB | `abi/dolly-process-0.wat`, `programs/compiler.cpp`, Go's linker (`demos/go/go-1.27.3-dolly.patch`), `libc/test/cc.sh` | H, at half | A: 16 GiB; `cc` reads the contract (done) |
| A session save | 8 GiB, 1,000,000 paths | `kernel/session-records.h`, `host/snapshot/session-store.mjs`, `site/session-file.mjs` | the size: the kernel's memory; the paths: N | A: 16 GiB; the count stays |
| Processes | 56 | `kernel/process-kernel.c`, `page/process-supervisor.mjs`, the libc's `RLIMIT_NPROC` | H: Chrome holds 62 shared memories in a page, of any size | stays; the supervisor's comment said the 61st "of 8 GiB" was refused, which is the count: corrected in A |
| Memory of all processes before a fanning spawn waits | 4 GiB | `page/process-supervisor.mjs` | N measured ("no heavy build tuned it", `tasks/20260930-100000-audit-53`); it paces `make -j` | stays until measured with a model: a parent whose large child lives (Pi and its engine) would wait forever at its next spawn if the engine counts over 4 GiB; a threaded program counts its initial size only. Measured in B |
| Filesystem's reserve for the kernel's own allocations | 128 MiB | `kernel/file-blocks.cpp` | the kernel keeps running when files fill its memory | stays |
| An executable file | 512 MiB | `kernel/process-kernel.c` | N (the engines refuse a module by their own limit; not measured) | D: removed, the engine's refusal is status 126 |
| A shared library | 512 MiB | `host/dso/dso-abi.h` | N | D: removed with it |
| A kernel plugin | 64 MiB | `page/kernel-plugin.mjs` | N; boot only | stays: trusted code bounding what it compiles from an image |
| Descriptors a process | 1024 | `kernel/process-kernel.c` | the libc's `FD_SETSIZE`: `select` cannot name a higher one | stays |
| Pipes; local sockets; file locks | 512; 512; 1024 | `kernel/process-kernel.c`, `kernel/sockets.c` | T | D: allocated as needed |
| Pseudo-terminals | 32 | `include/dolly/pty-abi.h` | L: a console's id is its slot and generation | stays |
| Threads a process | 64 | `host/threads/kernel.c` | T | D: allocated as needed |
| Thread Workers in the page | 128 | `host/threads/threads.mjs` | N measured; no browser reports how many Workers it starts | D: 384, measured: Firefox starts 512 for an origin |
| A pipe's and a socket's buffer; a listener's backlog | 64 KiB; 16 | kernel | semantics, as Linux's pipe | stays |
| `#!` line and nesting | 4096 bytes, 4 deep | kernel | as Linux (`ELOOP`) | stays |
| A call's packet | 1 MiB | `include/dolly/process.h` | L: the libc reads and writes in pieces; it bounds a spawn's arguments and environment (`E2BIG`) | stays |
| A program's stack | 8 MiB | `programs/compiler.cpp` (`-z stack-size`) | Linux's default; a link option overrides it | stays |
| A handler's grace, a reservation's patience, the supervisor's caches | 500 ms, 5 s, 64 modules and 256 MiB | kernel, `page/` | timing and caching: none refuses a program | stays |

### Images, packages and transfers

| Limit | Value | Where | Protects | Proposal |
| --- | --- | --- | --- | --- |
| An image, a pack, a file in one | 2 GiB, 100,000 paths | `abi/dolly-image-0.wat` (`DOLLY_SNAPSHOT_MAX_MEBIBYTES`), `kernel/fs-record.h`, `page/snapshot-records.mjs`, `programs/dollyfile.c`, `amy` | H once (one buffer under 2 GiB); both browsers now make one of 8 GiB | C: 16 GiB, the kernel's memory, since nothing holds an image in one buffer; the count stays |
| A package fetched | 2 GiB - 1 | `host/packages/packages-abi.h` | L: one 32-bit word | C: two words |
| An upload; a download | 1 GiB each | `host/upload/`, `host/download/` | N; one 32-bit word allows 2 GiB - 1 | C: two words, bounded by the filesystem |
| A `SOURCE` row | 1 GiB | `programs/dollyfile.c` (`MAX_SOURCE_BYTES`), Donna | N: the 2.11 GB model is two rows joined by `cat` because of it | C: the image's bound |
| A recipe; a manifest; an entry | 128 KiB; 8 MiB; 256 arguments of 4096 bytes | `programs/dollyfile.c`, `site/dollyfile-view.mjs`, `kernel/system-snapshot.c`, `include/dolly/image-abi.h` | bounds what trusted code parses before anything runs | stays |
| A published file's part | 20 MiB | `page/static-asset.mjs` | H: static hosts cap a file's size (`page/static-asset.mjs`; the host's number not checked here) | stays |
| Offers waiting to be saved | 4 | `host/download/download.mjs` | the page holds each offer's bytes until the person saves | stays |

### gpu@0

| Limit | Value | Where | Protects | Proposal |
| --- | --- | --- | --- | --- |
| A buffer; a storage binding | 1 GiB | `host/gpu/worker.mjs` (`bufferCeiling`, `limitCeilings`) | N: the device gives 4 or 2 GiB | B: the device's limits |
| A texture | 1 GiB | same | N | B: the total alone |
| Buffers and textures in all | 4 GiB | same (`maxBytes`) | C asks that they be counted; the value protects nothing the browser does not (the device answers out of memory, the tab stays) | B: counted, bounded by the device |
| Objects a scope | 65536 | same (`maxObjects`) | N | B: removed |
| `maxComputeWorkgroupStorageSize` | 65536 | same | N: both adapters report 49152 | B: removed |
| Scopes; a packet; a reply | 8; 1 MiB; 256 KiB | `host/gpu/gpu-abi.h` | L: the mailbox in kernel memory | stays |
| Records a batch; bindings a group (old and explicit records) | 1024; 16 and 128 | same | L: a batch is one packet; the timestamp query set is sized by the first | stays |

### Other host modules

| Limit | Value | Where | Protects | Proposal |
| --- | --- | --- | --- | --- |
| http@0: transfers at once, a request's method, URL, headers and body, a record | 16; 32, 8192, 64 KiB and 64 MiB; 64 KiB | `host/http/http-abi.h` | C: quota is the page's policy (decided 2026-11-04, `tasks/20261101-222946-http-limits`) | stays |
| Entropy a call; a bootstrap message; a build input's window | 64 KiB; 1 MiB; 8 MiB | `host/runtime/runtime.mjs` | H (`crypto.getRandomValues` fills no more); L; L | stays |
| display@0: a frame; a copy | 4096 x 2304; 256 KiB | `host/display/display-abi.h` | L: two frames in kernel memory | stays |
| Clipboard text; a paste; input events queued; touch records | 256 KiB; 256 KiB; 256; 512 | `host/clipboard/`, `host/input/`, `host/touch/` | L | stays |
| audio@0 and microphone@0: streams, frames a packet, queued buffers | 4 and 1; 4096; 64 | their `-abi.h` | L, and playback's pacing | stays |
| html@0: a document; its fields | 1 MiB; 64 KiB | `host/html/html-abi.h` | L | stays |
| nena@0, stack@0, a session's transfer window, a save's metadata | 2 slots; 16384 check slots; 1 MiB; 1 MiB | their `-abi.h`, `host/snapshot/` | L | stays |
| Host modules an executable or image names | 64 | `include/dolly/host-abi.h` | L: the record table | stays |
| An FFI call's arguments | 1000 | `host/dso/ffi.mjs` | N; libffi's callers pass few | stays |
| An image build | 45 minutes | `host/build/service.mjs` | the build service's own total (kept on 2026-11-04) | stays |

### Programs

| Limit | Value | Where | Protects | Proposal |
| --- | --- | --- | --- | --- |
| Slop: a line, history, here-documents a command | 65536 bytes, 1000, 32 | `programs/slop.c` | N | stays: no script has met them (not searched beyond the tasks) |
| `find`'s expression, `test`'s nesting | 4096 nodes, 64 | `programs/commands/` | N | stays: no script has met them |
| `amy`: an index, a receipt | 64 KiB, 16 MiB | `programs/commands/amy.c` | bounds what it reads before trusting it | stays |
| `help`'s text and `getrlimit`'s answers | 8 GiB, 56, 1024, an 8 MiB stack | `programs/commands/help.c`, `libc/musl/src/dolly/identity.c` | they report the limits above | A: follow them |

### Donna (`~/dev/donna`, `main` `3758f9a`)

Donna reads most bounds from Dolly's generated ABI (`abi::DOLLY_*`) and follows a rebuild. Its
own copies: `MAXIMUM_MEMORY_BYTES` 131072 pages (`src/lib.rs`), `PROCESS_LIMIT` 56 and
`MEMORY_BUDGET_BYTES` 4 GiB (`src/supervisor.rs`), `MAX_OBJECTS`, `BUFFER_CEILING` 1 GiB and
`MAX_BYTES` 4 GiB (`crates/gpu/src/lib.rs`), `MAX_SOURCE_BYTES` 1 GiB (`src/images.rs`), and
the same boot bounds as the page (`src/kernel.rs`, `src/images.rs`). They change with their
Dolly counterparts on a Donna branch (`work/limits-scratch/donna`). Its 56 has no reason of its
own: on Linux wasmtime reserved 56 memories of 8 GiB with 5 MiB resident
(`tasks/20261110-230236-platforms` there); it stays while the kernel's table is 56.

## Plan, with cost and what is expected

| Stage | What | Rebuilds | Expected | Risk |
| --- | --- | --- | --- | --- |
| Driver (done) | `cc` reads the maximum from the contract | `llvm-cc` (its source's pin) | under round 1's contract nothing changes; as round 2's seed compiler it links at 16 GiB | none found: both cases checked natively |
| A | 262144 pages in every WAT, the runtime, the kernel's build, the session bound, Go's linker, the seed's sysroot (the contract file), docs, tests, Donna | everything: the process contract's digest changes, the seed compiler is restamped (`scripts/restamp-seed-compiler.mjs`: the contract only raises a number) | a file system and a process of 16 GiB; `fs-growth` fills 16 GiB | a threaded program takes its maximum as it starts: 16 GiB to commit where the browser's sandbox may give less (the Worker halves and warns, as today): measured in a sandboxed Chrome before the round. Emscripten's `MAXIMUM_MEMORY` at 16 GiB: checked by `npm run build:runtime` (about 2 minutes) |
| B | gpu@0's sizes from the device; Donna's the same | none: the GPU Worker is page code; the ABI's numbers do not change | the 3.01 GB model loads with f32 where 4 GiB refused it | a program that sized itself by the old 1 GiB reply now sees 2 or 4 GiB: the GPU tests and demos run again in the round |
| Model | Qwen3.5-4B Q4_K_M (3.01 GB, cached) fetched into a session by `curl` from a local server and run by `dolly-llama`, on this tree's images with B, in Chrome and Firefox; then on Donna | none (`llama` and `pi-local` are built here) | it loads and answers; its GPU memory and rate recorded; the supervisor's budget seen not to stop Pi | a larger GGUF than 3.01 GB is not in `.cache`; fetching one needs its hash first |
| C | sizes as two words in three mailboxes, the image bound, `SOURCE` | everything (three module digests, the image contract) | the model as one package of one file; an upload of 3 GB | the capture copies the image twice in the kernel and once in the page; first measured on a 3 GB image built here (one recipe, minutes) before the bound moves. If a step fails over 4 GiB the bound is what passed |
| D | tables allocated, the executable's and library's bound removed, the Worker count measured | the kernel (in the seed) | no behaviour changes below the old numbers | small; each is its own commit so the round can drop one |

## For the owner

1. Stays by AGENTS.md: http@0's bounds (quota is the page's policy) and that gpu@0 counts its
   resources. The count stays; the proposal drops the number 4 GiB, since WebGPU reports no
   memory size to derive one from. Keeping a number instead means choosing it per machine,
   which only an embedding's setting could do: one more option, not proposed.
2. Stays because a browser or the linker says so: 16 GiB a memory, 56 processes (Chrome's 62
   memories), 20 MiB a published part.
3. 16 GiB is the end for the filesystem and for a process in a browser. A model larger than a
   memory holds can only run with its weights on the GPU, read from the file in pieces; the
   file itself still has to fit the kernel's memory.
