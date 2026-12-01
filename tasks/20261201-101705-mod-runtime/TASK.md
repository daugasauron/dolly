# Module review: runtime@0, the kernel's memory, clocks, time zone, entropy and process Workers

- STATUS: OPEN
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

## The review

What the module gives and to whom; whether each file it names is its own; its open tasks
(`tatr ref`, `grep -rl runtime@ tasks/`); its tests and what they leave out; defects found.
Fixes that stay inside the module are made and tested in both browsers; a change to its contract
or to another module is written here for the owner, not made.

## Done when

A dated State here says what was reviewed, what was fixed (commits, tests) and what is left.
