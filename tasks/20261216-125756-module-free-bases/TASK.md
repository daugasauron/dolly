# Investigation: base and toolchain images free of host modules, so a module's change rebuilds only what uses it

- STATUS: CLOSED
- PRIORITY: 620
- TAGS: core,investigation,build,seed,images,architecture

## State (16 December 2026, 22:03)

Measures 1, 4 and 5 in part, 17 December 00:24 ("Measured", below).

The owner: "a large high priority investigation task. That will be one of the most
crucial items, getting this right is the fundamental point of this whole project." An investigation
first: measure, then decide, then one core round that rebuilds everything once. Part of
`tasks/20261216-124202-modular-host-modules` (rule 5); `tasks/20261216-125756-seed-module-headers`
is the part already proven and goes into the same round.

## The goal

"mojo, llvm, python etc do not need a display to compile the artifact, so they should be able to
remain exactly the same even if the new/old display host modules are changed, avoiding A LOT of
rebuild dependencies." With 100 modules, a module's header, client, kernel side or page side must
reach only the images whose programs use that module.

## What is known (round/seed-10, b824d9292)

Three ways a module reaches an image that does not use it:
1. The seed. Every module's header is in it (`libc/prepare.sh:47`, 40 files), packaged or not; the
   clients of runtime, http and dso and threads@0's object too; `rdynamic.exports` and
   `pthread.exports`; and every process contract is in the build ID (threads, dso, stack:
   `scripts/write-build-id.mjs:12-14`). Any of these changes every image.
2. The base images. `Dollyfile-system-tools:91` installs `Dollyfile-display` (the terminal library
   from `ghostty-build`, which installs `libdolly-display` and `libdolly-input`; also the fonts and
   `/etc/termcap`); `Dollyfile-system:19-21` installs `libdolly-display`, `-input`, `-threads`.
   77 of 358 recipes are `FROM` system-tools (47) or system (30): llvm, mojo, python, rust, cmake
   among them. Clean today: system-build, cc, core, kernel, zig-build.
3. Declarations. `REQUIRES HOST display@0` on 113 recipes and input@0 on 112; 54 of the 113 are
   packages without `ENTRY` (`llvm-build:4`, `mojo-compiler:4`). A recipe's host requirements are an
   input of its image, and an installer must declare what its packages declare, so a declaration
   spreads upward. `test/host-modules.test.mjs:15-44` expects the present sets (system and
   system-tools with the terminal's; every image with `ENTRY` with display@0 and input@0).
Also: the kernel's generic module struct has the terminal's fields (`kernel/process-kernel.h:41-42`,
read by `kernel/dolly.c`).

## Measure first (no change yet; scripts in the scratchpad, results in this task)

1. The graph, from the recipes as `scripts/dollyfile-graph.mjs` loads them: for every module
   package (`libdolly-*`, `display`, `html`, `stack-wrap`, `curl`, `nena`) and for every
   `REQUIRES HOST` line, the images whose closure holds it and through which edge (`FROM`, `INSTALL`,
   `USE`, `COPY`). A table: module by image count, split into "its programs call the module" and
   "inherited from a base".
2. Which images truly need a terminal. An image needs display@0 and input@0 when a person types at
   it: it has an `ENTRY`, or is installed into one that has. For each of the 54 packages without
   `ENTRY` that declare display@0: which row forces the declaration (an `INSTALL` of
   `Dollyfile-display`, a `USE`, a program that records `display@0` in `dolly.host`), and does any
   of its own programs record it. Read the records with `host/requirements.mjs`
   (`executableHostRequirements`) over each image's snapshot.
3. What a build step itself uses of the base's terminal files. A build runs with the runtime and
   the `build` modules only (http, threads, dso, stack), never display@0. So the question is files:
   which recipes' steps read `/usr/lib/libdisplay.so`, `/etc/termcap`, the fonts under
   `/usr/share/fonts`, or `<dolly/display.h>` and `<dolly/input.h>` from the base rather than from
   their own `USE`. Find them by building system-tools and system without those rows in a scratch
   tree and running `npm run image -- IMAGE --plan`, then the real builds of a sample: llvm-cc,
   mojo-compiler, python, rust-build, cmake, less, emacs, neovim, ghostty-gtk, sdl2.
4. Which tests boot a base or toolchain image at a terminal (`browserTest(..., { image: "system" })`
   is in most of `test/*-browser.mjs`): count them, and decide what they boot afterwards.
5. The cost of the round and of a later header change, before and after, as numbers: images rebuilt
   by an edit to `host/display/display.h`, to `host/gpu/gpu.h`, to `host/threads/threads.h`, today
   (all 358, through the seed) and in the proposed shape.

## Measured (17 December, 00:24; feature/aretha-module = round/seed-10 + aretha, 366 recipes)

Scripts (work/night-2026-12-09/bases/, not in git): `graph.py` (closures over every `FROM`/`INSTALL`/`USE`/`COPY`),
`simulate.py` (the same with rows removed), `path.py` (one chain from a recipe to a package).

1. Reach today, as recipes whose input closure holds the package (a pin change rebuilds each):
   libdolly-display and -input 318 (270 of them first through `FROM`), display (the terminal) 315,
   curl 277, libdolly-threads 204, clipboard 66, touch 57, audio 48, gpu 45, aretha 4.
2. Terminal rows in bases: system-tools (`INSTALL display`), system (`INSTALL libdolly-display`,
   `-input`), rust-sdk (`INSTALL display`; rust-build is `FROM` it, so ripgrep, fd, typst, zenity,
   cbindgen, protox and cargo, which spidermonkey `USE`s, inherit it) and gtk-build (`INSTALL
   libdolly-display`, `-input`, `-clipboard`: GTK's own backend, but urw-base35-fonts and
   ladybird-deps are `FROM` it). No other base names a module package itself.
3. Python is `FROM system` (the whole terminal image: session-recover, core, cc, posix, ninja,
   display, input, threads), and llvm-tablegen and mojo-llvm `INSTALL python`: that is how llvm-build
   and mojo-compiler reach display. cmake `USE`s curl (cmake's own downloads; real).
4. Option A's count (simulate.py): without the rows of system-tools and system, libdolly-display
   reaches 140 recipes, display 72; without rust-sdk's as well, 119 and 36. What is left is GTK, SDL2,
   X and Godot programs and the images that open them. threads (204) and curl (277) are unchanged:
   both are build tools' (pthreads, cmake's downloads).
5. Tests: 58 test files boot `system` (66 places), 45 `default`, 13 `desktop`, of 206 browser tests.
6. aretha's change itself (step 1 and 2): on aretha's kernel, `--plan` reuses the round's llvm-build,
   mojo-llvm, rust and python; `dolly-display-0.wasm` is byte-identical.

7. The conflict, counted: 25 recipes have an `ENTRY` (so a terminal and display@0) and are built on
   by others (`FROM` or `COPY`): system-tools, system, tools-build, cmake-build, x11-build, gtk-build,
   rust-sdk, rust-build, llvm-tablegen, llvm22-tablegen, llvm-build, mojo-llvm, mojo-compiler,
   ghostty-build, lean-stage0, pi-runtime, pi-minimal, gamedev-sdk, blender-deps, ladybird-deps,
   zero-ad-deps, rts-build, rust-llvm, wine-build, ladybird-browser. Every toolchain image is
   openable today. Option A means no `ENTRY` on a base (a leaf opens it); option C keeps them
   openable with no terminal in their closure. Effective host requirements over the 360 built
   images: display@0 114, input@0 113, threads@0 174.

8. Measure 5, a header edit's rebuild in recipes (of 366): today every header is in the seed, so
   each of display.h, gpu.h, threads.h rebuilds all 358 catalog images. With the headers out of the
   seed only (seed-module-headers): display.h 318, gpu.h 45, threads.h 204. With option A as well
   (rows out of system-tools, system, rust-sdk): display.h 119, gpu.h 45, threads.h 204.

9. Measure 2, the programs' own records (`hostrecords.mjs`: every Wasm file an image adds or
   changes over its `FROM`, read with `executableHostRequirements`): system-build, system-tools over
   it and system over that hold no program that records display@0 (one records threads@0); python
   over system records dso, http and threads once each; llvm-build over llvm-tablegen dso@0 twice;
   none records display@0. The bases' and toolchains' display@0 is their terminal's `ENTRY` and the
   rule that an installer declares what it installs, not anything their programs call.

10. The terminal's files in recipes (grep): /etc/termcap is display's own `FILE`; less, emacs, tmux,
    zsh, xterm and libterminfo name termcap, and of them only less reads /etc/termcap (at run time,
    from its image's terminal), none at build time. libdisplay.so: display and ghostty-build only;
    `<dolly/display.h>` and `<dolly/input.h>` outside their packages: raylib alone (its own `USE`s).
    /usr/share/fonts: imagemagick and ladybird name urw-base35-fonts' (their own `INSTALL`/`COPY`);
    dmenu, icewm and gtk-runtime point fontconfig at the directory, where at run time the base's
    terminal font (Iosevka, display's) is found: a run-time need, met by whatever leaf opens them.
    The grep finds no build step that needs the base's terminal files; measure 3's builds confirm.

11. Measure 2 over packages that declare display@0 (02:30, new-seed builds): sdl2 over cmake-build
    holds no program that records it (a library: its programs' links record it); imgui-demo, fingers,
    Xsdl and gpu-window do (with input, audio, touch; gpu-window gpu@0 too); cher-build's wm, solo and
    phone-shell record display@0 (their leases and scanout), launcher and bar nothing. No program
    records aretha@0: `<dolly/aretha.h>` and tina.h are headers without a `dolly.host` record, so under
    the declaration rule above an image of /dev/win clients could not declare aretha@0. aretha needs a
    record of its own (tina.h's, as the client libraries of the other modules carry one) before that
    rule is made final.

12. The seed half, built (fix/seed-module-headers, 17 December 05:22): with the libc's tree holding only
    what the seed compiles against (15 `<dolly/…>` headers, was 40), touching host/display/display.h
    leaves the image inputs as they are (e8ee7749 before and after), and system-build, make, zlib,
    curl, cc and git-http built on that seed are byte-identical to round 16's on the 40-header seed.
    So of measure 5's three steps, the first (out of the seed) is proven and costs no byte of any
    image; the 318 → 119 step is the bases', this task's decision.

Next: measure 2 over the 54 packages without `ENTRY` that declare display@0 (most are GTK, SDL2,
X and Godot programs); measure 3 needs scratch builds after the round.

## Leaning (17 December, 00:43; to settle with measure 3 and the owner's read)

The measures say the terminal is the only thing that puts display@0 into bases and toolchains: no
program there calls the module; the terminal is a resident plugin the kernel loads from the image's
own `/usr/lib/libdisplay.so` (`EXPORTS ENV DOLLY_DISPLAY_LIBRARY`), with Ghostty's fonts and
`/etc/termcap`, all `COPY`d by `Dollyfile-display` from ghostty-build. So the choice is where a
terminal comes from when an image is opened:
- A (leaf terminals) keeps it in images but moves it to leaves: 25 recipes are both bases and
  openable, so either each gets a leaf of its own or toolchain images stop being openable.
- C (the terminal arrives at open time, e.g. the `display` package installed by the page with
  packages@0) keeps every image openable and every image's closure terminal-free; a terminal change
  then rebuilds nothing, like a module's page side. Its cost is a contract: the terminal plugin must
  match the kernel-plugin ABI of the runtime that opens it, so it travels with the runtime's release
  rather than with images. It also fits the Mojo terminal, a program the page could start the same
  way.
Leaning C, with A's declaration rule (an image declares display@0 and input@0 only if a program of
its own records them). To measure before choosing: how the packages@0 install-at-start path would
carry the terminal: never into a build Worker, always into an opened session, and
what `scripts/package-npm.mjs` and the npm sandboxes would ship.

## Decided (owner, 17 December 08:18): C, the terminal arrives at open time

display@0 brings its own terminal, as it brings its page side: no image's closure holds it, and
a change to it rebuilds nothing. Declarations follow A's rule. Implementation on
feature/terminal-at-open (off fix/seed-module-headers, the same round):

1. display@0's Worker side (`host/display/display.mjs`) lays the terminal into every session it runs
   in, in the modules' `imageRestored({ files })` hook (after the image or saved session is
   restored, before its environment): the `display` package of the page's own image directory
   (its catalog record by name, read and checked as packages@0 reads one:
   `loadPackagedSnapshotMetadata`, `packagedSystemSnapshot`), its files written over the image's
   (`files.write`: fonts, licences, `/etc/termcap`), and `libdisplay.so`'s bytes kept. `start`
   compiles those bytes as the kernel plugin. No package, a clear failure.
2. The kernel no longer reads the library: `dolly_display_prepare`, `_module_address`,
   `_module_size` and `DOLLY_DISPLAY_LIBRARY` go (`host/display/kernel.c`,
   `dolly-display-0.wat`); Wasm no longer names the bytes the page compiles. `Dollyfile-display`
   drops its `EXPORTS ENV` and `EXPORTS LIB` (nothing links it).
3. Recipes: no `INSTALL /Dollyfile-display` anywhere (37 recipes: system-tools, rust-sdk, default,
   the leaves); system drops `libdolly-display` and `-input`; gtk-build keeps its three (GTK's
   backend calls them).
4. Declarations: an image with an `ENTRY` declares display@0 and input@0 (a person types at it);
   a package declares only what its programs record (measure 11); an installer declares its
   packages' recorded requirements, not an `ENTRY`'s terminal. `test/host-modules.test.mjs` follows.
5. Tests that compile against `<dolly/display.h>` or `<dolly/input.h>` in `system`
   (host-modules-browser, phone-browser) install those clients themselves, as pointer-browser does.
6. npm: the `display` package ships wherever an image directory is packaged
   (`scripts/package-npm.mjs`).
7. Docs: `docs/display.md`, `docs/host-modules.md` (rule 5's line), `docs/browser-boundary.md`
   (display's page side reads one package of its own directory).

State (17 December 08:42), feature/terminal-at-open (work/seed-headers, e26dd2643, 842d947e9,
33b1cf6bb): steps 1-3, 5-7 done; image inputs unchanged (e8ee7749); test:source 488/488. Beyond the
list: an image's route carries the terminal's record beside the image's (`records`); a selection of
images (`selectImageDefinitions`, so a site, a build and an npm application) and a single-image
build hold the terminal beside every image with an `ENTRY`; dolly-build copies it into the sites it
writes. Step 4 dropped: a declaration is a string that changes only with a module's version, so
it rebuilds nothing; the rule stays. No image's closure holds the `display` package
(`test/dollyfile-graph.test.mjs`); mojo-terminal, cyndi and pi-pane still take Ghostty's VT
library (`libghostty-vt.a`) from ghostty-build, a real input of theirs. Building: `default` with
the terminal beside it (work/evidence-2026-12-16/terminal-at-open-build.log), then the browser
checks below.

First check (17 December 09:50): `default` built with the terminal beside it (23 images, 48 min);
its image and system-tools' hold no terminal file; opened from its route in Chrome it boots, the
terminal draws, the shell runs and /usr/share/fonts and /etc/termcap are there (laid at open).
Found by it and fixed (c3c5afea2): a host module imports its own copy of page/images.mjs, so the
page gives display's Worker side the terminal's record in its configuration.

Browser tests on feature/terminal-at-open (17 December 09:27-09:44, work/seed-headers, each alone in
Chrome and Firefox, logs work/evidence-2026-12-16/tao-*): pass: core, display, display-cursor,
terminal, input-keys, session-offline, session-without-http, boundary, host-modules, docs, phone.
The first run found two things, fixed (8b94cf85f, c3c5afea2's follow-ups): tests that compile
against display's or input's header now install those clients (system no longer holds them), and a
site keeps the terminal for sessions opened offline (scripts/offline-files.mjs). default-browser
fails only on this tree's narrow catalog (its welcome text names python, not built here).
Left: npm-browser and the dolly-build path; the 10x series before the round.

The five programs that read the terminal's font "which every image has" (cher's text.c, cyndi,
slopyard, system-monitor, amy-gui) read it at run time, in a session with display@0, where the
laid terminal provides it; no build step reads it (measure 10).

Checks: after an edit to `host/display/display.h`, `npm run image -- IMAGE --plan` rebuilds nothing
for llvm-cc, mojo-compiler, python, rust-build, zig-build and cmake; targeted builds of
system-tools, system and default; terminal, display, core, host-modules, phone, a saved session
reopened, an npm sandbox, in both browsers.

## The options to weigh

- **A. Leaf terminals.** system-build, system-tools and every toolchain or library package declare
  `runtime@0` and what their steps run (threads, dso, http). An image a person opens installs
  `display` itself and declares display@0 and input@0. `system` either becomes that leaf (the
  terminal over system-tools) or loses its role to `default`.
- **B. A split base.** system-tools stays as it is for images people open; a new terminal-free base
  for everything that only builds. Smaller diff to recipes, two bases to keep alike.
- **C. A terminal that is no build input.** The terminal library arrives when an image is opened,
  through a package installed at start (amy, nena), and is in no image's closure. The largest
  change; it moves the terminal toward the Mojo terminal (`tasks/20261215-132930-mojo-terminal`),
  which is a program, not a resident plugin.
For each: recipes changed, images whose bytes change, the tests' expectations, and what a user sees
when opening a toolchain image (`/llvm-cc/` today opens a shell).

## Risks to settle with evidence

- Builds that assume a terminal's files in their base: termcap users (8 recipes name it), configure
  scripts that probe a terminal, fonts.
- Images that are both a toolchain and something people open (python, mojo, rust, go): they need a
  leaf of their own or an `ENTRY` rule.
- `REQUIRES HOST` and the installer rule: removing a declaration from a package must not leave an
  installer declaring a module nothing in it uses, and a program that records `display@0` must still
  be refused where the session lacks it.
- threads, dso and stack are the compiler's own (`cc -pthread`, `-rdynamic`, `stack-wrap`): decide
  what stays a process contract in the build ID and why (rule 6), and whether threads@0's and dso@0's
  clients stay in the seed.
- The fixed point: system-build changes, so every compiler is rebuilt and the seed's compiler and
  kernel are pinned again (`scripts/round.sh`, the `compiler` stage if the libc tree changes).
- Saved sessions and published versions are not affected (a session names its image's build), but
  the npm sandboxes' module lists are (`config/npm-images.txt`, `scripts/package-npm.mjs:158-161`).
- The terminal fields in the kernel's module struct: generic hooks or a "terminal" role the table
  names; in the same round or after it (kernel only, no image).

## The deliverable

In this task: the measured tables, the chosen option with its reasons, the list of recipe and test
changes, and the rules for 100 modules made final in the umbrella (rule 5's exact line for a
terminal, rule 6's list). Then implementation tasks small enough to verify one by one with targeted
builds (AGENTS.md: the round confirms, it does not search), batched into ONE core round together with
`seed-module-headers` and whatever else waits for a round. It rebuilds everything once.

## Done when

The tables are here; the option is chosen and written into the umbrella's rules; the implementation
tasks exist with their targeted checks; and, after the round, an edit to `host/display/display.h`,
`host/input/input.h` or `host/aretha/aretha.h` makes `npm run image -- IMAGE --plan` rebuild nothing
for llvm-cc, mojo-compiler, python, rust-build, zig-build and cmake.

## Closed (18 December 2026, 18:59)

Not done: the investigation's findings are written above; its changes ride with seed-module-headers and tina-library in the next core round.

## npm and dolly-build in the batch's round (19 December, 21:58)

"Left: npm-browser and the dolly-build path" (above) failed in round/20's 10x and is fixed on
fix/round20-pass2, merged into round/20; npm-browser passes in both browsers (21:57):
- display's module imported the page's catalog and snapshot code (page/images.mjs,
  packaged-snapshot.mjs, snapshot-records.mjs, host/runtime/abi.mjs), so npm could not package it
  alone. The runtime Worker gives modules `packageFiles(name, record)` and the page `imageDefinition`
  (2116459d9); the Worker's catalog gains the terminal's record beside the route's (ae1ce458b).
- config/npm-images.txt lists libdolly-http before curl (seed-module-headers' package).
- dolly-build init: a project declares display@0 with input@0 (Pi's packages brought it while they
  installed the display package) and installs display's host package (3c2ed9bf4, fd9869b95).
- The terminal's packs: every package's directory lists the terminal and keeps its metadata, only
  its own package holds the packs, so init and add install the terminal's package where the project
  declares display@0, and the build takes the terminal from the directory holding its packs
  (6e73531dc, 20c1eb75f).
- terminal-ui's lease probe skips the SURFACE a lease now begins with (input-surface-at-lease).
