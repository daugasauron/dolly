# whitney as a package: libwhitney.a and whitney.h for any program, the clipboard in it, and proof it lives in a threaded program

- STATUS: CLOSED
- PRIORITY: 652
- TAGS: whitney,tina,ladybird,mojo

## State (17 December 2026, 13:00)

Steps 1 and 2 done on feature/cher-day (laneb-win 986f6fe77, 3aeaf6909, df30e2a9c):
- `demos/whitney/Dollyfile-whitney`: PACKAGE whitney, libwhitney.a (abi.mojo's object and
  glyphs.o) and whitney.h, `EXPORTS LIB whitney` and `EXPORTS HEADER whitney`; its sources' tar
  (`dist/static/whitney/source.tar`: whitney's, aretha's and tina's) in prepare-sources.sh and
  upstreams.json. A program's recipe USEs it and max; what it links (`-lwhitney -lmojo-rt
  -lmojo-gpu -lm`) is in whitney.h's head comment and the README (no recipe carries link lines).
  imgui-whitney USEs it, its tar only ImGui's backend and example, `REQUIRES LIB whitney`,
  `mojo-rt`, `mojo-gpu`. Built: the whitney snapshot 725 KB, imgui-whitney and cher on it.
- The clipboard: `whitney_clip_read(char *, size_t)` (its length, not terminated; -1 with errno)
  and `whitney_clip_write(const char *, size_t)` (0 or -1 with errno), as tina.h's answer; test/c-window.c
  writes its text and reads it back before its window; c-window-browser passes in both browsers.
- Step 3 waits for feature/tina-library to be in this tree (the next round).

## State before (17 December 2026, 11:27)

P7 answered (step 4): yes. demos/whitney/test/threaded.cpp (feature/cher-day), built in a session
with Ladybird's flags (`c++ -std=c++23 -pthread -fno-exceptions -O2 ... -L. -lwhitney -lmojo-rt
-lmojo-gpu -lm`, libwhitney.a from abi.mojo and glyphs.c as c-window-browser builds it) in a
workbench with threads@0, run under solo (threaded-run.mjs beside this file, run from the tree's
build/): it links and runs, 600 frames each, the other thread painting meanwhile:
Chrome GPU path 885 paints, Chrome CPU path 603, Firefox GPU 670, Firefox CPU 604 (STATUS 0 in all
four; Xvfb :160, 11:13-11:27). So Mojo's object lives in a threaded program; step 5 is not needed.
Left: steps 1-3 (the package, the clip functions, whitney.h's comment).

Was: not started. Step 2 of `work/fable-cher-plan/PLAN.md`; under
`tasks/20261216-122005-ladybird-on-whitney`. Only `demos/whitney` and `demos/tina`; builds two
small packages, no Ladybird.

## Why

The owner, 17 December: "The next step is to get ladybird running on whitney on workspace 2", and
"programs don't need to know anything about aretha.. they only need whitney".

- `libwhitney.a` is not a package: `demos/whitney/Dollyfile-imgui-whitney` builds it for itself
  (`mojo build --emit object ... abi.mojo`, `ar rcs libwhitney.a whitney.o glyphs.o`) and throws
  it away. Ladybird's recipe cannot `USE` it.
- A frontend that needs only whitney needs the clipboard from whitney: today it is tina's
  (`demos/tina/tina/clip.mojo`; `tina.h` on the round's branch).
- **Unknown, and it could change the design (PLAN P7):** Ladybird is linked `-pthread`, its
  helpers (WebContent, RequestServer, ImageDecoder, WebWorker, Compositor) threads of one process
  (`demos/ladybird/README.md`, threads@0, dso@0). libwhitney.a is a Mojo object with Mojo's
  runtime (`-lmojo-rt -lmojo-gpu`), whose runtime is one thread (`demos/mojo/target/README.md`).
  Whether such an object links into a threaded program (the linker checks every object's
  features for a shared memory) and runs there (its allocator, its thread-local state, libmojo-
  gpu's statics, all called from the one thread that owns the window) is not known. A 30-line
  program answers in minutes; Ladybird's build would answer in 47.

## Steps

1. `demos/whitney/Dollyfile-whitney`: `PACKAGE whitney`, from the lines of
   `Dollyfile-imgui-whitney` that make `libwhitney.a`; `EXPORTS LIB whitney /usr/lib/libwhitney.a`
   and `EXPORTS HEADER whitney /usr/include/whitney.h` (the forms of `demos/sdl2/Dollyfile-imgui`).
   What a program must link beside it (`-lmojo-rt -lmojo-gpu -lm`, later `-ltina`) is written once,
   in `whitney.h`'s head comment; if recipes have a way to carry link lines (a `.pc` file, as
   sdl2.pc's `Libs.private`), use it so that no user repeats them.
   `Dollyfile-imgui-whitney` then `USE`s the package and loses those lines; its sources' tar
   (`demos/whitney/prepare-sources.sh`, `upstreams.json`) is split the same way.
2. The clipboard: `whitney_clip_read(char *text, size_t capacity)` and
   `whitney_clip_write(const char *text, size_t length)` in `whitney.h` and `abi.mojo`, over
   tina's (`tina.clip`); the same answers as `tina_clip_read` and `tina_clip_write`
   (`tasks/20261216-125756-tina-h`). Nothing else is added to whitney.h here.
3. With feature/tina-library (queued for the next round) whitney's window is tina's compiled
   client and the program links `-ltina`, which carries aretha@0's record. Until that branch is
   in the tree this work runs on, whitney keeps Mojo's tina as today and no record is carried
   (as imgui-whitney today). Write in `whitney.h`'s comment only what is true in the tree; the
   switch is tina-library's step 3, not this task's.
4. The threaded program, `demos/whitney/test/threaded.cpp`, built in a session as
   `test/c-window-browser.mjs` builds c-window, with Ladybird's flags (`-pthread`, C++23,
   `-fno-exceptions`, and the link options of `demos/ladybird/CMakeLists.txt`): it starts a
   thread that allocates, takes a mutex and writes a pipe in a loop; the main thread opens a
   whitney window, polls `whitney_fd` and the pipe together, and each FRAME draws a fill, a text
   and an image whose rows the other thread filled. It ends on a key and prints its frames.
   Run under solo on the GPU path and on the CPU path (no adapter).
5. If it does not link or does not run: write here exactly what fails (the linker's line, the
   trap's function from the symbol map). Then, in order: (a) what cc and `mojo build` must pass
   for a threaded program (a flag in the package's build, no source change); (b) Mojo's runtime
   fixed where it assumes one thread at start-up; (c) only if neither holds within the day:
   Ladybird's frontend draws through a C side of whitney (the window from tina's C client, one
   blit and text from `glyphs.c`) until Mojo can, and that is written into
   `tasks/20261216-122005-ladybird-on-whitney` as the one deviation, with the owner told.

## Verify

- `imgui-whitney` built from the package: `demos/whitney/test/imgui-browser.mjs` and
  `c-window-browser.mjs` pass in Firefox and Chrome (10 of 10 alone before any round).
- The threaded program: 600 frames on each path in each browser, no trap, its other thread's
  count rising throughout; its Wasm's requirements (`executableHostRequirements`,
  `host/requirements.mjs`) name threads@0 and gpu@0.
- The clipboard: a line written with `whitney_clip_write` read back by `whitney_clip_read` and by
  `cat /dev/clip`.
- The harness's ImGui drag on the image built from the package: N1 to N3 not different from
  before (the same code, packaged).

## Done when

The package exists and imgui-whitney uses it; the threaded program runs on both paths in both
browsers, or step 5's finding and choice are written here; the clip functions are in whitney.h.

## Closed (18 December 2026, 18:59)

Not done: whitney is compiled from its sources into each program (cher's, adele's, enya's, the terminal's); a package waits until a program outside demos needs it.
