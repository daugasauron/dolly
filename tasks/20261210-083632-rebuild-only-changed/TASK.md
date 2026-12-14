# A round rebuilds only what changed: image inputs as precise as what each build reads, and early cutoff on identical outputs

- STATUS: CLOSED
- PRIORITY: 310
- TAGS: build,iteration,images,performance,0.1.11

## Closed, 15 December 2026

Done as far as it is wanted: the memory-gated scheduler, the 11a/11b measurement and "What rebuilds
an image" are merged (6198f842f). That a core change rebuilds every image is by design (the owner);
the comparison of a round at five jobs with 11b's 424 min was not recorded and nobody works on it.
Fewer core changes are task core-change-reflection.

## State (11 December 2026, 00:55)

Open. Lane A works on it on feature/rebuild-only-changed (work/lanea-ident), while round 11b runs.

The owner's direction (10 December, AGENTS.md 447568e52): that a core change rebuilds every image is
by design, and it stays. The cause to fix is interfaces that are not generic enough, so that apps
need core changes. This task therefore keeps:
- throughput: a memory-aware scheduler at six jobs, no design change;
- the 11a/11b measurement;
- docs/development.md's "What rebuilds an image", which describes and changes nothing.

The done-when's first point, that a core change rebuilds only the images that read it, no longer
applies.

Decisions, through the coordinator:
- **A, no:** the image build ID stays as it is (seed and contracts).
- **B, held:** the seed would hold only the headers its compiles include. It treats the cost, not
  the cause. It is kept unmerged on its own branch, hold/seed-module-headers (7c6b23789), and its
  proof builds are not run.
- **The scheduler, yes**, after the CPU measurement. It is committed on the branch; the measurement
  and replay are below.
- **The VM takes no round images.**

Round 11b's images stage passed at 00:34 on 11 December (424 min), and both are now measured:
- 293 images with unchanged recipes. 230 are byte-identical. 29 differ only by holding the
  changed engine and compiler. 34 differ by build-time stamps, a reproducibility finding below.
- CPU: 11.3 of 16 threads busy at four jobs.

Left: the next round runs at `DOLLY_IMAGE_JOBS=5` with the scheduler, and its images stage is
measured against 11b's 424 min. The 34 images that are not reproducible across days are task reproducible-images.

## What an image's identity is, and why a core change reaches all of them

An image is reused (`scripts/build-system-snapshot.mjs`, `inspectSnapshot`) while its metadata matches:
- the image build ID (`scripts/write-build-id.mjs`): SHA-256 over `dist/dolly.data` (the whole seed:
  the compiler, the bootstrap, the libc's source, the module headers, `programs/dollyfile.c`), the
  process-side contracts (process, process-gate, threads, dso, stack), the kernel plugin's and
  the image contract;
- every recipe of its closure by SHA-256: each recipe pins its SOURCE files and the recipes it
  imports;
- its host requirements;
- its inputs: each image it reads (FROM, INSTALL, USE, COPY), by recipe and output snapshot SHA-256.

The kernel, the page and the host modules' JavaScript are not in it.

Why one core file reaches every image:
1. **The image build ID is in every image.** Only 31 images read the seed: `system-build` and 30
   COPY/INSTALL-only root builds, 16 min of 25.8 h. The other 309 reach it only through
   `system-build`'s output, whose digest is already among their inputs.
2. **302 of 340 images descend from `system-build` by FROM: 25.4 of 25.8 h.** Every build runs its
   base's `/bin/dollyfile` and `/bin/slop`; most run `cc`. A change to anything in `system-build`'s
   output (the engine, Slop, the commands, `cc`, the compiler, libc) reaches them honestly. No
   identity can skip a build that executes the changed file.
3. **Every snapshot keeps every recipe of its closure** (`/etc/dolly/recipes/`, `recipes.lock`). A
   recipe change below an image always changes its bytes. Early cutoff on identical bytes can
   only fire for changes outside recipes, which (1) now prevents.
4. **The seed holds every module's header** (`libc/prepare.sh` copies them into
   `/usr/src/libc/dolly-include`), though its compiles include only those of dso, http, pty,
   sockets, runtime, host, process and threads. So `packages.h` (2cf9fb23f), and before it
   `input-abi.h`, rebuilt everything.

Since 20 November, commits by seed-reaching class (`git log --no-merges`):
- libc: 42.
- Contract WATs: 17, most of them not process-side.
- Compiler driver and bootstrap: 14.
- Packaged module headers: 10 (B's class).
- Commands: 10.
- Seed-held module headers: 5.
- dollyfile.c: 3.
- slop.c: 3.

## Measured: round 11b against 11a

11b rebuilt all 340 images ("seed or image ABI changed"): 424 min, 27.7 h of build work (11a: 397
min, 336 images, 25.8 h). Its seed differs from 11a's in two files: the seed compiler 11a built
(pin 9e34fdb38, +32 bytes) and 17ffef013's engine, `/bin/dollyfile` (140588 to 140104 bytes).
libc, libc++, Slop and every command came out identical.

Compared image by image: 11a's snapshot records
against work/night-1201/dist at 00:34 on 11 December, by compare.py, diffpacks.mjs and
classify.py in work/evidence-2026-12-10/lanea/.
- 46 images' own recipes changed (2.5 h); 1 image is new.
- 293 have unchanged recipes:
  - **230 are byte-identical** (15.3 h of 11b's work).
  - **29 differ only in the two changed files** they hold (and cc's file list,
    `/etc/dolly/files/cc`): the toolchains, `cc` and `dollyfile`.
  - **34 differ in their own output, all but codex (two images, one binary) by a build-time stamp:**
    - 23 by libjpeg-turbo's build date: "version 3.2.0 (build 20261210)", which its CMake writes
      into libjpeg.a. These are libjpeg-turbo and every image that links it: the GTK apps,
      Ladybird, Blender, Xonotic, Pillow, Poppler, Emacs (GTK), OpenImageIO, gtk-build,
      ladybird-deps and xonotic-build.
    - `zip`, `unzip`, `geany`: `__DATE__`.
    - `wabt`: its manual pages' footer, the day mandoc formatted them.
    - `wordcraft-handbook`: the docx's created and modified times.
    - `qtbase`, `qt-check`: 3 bytes of libQt6Core.a, a time in seconds; the two builds' values
      differ by 69205 s.
    - `contourpy`: pip's random temporary directory in `_build_config.py`.
    - `zig-llvm`: Zig's cache manifests under `/home/dolly/.cache/zig`, kept in the image.
    - `codex`, `codex-agent`: 47 bytes, two strings in another order and an `.llvm.N` symbol
      suffix. Cause not found.

Modulo those stamps, 262 of the 293 reproduced their bytes. 11b's 7 h therefore produced the two
changed files and, everywhere else, the same images. Under an honest identity none could have been
skipped: every build runs both files.

The 34 also show that **an image built on another day is not byte-identical**. `npm run image --
IMAGE --reproducible` compares two builds of one day, so it cannot see this. Fixing them is per
recipe:
- `SOURCE_DATE_EPOCH`, which Clang's `__DATE__` and CMake's `TIMESTAMP` read;
- a fixed date for the manual pages and the docx;
- no random path, and no cache in the image.

## Design and decisions

- **A, not done:** the image build ID would cover the contracts only, and the seed's digest would
  become an input of the 31 root builds. The existing output-digest inputs would then give early
  cutoff for free.
  - After B, it would save only seed edits that leave `system-build`'s and the root images' bytes
    unchanged (comments).
  - 11a (Slop) and 11b (engine, compiler) would have rebuilt everything under it too.
  - It touches about 8 places and changes the meaning of an ID the page and its caches use.
- **Read tracing, not done:** an identity from the files each build actually opens. It would have
  saved nothing in 11a or 11b, since every build reads the engine and Slop and most read the
  compiler and libc. It would help only command-only changes, and it is a kernel change.
- **B, held on hold/seed-module-headers (7c6b23789):** `libc/prepare.sh` copies build.sh's
  seed-include and threads@0's two headers, not every module's.
  - Checked statically: every one of the 1448 compiles of 11b's `build.list` preprocesses with
    the reduced set in the pinned Emscripten clang for wasm64-unknown-dolly. Without
    `threads-abi.h`, four fail.
  - Seed files reach no image's output: no root image keeps `/usr/src/libc`.
  - Every core consumer of a packaged header gets it from its package:
    - `clip`, `transfer` and `amy`: USE the libdolly package, or REQUIRES HEADER;
    - `html` and `stack-wrap`: SOURCE the header;
    - the 12 `libdolly-*` packages.
  - Rebuilds once: every image, since `dolly.data` changes.
  - Saves after, for a packaged module's header change, the closure of the libdolly package alone,
    at four jobs:
    - `packages.h`: 10 images, about 3 min;
    - `gpu.h`: 41 images, about 1.5 h;
    - `display.h` and `input.h`: still 296 images, since the `system` toolchain installs
      libdolly-display and libdolly-input.
  - Its proof, should it ever be wanted: a slim tree at 11b's images commit with B, then
    `build:runtime` and these 19 images. All must match 11b's snapshot digests:
    - `system-build`, `dollyfile`;
    - the 12 `libdolly-*` packages;
    - `amy`, `clip`, `transfer`, `html`, `stack-wrap`;
    - also the root builds without inputs: `ps`, `dolly-docs`, `parakeet`, `amy-categories`,
      `xonotic-data`.
    About 6 min of build work.
- **Scheduler, on the branch.** A build starts only while the memory the running builds peaked
  at when they last ran, plus its own, fits in 85% of what the unit may hold. The order is the
  longest chain in last build seconds, not in images, and each image log's last line now records
  its seconds.
  - `scripts/image-schedule.mjs` holds the loop; `test/image-schedule.test.mjs` tests it.
  - The default stays at a quarter of the threads (4 on uber); a round sets `DOLLY_IMAGE_JOBS`.
  - Ordering by seconds instead of image count: replayed on 11a's times at four jobs, 6.47 h
    against 6.99 h.
  - **CPU measured over 11b's whole images stage**, from a read-only sampler on its cgroup every
    30 s (work/evidence-2026-12-10/lanea/sample.sh; 407 of its 424 min):
    - 11.3 of uber's 16 threads busy on average, with 4 builds running 340 min of it;
    - 2.8 threads a build;
    - 10 to 14 threads busy 75% of the time;
    - anonymous memory at most 26.4 GiB.

    uber is a Ryzen 7 9700X with 8 cores and 2 threads each, so its cores are already mostly busy
    at four builds.
  - Memory, round 11b's peaks per build: median 1.4 GiB, p90 3.4 GiB, codex 18.0 GiB. The memory
    gate keeps codex from sharing the machine with too much.
  - **Replay** with that scheduler code on 11b's times and peaks, in a 30 GiB budget (85% of the
    36 GiB available). The slowdown columns assume builds slow down as they share the CPU:

    | Jobs | Builds keep their times | 16 threads shared | Second thread of a core adds a quarter |
    | ---: | ---: | ---: | ---: |
    | 4 | 6.96 h | 6.96 h | 6.96 h |
    | 5 | 5.61 h | 5.61 h | 6.49 h (x1.16) |
    | 6 | 5.58 h | 5.81 h (x1.06) | 7.39 h (x1.32) |

    11b took 7.07 h at four jobs. Its critical path is 3.36 h, the Lean chain (lean-std 63 min,
    lean-meta 88 min). Which column holds is not measured. Five jobs gains in every column,
    from 0.6 to 1.5 h, while six can lose if the second threads add little. **Recommendation:**
    the next round at `DOLLY_IMAGE_JOBS=5`, its images stage compared with 11b's 424 min; six
    only if five shows CPU to spare.
- **VM, no round images:**
  - the critical path stays on uber;
  - a catalog is 19.9 GiB of packs, plus inputs, over about 10 MB/s Wi-Fi;
  - the unit is capped at 9 GiB, and its cores are 1.7 times slower.

  Keep it for source tests, test:artifacts and single-image builds.

## Why

The owner, 10 December: "How does a rebuild still take 8-9 hours??? thats crazy". Then: "It feels to
me that you do one or two small changes then spend 10 hours doing nothing.. I want A LOT OF PROGRESS
before warranting a rebuild, and I want confidence before doing it... Last release it feels like
you spend 3 days "rebuilding"".

Measured on round 11a (work/night-1201/build/round/images-11a.log):
- The images stage took 397 min: 336 images, 25.8 h of build work, four at a time
  (DOLLY_IMAGE_JOBS=4).
- The four slots stayed busy: it is bounded by the amount of work, not by one long chain.
- The largest images:

  | Image | Hours |
  | --- | ---: |
  | llvm22 | 1.76 |
  | lean-meta | 1.29 |
  | llvm-build | 1.22 |
  | blender | 1.08 |
  | mojo-llvm | 1.07 |
  | d8 | 0.97 |
  | lean-std | 0.92 |
  | ladybird | 0.85 |
  | gridcraft | 0.78 |
  | wordcraft | 0.76 |
  | zig-llvm-build | 0.76 |
  | emacs | 0.68 |
  | rust-llvm | 0.57 |
  | codex | 0.56 |
  | rust-build | 0.56 |

- Every image rebuilt because a core source changed: Slop and the commands in 11a; in 11b
  `host/packages/packages.h` (amy's progress) and `programs/dollyfile.c` (SOURCE written once).
  Such a change enters every image's inputs (the image build ID and the seed's), whether the image
  uses it or not. Most of those rebuilds very likely produce byte-identical outputs.

## Work

1. Measure what changes when a core file changes. Take two catalogs, 11a's and 11b's:
   - which outputs differ in bytes;
   - for each image, which of its inputs it actually read.
2. Design and implement one or both, whichever the measurement says pays:
   - **precise inputs:** an image's identity is the recipe plus the digests of what its build
     reads (its closure's outputs, its SOURCE rows, the tools it runs), not the whole seed or build
     ID;
   - **early cutoff:** when a rebuilt image's output is byte-identical to the last build's,
     dependents keep their identity and are not rebuilt (as Nix's content-addressed derivations and
     Bazel do).
   - Constraints:
     - reproducibility holds: two checkouts of one commit print the same inputs
       (memory: seed-reproducibility-check);
     - the round's verdict stays honest: a skipped build must be one whose result is provably the
       same;
     - every image still declares what it reads; nothing is guessed.
3. Measure the next round's images stage before and after on the same change, for example
   a packages.h edit.
4. Also measure, separately, whether DOLLY_IMAGE_JOBS can go above 4 on uber (16 threads, 40G
   unit cap): the memory peaks per slot.
5. The MacBook VM (work/vm/, 14 vCPU at about 1.7x slower, 11 GiB, Wi-Fi) takes source tests,
   artifacts and builds within 9 GiB. Say whether it can take a share of a round's images, and
   what that would need.

## Done when

- A change to one core file that only some images read rebuilds only those images, plus those
  whose inputs really changed. Measured on such a change: minutes or a few hours, not 6.6 h.
- The verdict and the reproducibility check still hold.
- docs/development.md says how image identity works.
