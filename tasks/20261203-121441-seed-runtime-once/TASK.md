# A build from the seed alone compiles the C runtime every time: build it once a seed

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: arch-06,build,speed,round-2,0.1.11

## Review of round 5 (4 December 2026, 21:15)

In round 5 (`feature/seed-runtime-once-b`). The Fable review of round 5 found two weak points:
- `scripts/build-seed-runtime.mjs`'s proof compares two builds of a package that exports only
  `/usr/lib/dolly/process` and `/bin/dollyfile`, the files just written back, so "restored, it
  builds the same image" proves the round trip of those files, not that a restored root build
  equals a bootstrapped one: the bootstrap also leaves about 1,450 objects under
  `/usr/src/libc/obj/` (`libc/prepare.sh`) and uses process IDs. No recipe reads
  `/usr/src/libc/obj` today. To do: compare a root recipe's image built both ways (`default`'s
  first step), or leave the objects out of the bootstrap's state.
- `site/build-worker.mjs`: only a 404 for `dolly-seed-runtime.data` leads to the bootstrap; a 403 or
  a 200 HTML page fails the root build. Dolly's answer: a site made by `package-pages.sh` always
  has the file, and a wrong answer for it fails explicitly rather than building differently.

## State (4 December 2026, 09:15)

Done on `feature/seed-runtime-once` (from `round/seed-4`), as designed in
`work/design-seed-runtime-once-2026-12-04.md`, and verified on `work/capture` (a7a24c8f3, the
seed of compiler 439e8278, under round 4's load in `work/night-1201`). Left: it lands on main after
round 4 has passed (no seed input changes); the next round's `images` log should then show "the C
runtime" once, in the new phase. The round's seed stage repins `Dollyfile-dolly-docs` for
`docs/browser-boundary.md` (until then `platform-documents.test.mjs` fails on the branch). Donna
keeps running the bootstrap until it reads the same file.

## What was done

`dist/dolly-seed-runtime.data` (`site/seed-runtime.mjs`) is a snapshot of FILE records:
`/bin/dollyfile` and what the seed's `build.list` makes under `/usr/lib/dolly/process`, keyed by
`DOLLY_IMAGE_BUILD_ID` in `/etc/dolly/seed-runtime`. `npm run image` builds it once a seed
(`scripts/build-seed-runtime.mjs`, the phase "the seed's C runtime"): a root `PACKAGE` that
exports `/usr/lib/dolly/process` and `/bin/dollyfile`, built from the seed alone with the file
answered 404 (so the bootstrap), then again restoring the candidate; the two snapshots must be the
same bytes. A root build's Worker (`site/build-worker.mjs`) writes the files over the restored seed
and spawns the engine, as a FROM build does; a 404 or another seed's key stages "no built C runtime
for this seed: the bootstrap compiles it" and runs the bootstrap, and any other shape fails the
build. The design's one unverified assumption held: the engine accepts a root `PACKAGE` exporting a
folder the seed partly fills and a file it did not write.

Measured on capture, 4 December (Chromium unless said):

- The artifact: 9 files, 2,189,443 bytes. The phase took 38.0 s: the bootstrap's build 36 s (the C
  runtime 34.8 s, 1456 runs, 4 at once), the restoring build 0.6 s, the snapshots equal.
- `npm run image` (34 images and zig): "dolly: the C runtime" once in its log, in the phase.
- `system-build` built cold with the artifact (its metadata removed, `DOLLY_BUILD_IMAGES=system-build`):
  snapshot `4d551f19364e9fb5…`, the same bytes as the bootstrap's build of 08:12, and the same
  metadata file; its log has no bootstrap line. 121 s against 92.7 s at 08:12, under the round's load.
- Tests, without the artifact (the bootstrap) and with it: `boundary` 85.2 s → 27.9 s (Firefox 36.9 s);
  `composed with sources` 102.2 s → 6.0 s (Firefox 9.2 s); `composed dependency` 63.7 s → 22.7 s
  (Firefox 39.1 s); `composed toolchain` 56.3 s → 16.7 s (Firefox 20.2 s). Every test of
  `boundary-browser.mjs` and `default-browser.mjs` passes in both browsers at the 120 s default
  (`default` with a `python` row added to capture's `amy-index.txt`, whose narrowed catalog lacks it).
- `test/seed-runtime.test.mjs` and the new `dolly.artifacts.mjs` test pass.

Since arch-06 the seed carries the C runtime as source (`docs/sources.md`, `libc/prepare.sh`'s
`build.list`), and `programs/bootstrap.c` compiles it before a build that starts from the seed
alone can compile `dollyfile.c`: "dolly: the C runtime: 1456 compiler runs".

Measured 3 December 2026 on round 1's images (Chromium, idle machine, `boundary-probe` in the
session's scratchpad): a composed build from the seed alone takes 44 s more than one on `system`'s
builder (55.3 s against 11.1 s), all of it the C runtime. In round 1 it ran in 24 of 351 image
builds (deep-hedger, amy-categories, display, cargo, parakeet, dolly-docs, rust, codex-agent,
fingers, rts-arena, xonotic-game, ladybird-browser, zero-ad-game, slopyard, godot-editor-ui, wine,
pi-dolly, photocraft-photos, ps, speech-to-text-mic, xonotic-data, system-build, xonotic,
zero-ad), so about 18 minutes of builds a round on an idle machine, more under the round's load. Tests
pay it too: `boundary` went from 18 s to 101 s (two such builds) and `default`'s composed with
sources has three; both got a 300 s deadline in round 1 (0c3f7fa90), which this task should give
back.

The C runtime is the same bytes for a given seed (the seed's compiler, its sources and its list),
so one build of it per seed is enough. Where it could live, to decide:

- a snapshot after the bootstrap, built once in the seed stage (inside Dolly, in a browser, as
  images are) and published with the seed's artifacts, which every root build restores before its
  recipe; or
- the page's cache of completed images, keyed by the seed's digest (helps a session's second
  build and the tests, not the round, whose builds each start a browser).

First step, `round/seed-2`: the bootstrap (`programs/bootstrap.c`) runs as many compiler runs
at once as the libc reports processors (4), an archive after every run before it. Measured on
Donna on round 1's `default` with `build/libc-source` at `/usr/src/libc`: the 1456 runs took
32.5 s one at a time and 12.4 s four at once, `libc.a` the same size. The bootstrap is the
seed's (llvm-cc builds it), so it takes effect with the seed round 2's compiler stage pins.

Done when a root build restores the C runtime rather than compiling it, round 2's image log shows
"the C runtime" once a seed (or never), and the three tests' deadlines are 120 s again (`default`'s
composed dependency joined them in round 2's suite: 100 s in Chromium, past 120 in Firefox).

## State, 9 December 2026

Not recorded here since: the round-5 review's to-do (a root recipe's image built both ways, or the
objects left out of the bootstrap's state). In 0.1.11.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 5 December (moved to 0.1.11 on 9 December). Left was the round-5 review's to-do; not taken up.
