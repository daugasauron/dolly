# A round rebuilds only what changed: image inputs as precise as what each build reads, and early cutoff on identical outputs

- STATUS: OPEN
- PRIORITY: 310
- TAGS: build,iteration,images,performance,0.1.11

## State (10 December 2026)

Open. Lane A works on it from 17:40 on 10 December, while round 11b runs.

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
