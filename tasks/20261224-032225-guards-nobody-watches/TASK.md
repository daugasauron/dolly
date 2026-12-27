# The GPU Worker's checks and most of the small modules' can be deleted and every node test still passes

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: audit,test,boundary,security,gpu

## State
Found by running, 24 December 2026, at main b25d9e86a. Nothing is changed. In a copy each check of a file was switched off in turn (each term of `ensure(...)` in the GPU Worker, each `if` that refuses elsewhere) and the node tests run. **No hole was found: every check below is there today and works.** Whether a browser test would notice was read, not run.

Branch `test/boundary-guards` (1b39026b2), from main, holds the six tests of way 1 and nothing else. The coordinator ran them: 24 pass, ten times over, and with `worker.mjs:1801`, `:1698` or `page/network.mjs:46` switched off they fail. `runtime-imports` needs the four small files of a built runtime (`dist/dolly-*-id.mjs`, `-abi.mjs`), as `page/generated.mjs` imports them; a tree never built fails it. Not merged.

## The finding
**host/gpu/worker.mjs: 463 terms, no node test at all.** `test/fixtures/gpu-boundary.mjs` and the hostile kernel's `records:gpu` watch some of them, in a browser with a GPU, in the round. The checks fall in three kinds:

| Kind | Behind it |
| --- | --- |
| Most: enums, counts of a layout, formats, pass state, offsets in a GPU buffer, a mapped buffer's use | WebGPU refuses the call, or `DataView`/`Uint8Array` throws. Judged by reading, not proved one by one |
| Whose scope, which generation, one request at a time, no number used twice, IMPORT's live owner and its 64, a reply's 256 KiB, 64 submissions, 3 frames, 128 MiB of writes | **Nothing.** WebGPU knows no scopes and no replies. A reply longer than its slot (`:124`, `:1698`) runs over the next program's; it stays in Wasm memory |
| 4 Mi vertices a draw, 1 Mi workgroups (`:686`, `:716`, `:1068`) | Nothing, and they hold nobody: `DRAW`, `DRAW_INDEXED` and `DISPATCH` (`:1530`, `:1592`) take any count the device takes |

The 4096 by 2304 of a surface is also asked in `:684` and `:1020`, which the test below does not reach; the device's largest texture is behind them.

**The other files, with the node tests that name them:**

| File | Survive | Not backed by the browser, the page or a typed array |
| --- | --- | --- |
| host/runtime/lease-bridge.mjs | 10 of 12 | all of `:63-67`: busy, revoked, stale, another scope (audio@0, microphone@0) |
| host/download, clipboard, console, runtime/boot-files, runtime/runtime | no node test | four offers at once; focus and the user's activation before a copy (a browser test has the second); what an open console holds; 1 MiB of boot text a call; a process Worker's `blob:` URL |
| page/network.mjs | no node test | "only while `http@0` is enabled", a hard constraint of AGENTS.md; what an inherited or declared policy narrows |
| host/snapshot/session-store.mjs | 18 of 27 terms of a record's two checks | the shape of a record, which an imported file writes (with the new test 10 survive: type checks another term repeats, and the size limits) |
| host/upload/transport.mjs | 7 of 12 | none: each ends in a thrown error or a refused chunk |
| page/image-entry.mjs, page/snapshot-records.mjs | 4 of 7, 9 of 30 | none found: `DataView`, `encodeSpawn` and the image's SHA-256 are behind them |

Not tried: `page/packaged-snapshot.mjs` (too slow here), `page/process-abi.mjs`, `page/wasm-interface.mjs` (their tests need built files the copy lacked) and `page/process-supervisor.mjs`, whose private methods need a kernel.

## Ways to reconcile
1. **Recommended: take the six finished tests** from `work/swarm/audit/scratch-A5/tests/` into `test/`. They need no browser, no build and no GPU (the GPU one has a device that takes everything, so what is refused is refused by the Worker), and 1.7 seconds together. They rebuild nothing.
   - `gpu-worker.test.mjs`, `lease-bridge.test.mjs`, `host-edges.test.mjs` (download, clipboard, console, boot files), `runtime-imports.test.mjs`, `page-network.test.mjs`, `session-record.test.mjs`
   - Each passes on main and on round/0.1.12, the GPU one and the rest five times over, and fails with a check of the second kind out. Where the same check stands twice (`:383`, `:553` and `:1618`; `queueFull` in SUBMIT and before a batch) it fails only with all of them out.
2. The draw and dispatch limits: take them out, or say in `docs/gpu.md` what they are for. A limit three records keep and three others do not is no limit.
3. Only the browser tests as now: a mistake in these lines is found hours later, in the round, or not at all.

## Done when
`node --test test/gpu-worker.test.mjs` fails with `:1801` or `:1698` made true, and `test/page-network.test.mjs` with `page/network.mjs:46` made true.

Closed, 27 December 2026. In the release: tests of the GPU Worker's checks and of the small modules' (test/*.test.mjs, 601 pass).
