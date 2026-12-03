# A build from the seed alone compiles the C runtime every time: build it once a seed

- STATUS: OPEN
- PRIORITY: 170
- TAGS: arch-06,build,speed,round-2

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
