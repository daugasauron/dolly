# Four packages do without threads because of a rule that does not hold: a library built with -pthread does not make a program need threads@0

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: audit,threads,docs,parked

## State
Found by reading, 24 December 2026, at main 8b5d1dc35 (the same on round/0.1.12). Proven from the driver, libc and the page's loader, and by a run in Dolly the same day. Nothing is changed.

**The run** (`work/swarm/audit/scratch-A4/run/one.c`, `result.txt`; Chromium, built images of edf841846): `sqlite3.c` compiled with `-pthread -DSQLITE_THREADSAFE=1` into a library, then one program linked twice with it.
Linked without `-pthread`, it ran and gave the right answer, also after `nena disable threads`. Linked with `-pthread`, it ran with the module and was refused without it (status 126). So the program's own link decides, not the library.

## The finding
The rule is written in `demos/tools/Dollyfile-sqlite:9`, `Dollyfile-xz:25-26`, `demos/ffmpeg/Dollyfile-ffmpeg:17` and `demos/javascript/Dollyfile-quickjs:9-12`. It fails at each step:
1. **Compiling.** `-pthread` only passes the flag to Clang (`programs/compiler.cpp:810`), which defines `_REENTRANT`. Atomic instructions are on for every unit, with or without it (`:818`).
2. **Linking.** What makes a program threaded comes from the *link's* `-pthread` alone: the exported entry (`:1162`), `threads.o` and mimalloc (`:1192-1194`). `threads.o` is an object named on the command line, not a member of a library, so no reference pulls it in.
   All programs are linked with `--shared-memory` (`:1137`), so the linker sees no difference either.
3. **Starting.** The page treats a program as threaded only if it records `threads@0` (`host/threads/threads.mjs:31-32`). Without it the memory is unshared and reserves nothing.
4. **Running.** Mutexes, conditions and `once` work with one thread (`test/fixtures/process-serial-threads.c`); `pthread_create` answers ENOTSUP (`libc/musl/src/thread/dolly/pthread_create.c:1-4`).
5. **It is done already.** libc++ and libc++abi are compiled with `-pthread` (`Dollyfile-system-build:484`) and linked into every C++ program, threaded or not.

One thing remains true: a library that cannot do its work without starting a thread fails in such a program. SQLite, xz, zstd and FFmpeg's libraries start none unless asked.
`lz4`, `zstd` and `pigz` say something else, that the *program* would need `threads@0`. That is true, and a choice: these three commands use one thread.

Also untrue: OpenEXR's "call_once links only so" (`demos/tools/Dollyfile-openexr:9-10`, `demos/blender/README.md:120`). `call_once` is in libc for all (`libc/interface.txt:239`).

What it costs: SQLite without locks (A4-libraries-without-locks), liblzma without its threaded coder, QuickJS compiled twice from the same sources with a flag that changes nothing in the objects unless they read `_REENTRANT`, and an FFmpeg
library whose users are told to ask for a module they may not need.

## Ways to reconcile
Recommended: build libraries with `-pthread` and let the program choose; one sentence in `docs/process-model.md` where threads are explained; correct the comments above when each package is next built. QuickJS: one library for both (20261224-021903). Rebuilds only those packages.

## Done when
The comments are gone, and `libquickjs.a` is compiled once.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
