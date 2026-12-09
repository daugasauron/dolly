# PhotoCraft's image build hung with its browser idle (round 019s)

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: bug,photocraft,rust,build

Round 019s (the second pass of the seed round, integrate/0.1.9j f1d8302b6, new seeds with
crt1's `dolly_heap_break`) built every image but PhotoCraft by 05:28 on 29 November. PhotoCraft's
build (started 03:52) printed Cargo's `Compiling photocraft-tablet ... thiserror-impl, quick-error`
and nothing more; at 08:32 its build browser's renderer took 2 ticks of CPU in 10 s. The first
pass (019r) had built it. Its build was stopped at 08:33 and the round restarted from images
(dolly-round-019s2). Log: work/capture/build/round-019s-images-hang.log.

## Done when

The cause is known, or PhotoCraft builds in the restarted round and the hang does not recur in
the next full rebuild; the image builder ends a build whose page stays idle, rather than waiting.

## Findings (29 November)

- It hung again, at the same crate, after the restart (08:33, silent from 08:51): not a one-off.
- Nothing of the Rust port or libc changed since the last seed round; the second pass's toolchain
  behaves as the first's. With the page's new memory report off (no heap-break read, no kernel
  call per call), PhotoCraft built in 978 s, past that crate. The report then made a kernel call
  in nearly every call of a threaded program, and every thread's Worker called the program's
  `dolly_heap_break` before its entry.
- Changed on fix/memory-report (`ec5fc6617`): only a process's first Worker reads the break; the
  supervisor keeps the figure each call brings and hands it to the kernel from a one-second timer.
  Round 019t (from seed on ec5fc6617) runs the suites' Cargo builds with it.
- Not known: which of the two parts, and how a kernel call that only stores a number blocks a
  build. Donna (3f0cba2) still reads the break in every thread and reports per call.

## State, 5 December 2026

The first half of the done-when holds: `fix/memory-report` (`ec5fc6617`) is in v0.1.9 and main,
and PhotoCraft built in every round since 019s2, the full rebuild 019w and arch-06's rounds 2 to
5 among them (`work/night-1201/build/round-seed{2,3a,4,5}-images-1*.log`, "packaged ... photocraft
snapshot").
The cause is not known. Left: the image builder (`scripts/build-system-snapshot.mjs`,
`scripts/build-image.mjs`) ends a build whose page stays idle; neither has such a check today.

## Closed, 9 December 2026

Not seen again: every round after 019s built PhotoCraft's images, round 10o's among them
(`dolly-photocraft-system.snapshot`, `dolly-photocraft-photos-system.snapshot`, in v0.1.10).
