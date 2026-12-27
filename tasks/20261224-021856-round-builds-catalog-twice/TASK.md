# A round builds the whole catalog before it learns that its seeds were old, and then builds it all again

- STATUS: OPEN
- PRIORITY: 240
- TAGS: audit,build,iteration,bootstrap,release

## State
Found by reading, 24 December 2026, at main e65e5edec, with the logs of `work/night-1201/build`. Nothing is changed.

## The finding
`scripts/round.sh` runs `seed`, `images`, `compiler` in that order (line 28). `images` builds every image.
Only then does `compiler` (`stage_compiler`, lines 72-86) take the C compiler, the kernel, the Rust and the
Go seeds out of the images just built and pin them. If one differs it commits "Seeds: pinned as the round
built them; not yet a fixed point" and fails with "the seeds changed, a round on them is next". A new
compiler changes the image build ID, a new kernel the runtime build ID, and both make every image stale
(`scripts/build-system-snapshot.mjs`, `inspectSnapshot`). So the whole first catalog is thrown away.

What it cost, from the logs (a stale count is the plan's lines with that reason):

| Seeds changed | The next images stage | Finished |
| --- | --- | --- |
| 2ed30d970, 17 December 04:34 (compiler, Rust) | 356 images stale, "seed or image ABI changed" | 11:27, near 7 hours |
| 93740278c, 20 December 21:30 (compiler) | 370 images stale | 03:52, over 6 hours |

67a1553af (20 December 01:33, the kernel) came before ae05d6f53; since that commit a kernel change alone
does the same. On 21-22 December somebody built the kernel image and pinned it by hand first
(`verify-kernel-image.log`), and the round then rebuilt 365 images once, not twice. That is the order the
script lacks.

What the seeds are made of is small. The closure of `kernel`, `llvm-cc`, `rust-build`, `cargo` and `go` is
39 of 379 images, and their last build times add up to 3.8 hours of the catalog's 26.5 (one job; a round runs
several side by side). The kernel alone needs `system-build` and an image that builds in 8 seconds.

Not the same as the settled rule that a core change rebuilds every image: it does, but once is enough.

## Ways to reconcile
Recommended: a stage between `seed` and `images` that builds only those five images, pins the seeds, runs
`build:runtime` again and repeats until the pins hold, then lets `images` build the catalog once. The
`compiler` stage stays where it is as the check. Touches `scripts/round.sh` and the paragraph on it in
`docs/development.md`. Rebuilds nothing by itself.

Others:
- The kernel only, in the `seed` stage: a few lines, and it saves the round for every kernel change.
- Leave it, and write the by-hand order in `docs/development.md`.

Not proven: that the C compiler reaches its fixed point in one pass of the small closure as it does in one
round. Nothing in the pins suggests otherwise, since all of its inputs are in the closure.

## Done when
A round after a change to `kernel/` or `programs/compiler.cpp` has one images stage that builds the catalog,
and its `compiler` stage finds the seeds unchanged.

## State (25 December 2026, branch round/unlock)
`scripts/round.sh kernel` builds the kernel, pins it, rebuilds the runtime on it and repeats until the pin
holds; `images` then builds the catalog once. `compiler` does the same for the compilers, for a release only.
Tried with round/core's kernel (a07e31ea1): the first pass took 6.3 minutes at a load of 40 and pinned a new kernel.
Open: that the second pass holds, and a whole round after it. The compiler stage has not been run.

## State (25 December 2026, 23:47): Rust's seed is not a fixed point on round/unlock
Pinned out of round/unlock's own images in a copy (nothing committed): `demos/rust/pin-seed.mjs` gives 33f605ed…,
the pin is e4b638d0…. Two of its 393 files differ, `rustc-real` and `cargo`, each about 1,000 bytes longer; both
link the libc that changed on this branch. So `scripts/round.sh compiler` changes the pins, `round.sh verdict` does
not pass, and `scripts/release-checklist.sh` stops at its first step. The C compiler (llvm-cc) and Go are not
built yet and not compared; both link the same libc.

What a fixed point costs from here, reckoned from the build times in all round logs on this PC (`scratch-R4/fixed-point-cost.mjs`,
a simulation with four images at once, not a run; padu has no time and Lean's four images are left out):

| Step | Images | On a quiet PC (each image's shortest time) | At today's load (newest time) |
| --- | --- | --- | --- |
| Pin the new seeds out of tonight's images | none | minutes | minutes |
| Build the seeds' own images on them: kernel, llvm-cc, rust-build, cargo, go and what they stand on | 39 | 2 h 00 | 5 h 40 |
| If those seeds come out different once more: the same step again | 39 | 2 h 00 | 5 h 40 |
| The whole catalog, those 39 in it | 358 | 5 h 00 | 11 h 45 |

So 5 hours of building if the seeds hold at the first try, 7 if they do not, and the full pass of tests after it. If only
Rust's seed had changed, the images over Rust would be enough; the C compiler decides that.

26 December 2026, 04:37: the C compiler is not a fixed point either. Of its seed's 300 files (c712635d) two differ from
what llvm-cc's image holds: `compiler` (96,042,274 bytes, now 96,043,112) and `bootstrap` (84,721, now 87,311). The 298
resource headers are the same. So the whole table applies, not only the images over Rust.

26 December 2026, 05:14: Go's seed would change too, in its build IDs only. Of its seed's 22 files (ee1c9071) the ten
programs differ, 20 to 120 bytes each at the same length, and the ones looked at (gofmt, compile, link) differ only in the
ID that Go writes into a binary: its last part, and in link also the first two, a digest of the tools it was built with.
The code is the same byte for byte, so Go alone would settle with one more build of `go`.

## Decided by the owner, 26 December 2026, 08:41

"Yes rebuild the compilers." For 0.1.12, whose compilers are not a fixed point (Rust's and Cargo's differ in 2 of 393 files, the C compiler's in 2
of 300, Go's in 10 of 22). Done in the order recommended here: the closure of the five seed images first, pinned until the pins hold, then the catalog
once. The full pass of the tests comes after it. The stage itself goes into `scripts/round.sh` if the order holds by hand.
