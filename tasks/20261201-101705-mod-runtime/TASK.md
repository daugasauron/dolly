# Module review: runtime@0, the kernel's memory, clocks, time zone, entropy and process Workers

- STATUS: CLOSED
- PRIORITY: 420
- TAGS: modules,host-modules

The owner (2026-12-01), on the audit's question about trusted code: "I want you to investigate and improve each module separately. Some modules should be more stable than others, if there's some weird one it doesn't matter much, GPU is mostly for show at this point, but runtime and display are very important."

Stability wanted: very important (the owner: "runtime and display are very important").

## What it owns ([`host/runtime/module.json`](../../host/runtime/module.json))

Imports: `env.memory`, `env.dolly_bootstrap_write_bytes`, `env.dolly_clock_realtime`, `env.dolly_clock_monotonic`, `env.dolly_entropy`, `env.dolly_memory_grow`, `env.dolly_build_input_read`.

- `host` (292 lines): [`host/runtime/runtime.mjs`](../../host/runtime/runtime.mjs)
- `files` (141 lines): [`host/runtime/boot-files.mjs`](../../host/runtime/boot-files.mjs), [`host/runtime/grower.mjs`](../../host/runtime/grower.mjs), [`host/runtime/lease-bridge.mjs`](../../host/runtime/lease-bridge.mjs)
- `kernel` (5210 lines): [`kernel/dolly.c`](../../kernel/dolly.c), [`kernel/process-kernel.c`](../../kernel/process-kernel.c), [`kernel/pty.c`](../../kernel/pty.c), [`kernel/system-snapshot.c`](../../kernel/system-snapshot.c), [`kernel/device-lease.c`](../../kernel/device-lease.c), [`kernel/file-blocks.cpp`](../../kernel/file-blocks.cpp), [`kernel/libc-host.c`](../../kernel/libc-host.c)
- `client` (1169 lines): [`process/runtime-adapter.c`](../../process/runtime-adapter.c), [`process/socket-refusals.c`](../../process/socket-refusals.c), [`process/libc-stubs.c`](../../process/libc-stubs.c)
- `contracts` (296 lines): [`abi/dolly-supervisor-0.wat`](../../abi/dolly-supervisor-0.wat), [`abi/dolly-image-0.wat`](../../abi/dolly-image-0.wat), [`abi/dolly-timezone-0.wat`](../../abi/dolly-timezone-0.wat)
- `process` (85 lines): [`abi/dolly-process-0.wat`](../../abi/dolly-process-0.wat), [`abi/dolly-process-gate-0.wat`](../../abi/dolly-process-gate-0.wat)
- `headers` (985 lines): [`include/dolly/runtime.h`](../../include/dolly/runtime.h), [`include/dolly/process.h`](../../include/dolly/process.h), [`include/dolly/host.h`](../../include/dolly/host.h), [`include/dolly/host-abi.h`](../../include/dolly/host-abi.h), [`include/dolly/image-abi.h`](../../include/dolly/image-abi.h)

Audit findings that belong here: core-03 (the supervisor's memory policy, where regressions cluster), perf-01 (a spawn is the fresh Worker), perf-03 (the kernel's 120 MiB at the prompt), arch-05 (facts of `runtime@0`).

Since arch-05 (`a8a0dca48`) it also owns local sockets and pseudo-terminals: `abi/dolly-sockets-0.wat`,
`abi/dolly-pty-0.wat`, `kernel/sockets.c`, `kernel/pty.c`, `include/dolly/sockets.h` and `pty.h`, with
their libc side (`libc/musl/src/dolly/sockets.c`, `libc/musl/src/misc/dolly/openpty.c`). Their review,
which `mod-sockets` and `mod-pty` only skimmed (closed 5 December), is this task's.

## The review

What the module gives and to whom; whether each file it names is its own; its open tasks
(`tatr ref`, `grep -rl runtime@ tasks/`); its tests and what they leave out; defects found.
Fixes that stay inside the module are made and tested in both browsers; a change to its contract
or to another module is written here for the owner, not made.

## Done when

A dated State here says what was reviewed, what was fixed (commits, tests) and what is left.

## State, 1 December 2026 (night review)

Reviewed: `host/runtime/` (runtime.mjs 292, boot-files, grower, lease-bridge), the page's
process supervisor and Worker (`page/process-supervisor.mjs` 1,114, `page/process-worker.mjs` 431),
the kernel's limits (`kernel/process-kernel.c:22-35`), and the audit's runtime findings.

Done:
- The limits the documents state were read from the code and written once, in
  `docs/process-model.md` ("Limits"): 56 processes, 1024 descriptors, 512 pipes of 64 KiB, 512
  sockets, 64 threads a process (`host/threads/kernel.c:12`) and 128 thread Workers in the page
  (`host/threads/threads.mjs:8`). The old text's "32 a process and 64 in total" was wrong
  (audit core-05).
- The drop test of `20261112-074501-modules-modular` (console, touch, pty, threads): see that task.

Found, for the owner (no change made):
- A spawn makes a Worker on the page from a blob URL (`host/runtime/runtime.mjs:113-119`) and
  compiles the 26 KB process bundle again each time (audit perf-01: 1.1 ms of the 3.2 ms busy in
  the Worker). One spare Worker made ahead would take that off each spawn and cost one idle
  Worker (about 2.6 MiB). AGENTS.md prefers simple serial semantics over performance machinery,
  so this is the owner's call; builds spawn thousands of processes (configure, make).
  Measured with a prototype on branch `exp/spare-worker` (`e2e10a200`, 7 lines of
  `host/runtime/runtime.mjs`, not merged): the audit's spawn probe on a served checkout, 3 runs
  each, the baseline measured twice (load 0.9 to 2.3, the same result):

  | Spawn to exit | Baseline | One Worker made ahead |
  | --- | --- | --- |
  | `/bin/true`, Chrome | 3.46-3.48 ms | 1.91 ms |
  | `/bin/true`, Firefox | 4.97-5.01 ms | 2.57 ms |
  | `xargs -n1 /bin/true`, Chrome | 3.40-3.44 ms | 1.90 ms |
  | `xargs -n1 /bin/true`, Firefox | 4.95 ms | 2.59 ms |

  core-browser passes with it in both browsers. The cost is one idle Worker at all times (its
  memory not measured; a sleeping process costs about 2.6 MiB by the audit's measure). Logs:
  `work/night-1201-evidence/spawn-*.log`.
- `reservationPatienceMilliseconds = 5000` appears twice (`page/process-supervisor.mjs:40`,
  `page/process-worker.mjs:26`, audit core-03), but deliberately: a spawn waits at the process
  count as long as a Worker retries a memory Chromium has not released yet, and the comment above
  the supervisor's says so. No change.
- The memory policy's constants (`page/process-supervisor.mjs:30-105`, 14 of them) are the
  browser host's, not the contract; `docs/process-model.md` now says which limits are the
  kernel's (the contract) and which the supervisor's.
- A full read makes a second kernel call (`process/libc-adapter.c:245-262`, audit perf-02): a
  libc change, so a seed round.

## State, 1 December 2026: the owner on the spare Worker

"No, I prefer simplicity." Not merged; branch `exp/spare-worker` deleted (its commit was
`e2e10a200`). A spawn keeps making its Worker when it starts.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 5 December. No review was made since the owner's request of 1 December. When reviews resume, runtime@0 and display@0 come first (the owner: "runtime and display are very important").
