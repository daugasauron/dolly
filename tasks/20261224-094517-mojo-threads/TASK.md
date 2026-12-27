# A Mojo program has no threads

- STATUS: OPEN
- PRIORITY: 240
- TAGS: mojo,performance,unlock

## State

Found by the demo swarm of 24 December 2026. **C's threads need no change** (25 December, round/mojo, the compiler of 22 December): the setting
whose list `mojo build` hands to `cc` takes the option, and the page or `nena` enables threads@0:

    MODULAR_MOJO_MAX_SHARED_LIBS=-lm,-pthread mojo build -Xlinker t.o NAME.mojo

Four threads started by C in a Mojo program did four times the work in 0.48 s, one alone its share in 0.30 s (Chrome); 1.3 and
0.4 s in Firefox; one run each, load about 45. Mojo's objects carry atomics already. `man mojo` says it and `demos/mojo/test/mojo-build-browser.mjs` holds it. Not tried: `sweep -t`.

**Left: Mojo's own `parallelize` runs on one thread**, because Dolly's runtime (`demos/mojo/Dollyfile-mojo`, `KGEN_CompilerRT_AsyncRT_*`) is one
queue that whoever waits works off, and says its parallelism is 1. It would take a pool of threads there, locks on the queue, the chains and the
globals, and a second build of the runtime for programs linked without `-pthread`. No setting does it.

## The finding

**What was to be done, and what stopped it.** `swarm/sweep` searches 85,677 files as one types, on every thread, in C beside the Mojo that draws. In Dolly each `pthread_create` failed: the search never began, and the
screen said "0 threads". The same C with `cc -pthread` alone would have them. `sweep -l`, which asks the files on a thread what changed, needs one as well.

**Measured** (24 December, 09:24, Chrome, `swarm/sweep` at 94e3502da, load 5 to 10): `sweep: the last search, read 0 files, 0 MB, on 0 threads`. Natively the same program starts 16.
Way round, in the program: it searches for 4 ms at a time between frames. Natively that takes 19 ms for 2,763 files where 16 threads take 6 (one run each, the files read before).

**Where.** `docs/process-model.md`: a program without threads gets an unshared memory. The recipe builds `tree.c` with `-pthread`, but `mojo build` links the program, and nothing there asks for shared memory. Whether it is enough
to ask the linker for it, or Mojo's own runtime (`demos/mojo/Dollyfile-mojo`, written for one thread: "a task runs when something waits for it") must be built with atomics first, is **not tried**.

**What it would unlock.** Work beside the picture in every program on cher, whitney and tina: a search, a decoder, a simulation on the processor, a file watcher, without the frame waiting for it. Mojo's own `parallelize`, which runs
on one thread today.

**Ways to do it**
1. `mojo build` takes a flag as `cc -pthread` does, and links shared memory with a runtime built for it. A shared program reserves its memory's ceiling at once, so it stays a choice.
2. The threaded part as a program of its own, its results through a pipe: works today, costs a second program and a copy.

**How to know it's done.** A Mojo program that calls C's `pthread_create` gets 0 back and the thread runs, in Chrome and Firefox; `sweep -t FOLDER TEXT` shows more than one thread at work.

**What works meanwhile** (25 December): the part that must not wait is a program of its own, built by `cc`, with a pipe into it: `demos/gravity/sound.c` (-DPLAYER) and `demos/gong/player.c`. On a thread in the Mojo program 0 buffers reached the browser; in the main loop there were 4 to 26 holes in a few seconds, the longest 181 ms.
