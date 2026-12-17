# aretha@0: the window system as a host module, its kernel side out of kernel/ behind generic boot and open hooks

- STATUS: CLOSED
- PRIORITY: 590
- TAGS: core,kernel,host-modules,aretha,overnight

## State (17 December 2026, 02:19)

On feature/aretha-module (work/aretha), built on the round's images (round16 is still running):
9639c7879 the module, 11b382d2b the kernel built in Dolly and pinned (d7d37196), 05c7ccfc8 the loops,
c20db83e5, 9863ec190 cher's pins, 27063c834 fix/round16-source, 19f97b57d dolly-docs' pins.
- `build:runtime`: runtime bdaa5572…, image inputs ab25934f…, the same as before the change.
- `--plan` on aretha's kernel reuses the round's llvm-build, mojo-llvm, rust and python; display@0's
  `dolly-display-0.wasm` is byte-identical (13fc0f59…) to the round's.
- `grep -rn 'dolly_window\|scanout\|/dev/win' kernel/` finds nothing.
- test:source 488/488 (with fix/round16-source, which the round's own tree needs too).
- Pass in Chrome and Firefox: core (alone; 120 s deadline once missed under load 25), display,
  display-cursor, terminal, input-keys, touch, host-modules, hostile-kernel, clipboard, nena,
  perimeter, pointer; and aretha itself: cher, workspaces, spaces, nest, phone-shell, surface,
  whitney c-window, mojo-terminal's terminal (first pass, 01:24-01:51); 10x series of the changed
  ones under way.
- Pass in Chrome and Firefox (02:19-02:38): whitney imgui, sdl-cher (imgui-demo under wm and
  phone-shell, X under wm), sdl2.
- display@0's X11 path, pass in Chrome and Firefox (03:27-03:42): desktop, desktop-clipboard,
  desktop-focus-keys (the first two once more after galculator and GridCraft were registered).
- Left: test:artifacts,
  npm-browser once the round has built desktop and the whole catalog; merging the round's pins
  (take the round's kernel and source pins, then repeat step 9).
In the round (17 December 04:38): round 16's second run needed another full round (the seeds it built were
not yet a fixed point), so feature/aretha-module is merged into round/seed-10 (62e612891) and its
kernel, with the round's umask fix, is the pinned seed kernel (5a9e56fc, 7980383f4); the third run
(work/night-2026-12-09/round16c.log) rebuilds every image with it and runs every suite. Close on its verdict.
Evidence in work/evidence-2026-12-16/aretha (demos.txt, sdl.txt, core.txt, rerun.txt).
The third run's suites FAILED (12:10, build/round/suites.log in work/night-1201; the GPU stage
runs on): (1) test/dolly.artifacts.mjs "system snapshots are sealed to their visible recipe chain":
its list of core images lacks `kernel` (Dollyfile-kernel, new in this round); (2)
demos/cher/test/workspaces-browser.mjs launches a headed browser in the suites stage, where there is
no display: it belongs in demos/run-browser-tests.mjs's `display` list beside cher's other tests;
(3) demos/libc-test/test/libc-test-browser.mjs in Firefox: "host providers closed" (Chromium passed).
Fixes on round/seed-10 once the round ends; each failed test 10 times alone, then the round again
(seed and images from the cache).
The round ended failed at 13:02 (31G free): its GPU stage 33 passed, 2 failed, both Godot in
Firefox and both on time: godot-gpu ("the editor did not run the 2D game in two minutes", the game
ran four times by its output) and godot-flyover ("frames are even": p95 26.6 ms, p99 34.5 ms). Both
passed in 13 of the 14 rounds before; my headless browser tests and native benchmarks ran on the
machine meanwhile (no hardware GPU, but load), so they are suspects of mine until 10 runs alone say
otherwise. Committed on round/seed-10 (4b275af00): the kernel image in test/dolly.artifacts.mjs
(it passes, 22 of 22) and workspaces-browser in run-browser-tests.mjs's display list. Left before the
round again: libc-test in Firefox, godot-gpu and godot-flyover in Firefox, workspaces on a display,
10 times each alone.
Alone (13:30-15:03, round16c-alone.sh): godot-flyover 10 of 10, godot-gpu 10 of 10 (the round's
failures were my load), workspaces on a display 10 of 10 in both browsers, libc-test in Firefox 9 of
10 (run 7 at 14:27, during Ladybird's libraries' build: "host providers closed" again, the runtime
Worker's end). The harness said nothing of why: demos/browser.mjs's submit now adds the page's FATAL
line (round/seed-10 3fd2322de); libc-test in Firefox runs 10 more times with it (libc-alone.sh) to
name the cause before the round runs again.
libc-alone (15:05-15:40, under Ladybird's builds): 10 of 10. So 19 of 20 alone and one failure in the
round, both under load, the cause not yet named; the next one names it. The round runs again on
round/seed-10 with 4b275af00 and 3fd2322de once the machine can be kept quiet for its GPU stage
(after Ladybird on whitney is on cher's workspace 2).
Round 16d started 16:36 on 3fd2322de (work/night-2026-12-09/round16d.sh and .log; 35G free).

## Where to work

A new worktree and branch (`feature/aretha-module`) from round/seed-10 with feature/cher-day merged
(`git merge --no-ff`; its two commits 0e436b34c and 1d25b5baa are not in the round). Not in
work/night-1201, where the round runs. main lacks the Mojo stack. When the round ends and pins its
own kernel ("Seeds: pinned"), merging it conflicts in `config/source-pins.sh` and `Dollyfile-kernel`:
take the round's, then repeat step 9 (the kernel is a function of the merged sources).

First action, before any edit: `npm run build:runtime` in that tree and keep its last line,
`dolly: runtime sha256:… ; image inputs sha256:…`. The image inputs must be the same after every step
below. If they differ, something reached the seed: stop and find it (`git status`,
`build/seed-include`, `build/libc-source/dolly-include`, `build/process-seed`).

## Steps

Nothing in this task touches a file that is an image's source (no `demos/cher/*.c`, `*.mojo`,
`win.h`, no recipe, not `demos/sdl2/SDL_dollyvideo.c`): their comments that name `kernel/windows.c`
are fixed by the tasks that rebuild those images.

1. `git mv kernel/windows.c host/aretha/kernel.c`. In it:
   - `dolly_windows_boot` becomes `static int boot(void)`, unchanged inside.
   - `dolly_window_open(int kernel_fd, uint32_t flags, stream)` becomes
     `static int open_node(int pid, ino_t node, uint32_t flags, dolly_kernel_socket **stream)`: the
     `fstat` goes (the kernel passes the node), `opened.st_ino` becomes `node`, `pid` is unused.
     The guard `root.new_node == 0` stays.
   - `#include "display/scanout.h"` (step 2) for the two scanout calls.
   - At the end: `const dolly_kernel_module dolly_aretha_kernel = {0, .boot = boot, .open_node = open_node};`
     The leading `0` is read by `test/host-modules.test.mjs` ("no two contracts claim one process
     operation number": a first initializer `0` with no second is a module without operations).
   - The file's head comment stays for now; `aretha-header` moves the protocol's text to the header.
2. New `host/display/scanout.h`: the two declarations and their comment from
   `kernel/process-kernel.h:183-186` (`dolly_display_scanout_buffer`, `dolly_display_scanout_present`).
   `host/display/kernel.c` includes `"scanout.h"`; its comment at :500 names `host/aretha/kernel.c`.
   `host/display/module.json` gets `"files": ["scanout.h"]`. This is display's kernel API for another
   module's kernel side (rule 2). `files` are not in `DOLLY_DISPLAY_ABI_DIGEST`
   (`scripts/generate-abi-constants.mjs:89-103` hashes `headers` only): after `build:runtime`,
   `git diff host/display/display-abi.h host/display/abi.mjs` is empty.
3. `kernel/process-kernel.h`:
   - `dolly_kernel_module` gets two members at its end (the other modules initialize by position):
     ```c
     /* Once at boot, after the modules' device files are made: what the module makes in /dev
      * itself (dolly_kernel_make_device), such as a directory whose files come and go. Zero, or a
      * negative errno, which ends the boot. */
     int (*boot)(void);
     /* An open of a file that is no module's device_file, by its node: 1 with the stream if the
      * node is this module's (held once, for the caller to release when placed), 0 if it is not,
      * or a negative errno. */
     int (*open_node)(int pid, ino_t node, uint32_t flags, struct dolly_kernel_socket **stream);
     ```
   - Delete :178-186 (the windows' and the scanout's declarations). Reword :43-44 (drop "as
     dolly_window_open does") and :173-175 (drop "and the windows' directory").
4. `kernel/process-kernel.c`:
   - `dolly_kernel_devices_boot` (:234): after the device files, a second loop calls each module's
     `boot` and returns its first non-zero status; `return 0`.
   - `device_open` (:246): after the `device_file` loop, a loop over the modules with `open_node`,
     passing `opened.st_ino`, returning the first non-zero answer; `return 0`.
   No other line of `kernel/` changes. Then `grep -rn 'dolly_window\|scanout\|/dev/win' kernel/`
   finds nothing (`kernel/fs.c` keeps its own word window, of bytes).
5. `host/runtime/module.json:14`: remove `"../../kernel/windows.c"`.
6. New `host/aretha/module.json`:
   ```json
   {
     "name": "aretha",
     "version": 0,
     "gives": "windows as files: a program's pixels and events, shown by a window manager",
     "fixed": "its windows are kernel state: the page has nothing to switch",
     "dependencies": ["runtime@0", "display@0"],
     "imports": [],
     "host": "aretha.mjs",
     "contracts": [],
     "process": [],
     "headers": [],
     "kernel": ["kernel.c"],
     "client": []
   }
   ```
   `display@0` because the kernel side calls display's scanout. No `phase`: its Worker side has no
   `start`. Check `gives` and `fixed` against nena's record sizes (`test/host-modules.test.mjs`).
7. New `host/aretha/aretha.mjs`, a comment and `export {};`: aretha@0 has no page side; its windows
   are files in kernel memory, which a manager presents through display@0's lease or gpu@0's
   surfaces. (`host` is not optional: the umbrella's findings.)
8. `host/manifests.mjs:4-5`: add `"aretha"` after `"clipboard"`. `scripts/package-npm.mjs:46`: add
   `"aretha"` to `runtimeModules` (its manifest travels with the kernel that implements it, in the
   `dolly` package; it is no device module with code of its own). Docs, each a few lines:
   `host/README.md` (the kernel-side bullet gains `boot` and `open_node`), `docs/host-modules.md` (a
   row for aretha; a first "Rules" section from the umbrella), `docs/kernel.md` (the table at :23-30),
   `docs/display.md:62-66` (the section says aretha@0 and `host/aretha/kernel.c`, and gains
   `/dev/win/space` from the kernel file's head comment), `docs/browser-boundary.md` (a row: no
   import, no page code, no mailbox). Check `docs/npm.md` and `docs/embedding.md` for a list of the
   `dolly` package's modules (memory: docs are functional, tests read them).
9. Build and pin the kernel, once for this task and `aretha-header`:
   ```sh
   npm run build:runtime                 # the same image inputs as the first action
   npm run test:source
   DOLLY_BUILD_IMAGES=kernel npm run image   # Dollyfile-kernel: its kernel.tar pin changes
   node scripts/pin-seed-kernel.mjs      # config/source-pins.sh: DOLLY_SEED_KERNEL_URL, _SHA256
   npm run build:runtime                 # the same image inputs; a new runtime ID
   npm run image -- cher --plan          # nothing to rebuild
   npm run image -- llvm-cc --plan       # nothing to rebuild
   npm run test:artifacts
   ```
   The pinned kernel exists only in this tree's `.cache/dolly-seed-kernel-SHA256.wasm` until a
   release carries it: copy it into the `.cache` of any tree that takes these commits.

## Verify (headless; unset DISPLAY except for the GPU tests' own display)

- `node test/core-browser.mjs`.
- The device files and the terminal, each alone in Chrome and Firefox: `test/display-browser.mjs`,
  `display-cursor-browser`, `terminal-browser`, `clipboard-browser`, `input-keys-browser`,
  `pointer-browser`, `touch-browser`, `host-modules-browser`, `nena-browser` (its list gains aretha),
  `perimeter-browser`, `hostile-kernel-browser`, `npm-browser`.
- aretha itself: `npm run test:demos -- cher whitney mojo-terminal` (spaces-browser and nest-browser
  open dynamic nodes; surface-browser and the tests that run `solo` use the scanout), and
  `demos/sdl2/test/sdl2-browser`, `demos/cher/test/sdl-cher-browser` (SDL windows under wm).
- display@0's X11 path unbroken: `demos/desktop/test/desktop-browser`, `desktop-clipboard-browser`,
  `desktop-focus-keys-browser`.
- Before merging: `npm run test:browser`, `npm run test:demos`.

A test that fails is run on the base commit first: the round under way may already know it.

## Done when

- `kernel/` has no line naming `/dev/win`, a `dolly_window` function or display's scanout; `host/aretha/` holds the
  kernel side and the manifest; the table reaches it through `boot` and `open_node`.
- `build:runtime` prints the image inputs of the first action; `--plan` rebuilds nothing for cher and
  llvm-cc; only `Dollyfile-kernel`, `config/source-pins.sh` and sources changed.
- The tests above pass in both browsers; display@0's digest is unchanged.
- Committed on the branch with the pins, the evidence (the two build:runtime lines) in this task's
  closing section.

## Closed (18 December 2026, 05:00)

The core round of 16 December passed: `scripts/round.sh verdict` on 8167f3756 (round/seed-10,
04:59; work/night-2026-12-09/round16e.log, round16f.log, round16g.log), every image rebuilt with
aretha@0 and every suite and GPU test run in both browsers. Merged into main --no-ff (ede63fca2).
`kernel/` names no `/dev/win` and no `dolly_window`; the evidence above (the image inputs, `--plan`).
