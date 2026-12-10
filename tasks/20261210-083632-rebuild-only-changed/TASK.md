# A round rebuilds only what changed: image inputs as precise as what each build reads, and early cutoff on identical outputs

- STATUS: OPEN
- PRIORITY: 310
- TAGS: build,iteration,images,performance,0.1.11

## State (10 December 2026, 18:15)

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
- **The scheduler, yes**, once CPU over all of 11b's images stage is measured.
- **The VM takes no round images.**

Left:
- the CPU measurement (a read-only sampler on 11b's unit), then the scheduler's commit with its
  replay estimate;
- the full 11a/11b comparison when 11b's images stage passes.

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

11b rebuilt all 340 images ("seed or image ABI changed"). Its seed differs from 11a's in two ways:
the seed compiler 11a built (pin 9e34fdb38), and 17ffef013's engine. So far, 59 images with
unchanged recipes have been compared (work/evidence-2026-12-10/11a-snapshot-json-newera against
work/night-1201/dist, by `compare.py` and `diffpacks.mjs` in work/evidence-2026-12-10/lanea/):
- 49 are byte-identical: every package.
- 10 differ: toolchains (`system-build`, `system-tools`, `system`, `zig-build`, `go-build`,
  `go-sdk`, `rust-sdk`, `ghostty-build`) and the `cc` and `dollyfile` packages.
- File by file, they differ in two files only: `/bin/dollyfile` (140588 to 140104 bytes) and
  `/usr/libexec/dolly/process-bin/compiler` (+32 bytes). libc, libc++, Slop and every command are
  identical.

So 11b spends its 6.6 h reproducing identical package bytes. Under an honest identity it cannot
skip them: every build executes the two files that changed. The full count follows when 11b's
images stage passes.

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
- **Scheduler, not yet committed.** A build starts only when the memory the running builds peaked
  at last time, its own added, fits in 85% of the unit's memory. The order is the longest chain
  in last build seconds, not in images. Each image log's last line now records its seconds.
  - `scripts/image-schedule.mjs` holds the loop; `test/image-schedule.test.mjs` tests it.
  - Replayed with that code on 11a's times and peaks, in a 34 GiB budget:

    | Jobs | Hours |
    | ---: | ---: |
    | 4 | 6.47 |
    | 5 | 5.23 |
    | 6 | 4.54 |

    These hold only if builds keep their times. 11a itself took 6.6 h at four jobs, and
    the critical path is 3.0 h (Lean).
  - 11a's peaks: median 1.5 GiB, p90 3.5 GiB, codex 18.1 GiB.
  - CPU at four jobs: about 9-10 of 16 threads busy over 11b's first 16 minutes. The full stage
    is being sampled.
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
