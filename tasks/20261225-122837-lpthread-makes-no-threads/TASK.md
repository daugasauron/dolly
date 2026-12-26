# A program linked with `-lpthread` builds without a word and can't start a thread

- STATUS: CLOSED
- PRIORITY: 240
- TAGS: toolchain,threads,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** In `/rise/` Git is compiled in the tab, and the git just built then takes its own source in. It said "fatal: unable to create threaded lstat: Not supported" and committed nothing. rise's own makefile (`demos/rise/git.mk`) compiled with `-pthread` and linked with neither flag: a fault of mine, mended there with `-pthread` at the link. But the flag upstream uses would not have helped either.

**Measured** (25 December, 12:11 to 12:13, Chromium, the image `rise` of `scratch-02/rise-6`, once; a program of six lines that starts one thread and prints the result)

| built with | result |
| --- | --- |
| `cc t.c -pthread -o t` | a thread ran |
| `cc t.c -lpthread -o t` | Not supported |
| `cc -pthread -c t.c -o t.o`, then `cc t.o -lpthread -o t` | Not supported |

All three build without an error or a warning.

**Upstream's Git.** Its Makefile has `PTHREAD_LIBS = -lpthread` (line 691) and adds it to the link (2253); `PTHREAD_CFLAGS` is empty (988). So a normal `make` of Git should meet the same. Read, not run. `./configure` was not looked at.

**Where.** `programs/compiler.cpp`: `is_implicit_process_runtime_library` (line 171) counts `pthread` among the libraries that are always there, and `add_library` drops it. Only `-pthread` (line 470) sets `options.pthread`, which links the thread runtime and records `threads@0`. CMake's half of the same trap was closed with 20261215-001542-cmake-pthread.

**What it would unlock.** Makefiles as they come: `-lpthread` is the older and still the common way to say it.

**Ways to do it**
1. `-lpthread` at a link means what `-pthread` means there. It changes the compiler, so it belongs in a core round. A program that names the library and starts no thread would then record `threads@0` too, and an image without that module would have to give it: which packages that touches must be counted first.
2. `cc` says so when it drops `-lpthread`: "no threads without -pthread". Changes no program, but `configure` scripts that read warnings as failures must be looked at.
3. Leave it, and say it in the compiler's `--help` and the ports' notes.

**How to know it's done.** The three lines of the table all end with "a thread ran", and `make` in Git's own source gives a git that can `git add` a folder of 1,000 files.

**Decided 25 December** (R3's design): `-lpthread` at the link, without `-pthread`: cc links as today and looks whether libc's `pthread_create` came in; if so it links again as with `-pthread`. A program that starts no thread keeps its bytes. Objects need nothing: cc already compiles all of them with atomics. About 15 lines, a branch of its own, for the next core round. Neither flag given still refuses the thread at run time; the programs concerned are counted first.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
