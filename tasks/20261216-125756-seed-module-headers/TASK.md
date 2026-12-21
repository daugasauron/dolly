# Every module's header is in the seed (libc/prepare.sh:47): the seed keeps only what it compiles against

- STATUS: CLOSED
- PRIORITY: 560
- TAGS: core,seed,host-modules,build

## The batch branch (18 December 2026, 21:59)

batch/20 (work/seed-headers, 2b5848208, git only): feature/terminal-at-open (which holds this branch
with steps 4 and 5, eeec684d9), feature/tina-library (e41d8c4bd) and fix/cmake-pthread merged; the
recipe conflicts resolved as tina-library's lines without `INSTALL /Dollyfile-display`; lint, the
recipe graph, host-module and tina tests pass. After tonight's round: main merged in, then the
checks before its round (build:runtime twice and the byte-identical images; tina's programs and
their records; the terminal at open; curl, git-http, enet, janis, python, codex; cmake-pthread's
eight packages), then the round.

## Steps 4 and 5 (18 December 2026, 21:55)

On fix/seed-module-headers (82472fe75), unbuilt: http@0's manifest names `libdolly-http` (gpu's
recipe: http.h, http-abi.h, client.c); curl INSTALLs it, so what links libcurl has it (git-http,
python, the tests' workbench); enet, janis and codex, which call the client themselves, USE it. No
seed source includes http.h. dso@0 stays the compiler's: its loader is what `cc -rdynamic` exports
(rdynamic.exports names its allocator), so its header and client stay in the seed, the one module's
that do; host/README.md says so. README lists the package and the site publishes it. lint, the
recipe graph and host-module tests pass. Its check: the next seed, then curl, git-http, enet, janis,
python and codex built and their tests (network-browser, the Rust tokio test, Python's and Codex's).

## Next batch (18 December 2026, 21:18)

Not in the core round of 18 December (started 21:16 on main 033a15ef1): fix/seed-module-headers was
not merged with main since 17 December, and tonight's aretha.h change (MOTION and CAPTURE, the
evening round) changes the digest its step 3 generates (aretha-abi.h). It leads the next batch, with
tina-library, terminal-at-open (feature/terminal-at-open, work/seed-headers: its state in
tasks/20261216-125756-module-free-bases) and cmake-pthread: merge main into it, then its "Check before the
round" again (build:runtime twice, the byte-identical images, the seed test), then step 4 and 5.

Merged ahead (21:22), git only, nothing built: main into fix/seed-module-headers (93803eb15, work/
seed-module-headers; aretha-abi.h regenerated for tonight's aretha.h: digest f6b3189b, abi.mjs gains
MOTION and CAPTURE; pins 1970e95b3), and that into feature/terminal-at-open (1f5508406, work/
seed-headers: main's recipes, each image's `INSTALL /Dollyfile-display` dropped as the branch drops
it, cher-cpu's too; the import line of build-system-snapshot.mjs combined; dollyfile-graph,
host-modules and tina tests pass). tina-library's port is its task's (not merged: it needs this seed).

## State (17 December 2026, 05:22)

Steps 1 and 2 done on fix/seed-module-headers (off round/seed-10 at 7980383f4), checked as "Check
before the round" asks, in work/seed-headers (evidence-2026-12-16/seed-headers-build.log):
- The set, read from the sources: the libc port, mimalloc and the clients the seed builds
  (libc/runtime.c, http's and dso's clients and ffi.c, threads@0's) include, with what those
  headers include, 14 `<dolly/…>` headers: build/seed-include's less image-abi.h, plus threads.h and
  threads-abi.h. libc/prepare.sh copies build/seed-include's (13) and threads@0's two.
- `build:runtime`: image inputs b75c8f5d (round 16) → e8ee7749, once; the seed holds 15 headers
  under /usr/src/libc/dolly-include/dolly/ (was 40). host/display/display.h touched: image inputs
  still e8ee7749.
- Built on the new seed: system-build, make, zlib, curl, cc, git-http, each BYTE-IDENTICAL to the
  round's build of it on the 40-header seed: the dropped headers were never compiled against.
- The seed test (test/dolly.artifacts.mjs) asserts that the libc's tree holds a module's header only
  if the module has no package, threads@0's aside: it fails on round 16's seed (display.h) and
  passes on this one.
Step 3 done too (the commit after): host/aretha/module.json's `headers` are aretha.h and the generated
aretha-abi.h (DOLLY_ARETHA_ABI_DIGEST, aretha.h's sha256), libdolly-aretha takes both, `tools` is
gone; build:runtime's image inputs stay e8ee7749; host-modules, the seed test and the graph tests
pass; test:source 487/488 (the one, dolly-docs' docs/kernel.md pin, is round/seed-10's own after
the aretha merge and goes with its images stage). Left: step 4 (http's package; dso's decision),
step 5's sentences, and aretha's program record (aretha-header's last section); then the next core
round.

## State (16 December 2026, 22:03)

Found on 16 December while planning `tasks/20261216-124202-modular-host-modules`; not started. It
changes the seed, so it rebuilds every image: it waits for the core round that
`tasks/20261216-125756-module-free-bases` prepares, and is verified before it with targeted builds.

## The defect

A manifest's `package` is meant to keep a module's header out of the seed (`host/README.md`:
"which `scripts/build.sh` then leaves out of the seed"). It keeps it out of `/usr/include/dolly`
only (`scripts/build.sh:45-53`). `libc/prepare.sh:47` runs
`cp build/include/dolly/*.h "${tree}/dolly-include/dolly/"`, and the whole tree is the seed's
`/usr/src/libc` (`scripts/build.sh:131`).

Evidence (work/night-1201, round/seed-10 at b824d9292):
`strings -n 20 dist/dolly.data | grep -c 'dolly-include/dolly/'` prints 40: `display.h`, `input.h`,
`gpu.h`, `audio.h`, `touch.h`, `clipboard.h` and the rest, each with its `-abi.h`.
`ls build/seed-include/dolly` has 13, the set the manifests intend.

So an edit to any module's header changes the image inputs and rebuilds all 358 images, and a new
module whose manifest lists a header does the same. `test/dolly.artifacts.mjs:124-135` checks
`/usr/include/dolly` and `build.list` and does not see this.

## Steps (for the round)

1. `libc/prepare.sh:44-47`: the tree's `dolly-include` takes what the seed compiles against, no
   more: the headers the libc port includes (`-I$(DOLLY_INCLUDE)`, `libc/config.mak:26`) and those
   of the clients it builds (`:48-56`: the unpackaged modules' and threads@0's). Find the set by
   building with only `build/seed-include/dolly` plus `threads.h` and `threads-abi.h` and adding
   what the compile misses.
2. `test/dolly.artifacts.mjs`: the seed test also asserts that no file under
   `/usr/src/libc/dolly-include/dolly/` belongs to a packaged module whose client the seed does not
   build. The missing test is how this stayed unseen.
3. `host/aretha/module.json`: `aretha.h` moves from `tools` to `headers`
   (`tasks/20261216-125756-aretha-header` put it in `tools` to stay out of the seed); the kernel
   side may then include `<dolly/aretha.h>`.
4. http@0 and dso@0, the two modules whose headers and clients the seed holds without a package
   (`host/README.md`, its last paragraph):
   - http: a package `libdolly-http` with `http.h`, `http-abi.h` and the client; `curl`
     (`host/http/libcurl.c`) and `git-http` `USE` it. Then http@0's header changes rebuild curl and
     what links libcurl, not everything.
   - dso: its client is what `cc -rdynamic` links and its allocator is in `rdynamic.exports`, so the
     compiler's driver names it. Decide with the investigation (rule 6 of the umbrella): either it
     stays the compiler's and is said to be so, or the driver takes it from a package as it takes
     `libdolly-NAME.a` archives from `/usr/lib/dolly/process`.
   - runtime's stay: they are the process contract's.
5. `host/README.md` and `docs/host-modules.md`: the sentences about what the seed holds.

## Check before the round

In a scratch tree: `npm run build:runtime` (the image inputs change, once), then
`strings -n 20 dist/dolly.data | grep 'dolly-include/dolly/'` lists only the intended set;
`npm run test:artifacts`; `DOLLY_BUILD_IMAGES=system-build,cc,curl,git-http npm run image` builds; a
second `build:runtime` after touching `host/display/display.h` prints the same image inputs.

## Done when

After the round: an edit to a packaged module's header leaves `build:runtime`'s image inputs
unchanged; the test of step 2 passes; aretha's header is in `headers`; http has its package and dso
has its decision written in the umbrella.

## The batch's round (19 December, 12:30)

batch/20 (e78644765) has main merged in (round 19, passed on a57c5a262; cher's pacing) and two more:
fix/input-surface-at-lease (input@0's SURFACE as a program takes the lease: pointer-browser 10 of 10
both browsers) and feature/cher-phone-full (cher-touch 10 of 10 with it). Main's merge conflicted in
16 recipes: 12 pins alone, 4 the display package main installs and the batch drops; the batch's
side. Its round runs in night-1201 on round/20: first the seed and every image
(work/night-2026-12-09/round20-build.sh, from 12:30), then the checks of "Check before the round"
and of each branch on those images (the header set, build:runtime twice, tina's programs and their
records, the terminal at open, curl, git-http, enet, janis, python and codex, cmake-pthread's eight
packages), then compiler to gpu.

Check 1 on round/20's seed (19 December, 12:54): `strings -n 20 dist/dolly.data` names 13
`<dolly/…>` headers: dso-abi.h, dso.h, host-abi.h, host.h, image-abi.h, process.h, pty-abi.h, pty.h,
runtime.h, sockets-abi.h, sockets.h, threads-abi.h, threads.h. The 15 of 17 December less http's two
(now libdolly-http); no display, input, gpu, http or aretha header. The images stage runs (from
12:41); then build:runtime twice with display.h touched, the plans, and the batch's changed tests
10x (work/night-2026-12-09/fix-10x-f.sh) before compiler to gpu.

The round's second pass (19 December, 18:12): janis-install and slopyard-game failed to link,
undefined dolly_http_start, poll and cancel from libdolly-js (Janis's quickjs-main.o): step 4 gave
libdolly-http to curl, enet, janis and codex, but the programs that link libdolly-js call the client
too. They USE libdolly-http on fix/round20-pass2 (c01bc9aac), for a third pass after this one ends
(Ladybird, GTK, Qt and Blender's deps are building in it). The other callers of the client have it:
codex (USE), CPython's cpython-http.c (through curl, built in the first pass), the Rust tokio
fixture (a test session's workbench has curl).
Then donna (18:47): Donna's Rust calls the client (its src/http/dolly.rs, outside this repository, so
the search of this one missed it); and default-browser's composed-toolchain case compiles against
<dolly/http.h> in an image of core, display and cc. Both take libdolly-http (8780d066f), which
declares no host module, so that case's image still declares no http@0. The other test sessions that
compile against http.h install curl (the workbench, git-http), which installs the package.
Then typescript and vendor-crates (19:24): tsc and vendor-crates link libdolly-js as well (as pi and a
game's agent do, Dollyfile-janis's comment). So janis INSTALLs libdolly-http (c6eba9756), as curl
does for what links libcurl, and the two per-program USE lines go.

Checks on round/20 after its images (19 December, 20:16): `npm run build:runtime` prints image inputs
6b12e6c0 before an edit to host/display/display.h, with it, and after it is undone (check 2). The
closures of llvm-cc, mojo-compiler, python, rust-build, zig-build and cmake (FROM, USE, INSTALL and
COPY, read from the recipes) hold no display package and no SOURCE of a display header, so such an
edit rebuilds none of them (module-free-bases' check). Seed and images passed on aa4a6895c (fourth
pass, 20:15); the batch's changed tests 10x next (fix-10x-f.sh), then compiler to gpu.

Round 20 passed with this (caac40a82, merged into main 4465d97a3, 20 December 12:54): the seed's 13
headers, libdolly-http and its users. Left of the done-when: dso's decision (step 4) written in the
umbrella, and step 5's sentences in host/README.md and docs/host-modules.md.

## Closed (21 December 2026, 14:10)

Every point of the done-when holds in main (d60369363 and after): round 20 passed with the seed's
13 headers and libdolly-http (caac40a82), and round 21 since; aretha.h and aretha-abi.h are in
host/aretha/module.json's `headers`; http@0's package is libdolly-http (curl and git-http use it);
dso@0 has its decision in the umbrella (tasks/20261216-124202-modular-host-modules: it stays the
compiler's, a process contract by rule 6). Step 5's sentences are host/README.md's paragraph on what
the seed holds (written in round 20's batch); docs/host-modules.md says nothing of the seed, so
nothing there contradicts it, and repeating it would only change the dolly-docs image.
