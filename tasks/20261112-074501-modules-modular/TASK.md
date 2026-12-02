# Host modules that are modules: the core names none of them, a module plugs in by generic hooks

- STATUS: CLOSED
- PRIORITY: 450
- TAGS: host-modules,architecture,core,kernel,audit,0.1.6

From the Fable 5.2 audit (`tasks/20261112-074500-audit-fable-core`, A1, A2, A7). Owner (2026-11-12): "the host-module actually being
modular is extremely important, this is top priority to fix, if the contract has to change thats
fine, but it definitely seems the current implementation is broken from an architecture point of
view." Earlier: 2026-10-01 "If the core is slop it will be impossible to extend it"; 2026-11-04 "I
feel like the modularity of the host modules have been lost somewhere along the way".

## Closed, 2 December 2026 (core-02): the done-when on main

- The core's code names no module outside its generic tables: the audit's grep at v0.1.9
  (1 December, `work/audit-1201/REPORT.md`) over the supervisor, the process Worker, the kernel,
  the browser entry and `host/modules.mjs`.
- The drop test (1 December, below): `console` and `touch` taken out of `host/manifests.mjs` build a
  runtime that boots images without them, the source and core browser suites passing in Chromium
  and Firefox. `pty` and `threads` taken out build too, but their process-side contracts are inputs
  of every image's identity (`scripts/write-build-id.mjs`), so every image goes stale. That
  coupling is no longer this task's: arch-05 moves `sockets@0` and `pty@0` into `runtime@0`, and
  growth-01's identity proposal now covers which modules' contracts an image's identity needs.
- `host/README.md` gives the kinds a module's manifest declares (`process`, `mailbox`, `kernel`,
  client), `docs/browser-boundary.md` each module's authority.

## State, 1 December 2026: the drop test, run

Run in `work/night-1201` (`night/2026-12-01`), each module taken out of `host/manifests.mjs`
alone, `npm run build:runtime`, then put back (logs in `work/night-1201-evidence/`):

| Dropped | Runtime builds | Image inputs | Source suite | core-browser |
| --- | --- | --- | --- | --- |
| none (baseline) | yes, `c72af241…` | `e6cf3b84…` | | |
| `console` | yes; `console/kernel.c` not compiled | same | 402/402 | Chromium and Firefox pass |
| `touch` | yes | same | 402/402 | Chromium and Firefox pass |
| `pty` | yes | `63c76e81…`: changed | | not run: every image is stale |
| `threads` | yes | `c3fa5401…`: changed | | not run: every image is stale |

So the done-when holds for modules without a process-side contract: the core builds without
them and boots images that do not declare them. A module with one (`pty`, `threads`, and every
module whose manifest lists `process` contracts) is an input of every image: the image build ID
covers the process-side contracts of all the modules the build knows
(`scripts/write-build-id.mjs:9-13`), whether an image declares the module or not. Adding,
dropping or changing such a module rebuilds the whole catalog.

The question for the owner: is that coupling wanted (one sysroot, one identity for every image),
or should an image's identity cover only the contracts of the modules it declares, so that a
new module rebuilds only the images that use it? It touches the seed and the image identity, so
it is a round's change, not a night's.

## State (2026-11-17, ws/modules)

The names the 2026-11-16 audit found left in the core are gone, on `ws/modules` (from
`integrate/0.1.8`):
- `page/process-worker.mjs` starts a thread at the export the thread provider names
  (`threadEntry` in the configure message, `entry` of `host/threads/threads.mjs`, which also
  names its two Worker limits once).
- `page/terminal-text.mjs` imports no module's ABI: input@0's page API gives the pointer
  actions (`inputTransport.pointerActions`).
- `page/browser.mjs` writes no module's configuration: the page's HTTP policy is a page
  resource, `network` (`page/network.mjs`, with `page/http-policy.mjs` and
  `page/http-refusals.mjs`, moved from `host/http/`), which every provider receives; the
  registry's `builder` and `inherited` records, which only http@0 filled, are gone (a child
  build host gets `network.builder()`, a result tab `network.inherited()`). boot() asks the
  registry for a saved session without naming `snapshot` (`mode` is the route's, which
  snapshot@0 reads as "not rebuild").
- The seed compiler (`programs/compiler.cpp`) names no module: `-pthread` links the sysroot
  part `pthread.sysroot` names, which `scripts/build.sh` writes from the manifests' new
  `ccSysroot` (threads@0: `"pthread"`); its check for a threads client without the thread
  entry is gone (only `cc -pthread` links that client, and it exports the entry; the loader
  refuses the rest, `host/threads/threads.mjs`). The pinned compiler reads `threads/` as
  before, the part's name, so the seed works with both until the compiler round.
- The option files of the process sysroot (`rdynamic.exports`, `pthread.exports`,
  `pthread.sysroot`) are written only where a module gives the option
  (`scripts/prepare-process-sysroot.sh`): dropping threads@0 no longer stops the runtime build.

A grep of the done-when's files (`page/process-supervisor.mjs`, `page/process-worker.mjs`,
`kernel/process-kernel.c`, `kernel/dolly.c`, `page/browser.mjs`, `host/modules.mjs`, code
lines, `work/modules/build/module-names.py`) finds module names only as words of
their own: a process's `threads` and `stack` traces, `console.error`, CSS (`display`,
`touch-action`, `html[...]`), `build-log.mjs` and `buildHost`, the kernel's own pty type of
the boot terminal (`kernel/pty.c`), its system snapshot, stream `sockets` and a build's
`input`, the `dolly.process.stack` section of the process contract, and boot()'s public
`http` option (the embedding's `{ policy, relays }`, docs/embedding.md), which the page
turns into its network.

The drop test, measured on `ws/modules` (`work/modules/build/modules-drop.sh`, log
`build/modules-drop.log`, 2026-11-17 11:24): with threads@0, pty@0 and console@0 out of
`host/manifests.mjs`, `npm run build:runtime` builds the kernel and runtime (30 s), and
`system-build` and `core` build on that seed (`core`'s snapshot is the same bytes as with
them, `c27f22f4…`); an image composed of `core` alone, which declares none of them, boots in
Chromium and Firefox on that page and runs its shell (a pipeline, files, a background job and
its status, `build/modules-drop-probe.mjs`), and neither the page's modules nor its manifests
name the three. With the manifests put back the runtime is the same bytes as before
(`04771c98…`) and no image needs a rebuild.

Verified on `ws/modules` with the runtime and the core's 43 images rebuilt on its seed (image
inputs `f3edb8bb…`): `npm run test:source` (474 tests) and `lint:dollyfiles` pass, and the core
browser suites pass in Chromium and Firefox (logs `work/modules/build/modules-tests/*/`;
the last full run, all 56 files after the drop test, in `e/`, and the GPU suites on a private
Xvfb display in `gpu/`). Rebuilds every image (the seed changed): the
0.1.8 round's, which also confirms the seed compiler's part: build `llvm-cc` from `demos/llvm`
with this seed (the pinned compiler links `-pthread` from `threads/` as before, the part's
name), pin it, rebuild the seed, and the next `llvm-cc` must be the same bytes.

For Donna (it runs the kernel and contracts unchanged; these are the changes it meets):
- `dolly-image-0`: `dolly_snapshot_format_version` is gone, and
  `dolly_process_bootstrap_resume_prepare(size)` takes no second parameter (core-09).
- Boot-control files of a build: the host writes the root recipe's text at
  `/etc/dolly/recipe.Dollyfile` (for a site-path locator) and places each `SOURCE` row's file as
  `/etc/dolly/sources/SHA256` (a build input, `dolly_build_input`); the engine fetches nothing
  through `http@0` (modules-r4).
- display@0: the kernel finds the display library at `DOLLY_DISPLAY_LIBRARY`, no longer
  `DISPLAY` (`display.h`'s comment, so `DOLLY_DISPLAY_ABI_DIGEST` changes) (core-07).
- packages@0: a directory other than the page's is answered, each file only where the page's
  HTTP policy admits it, instead of `EACCES`; the contract's constants are unchanged
  (modules-r5). amy uses no `http@0`.
- http@0's manifest has no `fixed`: a host may enable it after boot; disabling it ends each
  transfer in flight with `ECANCELED`.
- threads@0's manifest has `ccSysroot: "pthread"`; the process sysroot holds
  `pthread.sysroot` (the part's directory name) beside `pthread.exports`.
- `test/cases/amy-programs.json` and `amy-tools.json` hold the core's packages alone; each
  demo's are its `demos/DEMO/test/amy-cases.json` (core-05).
- The page's HTTP policy has no trusted bootstrap sources: a program's request for a file of
  the site is judged like any URL (modules-r4).
- The image's own receipt may name its root recipe `FILE:/etc/dolly/upload.Dollyfile` (an
  image built from an uploaded recipe), which `dollyfile install` now accepts there.
- `system` and `system-tools` hold no `curl`, `download` or `upload`, and `git` no HTTP
  remote helpers (the `git-http` package) (modules-r3).

## State (2026-11-14): the compiler's part waits for a compiler round

In the 0.1.6-rc round (`round/0.1.6-rc`, local main `530aeee05`, release `e1c400a5…` on 127.0.0.1:9045) the seed batch (module headers in packages, the layout) changed the seed's runtime, so the
llvm-cc image built a compiler 24 bytes from the pinned one (`12c24b36…` beside `8b700874…`; only
`process-bin/compiler` differs): not a fixed point. The RC keeps the pinned compiler, the one the
previous seed built. This task's compiler part changes the compiler anyway, so both go in one
compiler round before the release: pin, rebuild the seed, and the next llvm-cc must be the same.
Images that took module headers from the seed now install the packages (`b6adf707b`,
`8d270a103`, `72712de09`).

## State (2026-11-13, seed round)

`fix/seed-hygiene` is merged with main on `round/0.1.6-seed` (65de9b568): x11-window, which main
added, includes display@0's and input@0's headers and now uses their packages, as godot and
photocraft do. The ABI tool needs no module's file (7ff68cc32): `validate-process-dso` was
`scripts/dolly-abi.mjs`'s one use of `host/dso/interface.mjs` and dso's fixtures hook its one
caller, which now calls the loader's validator itself; nothing in `scripts/`, `page/`, `site/`,
`kernel/` or `process/` imports from `host/dso/` (grep).

Left, for a compiler round: the seed compiler (`programs/compiler.cpp`) still names modules:
`host_client_libraries` skips `libdolly-sockets.a` and `libdolly-pty.a` (844-845), `-rdynamic`
adds `--export=__dolly_dso_allocate` (893-894), `-pthread` links the `/threads` part and exports
`dolly_thread_start` (861, 889, 928). Decided for that round: a `requested` module's package
installs its archive in `/usr/lib`, which `-L/usr/lib` finds and the auto-linked
`/usr/lib/dolly/process` does not hold, so the scan names nothing; the `-rdynamic` and `-pthread`
exports come from files in the process sysroot that `scripts/build.sh` writes from the dso and
threads manifests, as `-rdynamic` reads its provider symbols from a file already. It takes the
compiler rebuilt in Dolly from `demos/llvm`, restamped and pinned (`docs/sources.md`).

## State (2026-11-13)

Done on `fix/modular`, measured in Chromium and Firefox (threads, console, pty, terminal,
process, nena, host-modules, ended-worker, stack, dso, sockets, display, default, shell, core all
pass; image inputs unchanged, `16a63999…`):

- The supervisor and the process Worker name no module. pty raises its signals with
  `dolly_kernel_raise` into the kernel's one queue, which also holds alarms no handler takes, and
  the supervisor drains `dolly_process_take_raised` (it replaces `dolly_process_take_alarm` and
  `dolly_pty_take_signal`/`_taken_signal`). console starts its program through `start`, a callback
  passed to `supervisor.spawn`. The threads provider (`host/threads/threads.mjs`, now with
  `"phase": "kernel"`) owns its contract, its operation numbers and its kernel exports; the
  supervisor and the process Worker get them from it.
- The kernel core calls no module: the display's terminal is two hook tables in the module table,
  `terminal_output` (display) and `terminal_input` (input), which also reach each other through
  them.
- The registry and the site take the build's modules and the switching rule from the manifests
  (`build`, `switches`), not from names. console declares the `pty@0` it is built on.
- `host/README.md` lists every point a module attaches at.

On `fix/batch`, in the batch round (`round/batch-1112`, work/modular):
- `TIOCSWINSZ` is a generic terminal request (`DOLLY_PROCESS_TERMINAL_SIZE_SET`), which the
  kernel hands to the descriptor's stream kind; the libc adapter includes no module header.
- `host/pty/dolly-pty-supervisor-0.wat` is gone.
- Module code left the core: libc's pthreads are `host/threads/pthreads.c` (and
  `pthreads-start.S`), libcurl over http@0 is `host/http/libcurl.c` (a `tools` entry, which the
  curl package sources), the dso and http checks are test fixtures.
- A module's part of the seed is its own script (`seed` in module.json): `host/threads/seed.sh`
  builds the threaded libc into `build/process-sysroot-parts/threads/`, which the sysroot holds
  as `threads/` (where `cc -pthread` looks). build.sh runs every module's.

Decided, not done (audit A1): html@0 and download@0 stay dispatch imports with their own
framing. http@0 stays one too (bulk, streamed), so moving one of the three onto the lease bridge
removes no kind of mechanism and adds lease bookkeeping to its client; download@0 moves bulk
bytes as upload@0 does the other way. The kinds are listed in `host/README.md`.

The drop test (2026-11-13, on main's code with the console id fix, `work/audit`): with pty@0 and
console@0 out of `host/manifests.mjs`, the runtime builds (image inputs `63a92c02…`: their headers
leave the seed), `default`'s closure builds on that seed (18 images), and `default` boots in
Chromium and Firefox with its shell, pipelines and files working and neither module among the
page's (`runtime display download http input nena packages snapshot upload`). With threads@0 out
as well, the image build stops: `Dollyfile-system-build` sources `host/threads/threads.h` and its
ABI header, which are then no trusted input. system-build installs and exports by name the headers
of the modules whose clients are in the seed (http, display, input, download, upload, threads,
dso), and fifteen recipes assert them by name (`REQUIRES HEADER http`, ...); `scripts/build.sh`
also names sockets and pty when it lists the clients the runtime library links.
Left: the core recipe without module names: each such module's headers in a package of its own
(as gpu@0's are in libdolly-gpu), which the recipes that compile against them install, so a module
leaves the repository with its package; and build.sh's client list from the manifests.
On `fix/seed-hygiene` (2026-11-13, work/seedwork: e0528e0e2, 570f670a5, c566ac0a4, 5a855d797;
image inputs `2ee43eaf…` before, `98bc4c57…` after; the suites of the hygiene task pass on it):
- A module's header and client reach programs through its package, as gpu@0's do:
  `Dollyfile-libdolly-{display,input,download,upload,nena,packages,pty}` are new; threads@0's
  header is `Dollyfile-libdolly-threads` and its client went into its part of the seed
  (`host/threads/seed.sh`), the threaded libc that `cc -pthread` links and the one place it is
  linked. `Dollyfile-system-build` sources and exports no module's header. The seed holds two
  modules' headers and clients, by the manifests (no `package`): http@0's, with which the recipe
  engine downloads before any recipe runs, and dso@0's, whose loader `cc -rdynamic` exports
  (`--export=__dolly_dso_allocate` in `src/compiler.cpp`, the pinned seed compiler).
- The recipes that compile against them install them: `system` (display, input, download, upload,
  threads: the modules it declares, so what is built FROM it has them, the suites' fixtures among
  it), `ghostty-build` (display, input), `sdl2` and `wine-build`; `transfer`, `nena`, `amy`,
  `godot`, `godot-editor`, `photocraft`, `janis`, `tmux`, `xterm`, `voice` and `ghostty-gtk`
  `USE` theirs. Nothing exports `HEADER http` or `dso` now, so the rows requiring them went (amy,
  curl, python, libffi, janis). The demo recipes are edited, not built here.
- `scripts/build.sh` takes the clients `cc` links unasked from the manifests: `requested` on
  sockets and pty (`host-modules.mjs links`); the unused `DOLLY_CLIENT_LIBRARIES` is gone.
  Still naming modules, in the seed compiler (a compiler round, `docs/sources.md`):
  `src/compiler.cpp:844-845` (`libdolly-sockets.a`, `libdolly-pty.a`), `-rdynamic`'s dso export
  and `-pthread`'s `threads/` part and `dolly_thread_start` export.
- dso@0's contract fixtures are its manifest's `fixtures` (`test/build-dso-fixtures.mjs`, which
  now stamps and validates them too), which build.sh runs for every module, and the image build ID
  covers the process-side contracts the manifests name (`write-build-id.mjs`), where both named
  dso: with dso out of the manifests the runtime build stopped at `validate-process-dso`
  (`ENOENT build/dolly-dso-0.wasm`, `build/seedwork-drop-dso-before.log`).
- No contract changed (the kernel's and the process ABI are as they were): Donna needs nothing.

The drop test, measured (`build/seedwork-drop*.log`): console, pty, dso, stack and sockets out of
`host/manifests.mjs`, the runtime builds (its kernel module table without pty, sockets and console,
`dist/` without their contracts, the seed's `/usr/include/dolly` with http's alone, image inputs
`6a7e498d…`), and default's and system's closures build from it. default boots: the default suite
passes but its `amy list` step, which fails without the drop too (the runtime Worker bundle's
`src/images.mjs`, `20261112-090000-audit-startup`); the core, shell, threads and terminal suites
pass in Chromium and Firefox; the process suite stops at its dso checks (`dist/dolly-dso-0.wasm`),
which test the dropped module. threads@0 is not droppable from default's closure: git, in
system-tools, links `-pthread` and declares it.

Left: the seed compiler's names (above), for its next round; `scripts/dolly-abi.mjs` imports
`host/dso/interface.mjs`, so the dso directory cannot leave before that check moves with it.

## Found

- "Host module" names seven mechanisms (A1): leased devices (gpu, audio, microphone, nena: one
  import, `src/device-lease.c`), dispatch imports with their own framing (http, download, html),
  mailboxes in kernel memory (display, input, touch, upload, snapshot), kernel exports the host
  calls (console), kernel features the supervisor delivers (threads, pty, sockets), process-Worker
  code (dso, stack) and reserved URLs on the broker (build, packages).
- The core knows modules by name (A2): `src/process-supervisor.mjs` imports `host/threads/*` and
  calls `dolly_threads_*`, `dolly_pty_take_signal`/`_taken_signal` and `dolly_console_spawn`;
  `host/runtime/runtime.mjs` imports the supervisor back. The kernel core calls the display's and
  input's functions (`src/dolly.c:156-212`, `src/process-kernel.c:1780`, declared in
  `src/process-kernel.h`). Disabling `pty@0` or `threads@0` removes no code path.
- Every module's `kernel.c` is linked into every kernel; a manifest switches only the JavaScript side.
- A runtime is "a module that provides the kernel", with plural machinery for the one there is (A7).

## Do

- The core (kernel core, supervisor, workers, boot, registry) names no module but `runtime@0`.
  Module code lives in its directory and attaches through generic hooks: the kernel module table
  (operations, release, signal and event hooks), one supervisor event export in place of the
  module-specific polls (a signal for a pid, a spawn on given streams), and Worker-side hooks the
  registry calls.
- `host/README.md` states the kinds a module may be and what each provides, short enough that a
  reviewer can ask "does it follow the pattern".
- The kernel is built from the modules the manifests list (`host/manifests.mjs`), so a module
  removed from the list is absent from the kernel too.
- Contracts change where they must; Donna is told of each change (it runs the kernel and contracts
  unchanged).

## Done when

- `grep` finds no module name but `runtime` in `src/process-supervisor.mjs`, `src/process-worker.mjs`,
  `src/process-kernel.c`, `src/dolly.c`, `src/browser.mjs` and `host/modules.mjs`, except through the
  generic tables.
- A module dropped from `host/manifests.mjs` builds a kernel and runtime that boot images not
  declaring it (measured for pty, console and threads at least), and the browser suites pass.
- `host/README.md` and `docs/browser-boundary.md` say the kinds; Donna's task records the contract
  changes.

Measured for the owner's question, 1 December: what the image identity covers changed rarely.
Since v0.1.5 (7 November), by `git log` of the inputs of `scripts/write-build-id.mjs`: the five
module WATs with a process side (threads, dso, stack, sockets, pty) changed in 2 commits, both
pty on 12 November in one batch; the process ABI in 1 (`a4fa49dfc`, 28 November), apart from the
layout move and comments. The seed changed in each of 0.1.9's five seed rounds, and each of those
rebuilds every image whatever the identity covers.
