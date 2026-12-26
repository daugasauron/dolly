# cc: an answer of 40 lines takes 2 seconds to compile in the tab, 0.1 natively

- STATUS: CLOSED
- PRIORITY: 160
- TAGS: compiler,performance,seed,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done.** A model or an assistant answers with a C program, which is built while the person waits, and again at each
change. Natively that is not noticed. In the tab the compiler is the longest wait after the model's writing.

**Measured.** 24 December, Chrome, PC; the machine's load about 70 both times, so compare the two columns and don't take either for
a quiet machine's. The program is the lever of `demos/talk/sketch.md` (`sketch.h`, 40 lines); the middle of five runs, and the
first run in the tab, which is the slowest.

| step | in Dolly, ms | its first run | native gcc, ms |
|---|---|---|---|
| `cc -O1 -c` | 2132 | 4736 | 82 to 133 |
| `cc -O0 -c` | 578 | 944 | 51 to 95 |
| linked | 322 | 368 | 29 to 76 |
| `hello.c`, `cc -O1 -c` | 305 | 2304 | 39 to 3029 |
| hello, started | 76 | 86 | 1 to 3 |
| an empty shell command | 34 | 54 | not measured |

In the second tab of the same hour, with the room of windows beside it: 3078 ms and 1072 ms. The two compilers differ (clang in Dolly, gcc
natively), so the factor, about 20 at -O1 and 8 at -O0, is not Wasm's alone. Shown again by `work/swarm/scratch-02/twenty/compile.mjs`
(in the tab) and `compile-native.sh` beside it.

Besides, `cc` takes no `-fsyntax-only` (`cc: unsupported option`), so whoever only wants the errors pays for the code too.

**Where.** `programs/compiler.cpp` (the driver and its list of options). How the 2 seconds divide between starting clang's module, V8
compiling it, and clang's own work was not measured; that would be the first step.

**What it would unlock.** A second try of a model inside the pause of a conversation; a program that follows each line as it is typed.

**Ways to do it.**
1. In the demo, today: build at `-O0` first, show it, build at `-O1` behind it. No core change; the first picture comes 1.5 s sooner.
2. `-fsyntax-only` in the driver: a few lines, but `cc` is the seed's, so with the next round.
3. A `cc` that stays (its module warm, a request a build): only if the measurement says that starting is the larger part. A guess so far.

**Done when** the lever's first picture comes in under a second after its text is there, measured by `compile.mjs`.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
