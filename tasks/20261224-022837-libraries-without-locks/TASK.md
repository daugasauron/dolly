# With several threads SciPy gives wrong results and SQLite ends the program: OpenBLAS, SQLite, libxml2 and SDL2 are built without locks

- STATUS: OPEN
- PRIORITY: 290
- TAGS: audit,python,threads

## State
Found by reading, 24 December 2026, at main 8b5d1dc35 (the same on round/0.1.12). Nothing is changed.
- **Proven from sources and built programs:** the locks are missing, and threaded programs link these libraries.
- **Seen on the PC, not in Dolly:** a C program with eight threads, each with its own connection and its own database file (`work/swarm/audit/scratch-A4/run/sq.c`, compiled with gcc for Linux), aborts with `free(): invalid pointer` when SQLite has `THREADSAFE=0`. With `THREADSAFE=1` it made 1,786 databases in 2 seconds, none wrong. One run of each.
- **Seen in Dolly (24 December, 02:51 to 02:57, built images of edf841846, Chromium, one session, each line run twice and added up):**

  | what ran | calls | wrong |
  | --- | --- | --- |
  | C: `dgetrf_` and `dgemm_`, 8 threads, each with its own matrices (`scratch-A4/run/blas.c`) | 362,674 | **570** (307 and 263) |
  | the same, one mutex around each call | 132,532 | 0 |
  | the same, one thread | 96,310 | 0 |
  | Python: SciPy's `lapack.dgetrf` and `dgetrs`, 8 threads (`scratch-A4/run/lu.py`) | 358,400 | **2** (2 and 0; off by 0.0154 for 16 unknowns, by 0.00004 for 160) |
  | the same, one Python lock around each call | 104,192 | 0 |
  | Python: `scipy.linalg.solve`, 8 threads | 175,296 | 0 |

  No error is raised: the numbers are simply wrong. The C rows prove that the missing lock is the cause. In Python it is rare, and the row with a lock is too short to prove the same there by itself.
- **SQLite crashes in Dolly** (03:07 to 03:14, the same images, Chromium). Each thread had its own connection and its own database file:

  | what ran | runs | crashed |
  | --- | --- | --- |
  | C, `THREADSAFE=0` as the package has it, 8 threads, 30 s (`scratch-A4/run/sq.c`) | 3 | **3** ("memory access out of bounds") |
  | C, `THREADSAFE=1`, 8 threads, 30 s: 50,249 databases | 3 | 0 |
  | C, `THREADSAFE=0`, one thread: 11,445 databases | 3 | 0 |
  | Python's `sqlite3`, 8 threads, 45 s (`scratch-A4/run/sq.py`) | 5 | **3** (one with that message; for two, status 126 is known and the message was hidden) |
  | Python's `sqlite3`, one thread, 8 s: 6,025 databases | 3 | 0 |

  No wrong content was seen. The program ends, and with it whatever it had not saved.
  With `THREADSAFE=1` the C test itself reported 14 databases of 50,249 as not empty; natively it does too (3 of 10,801), so that is the test's or SQLite's and not Dolly's.
- **libxml2 crashes natively** (24 December; its source as staged for our recipe, built twice with gcc for Linux, once with our switch and once without). Each thread parses texts of its own, 20,000 each; 3 runs of each line. The run in Dolly waits in the queue (`scratch-A4/shared/shared.mjs`).

  | threads, texts | crashed with `THREADS=OFF`, as we build it | crashed with `THREADS=ON` |
  | --- | --- | --- |
  | 1, not well-formed | 0 of 3 | 0 of 3 |
  | 2, not well-formed | **2 of 3** | 0 of 3 |
  | 8, not well-formed | **3 of 3** | 0 of 3 |
  | 2 and 8, well-formed | 0 of 6, no wrong answer | 0 of 6, no wrong answer |

  The smallest program is `scratch-A4/shared/xml.c`; what each thread does, over and over:

  ```c
  const char *text = "<a><b></c></a>";           /* not well-formed: every parse reports an error */
  xmlParserCtxtPtr c = xmlCreatePushParserCtxt(NULL, NULL, NULL, 0, NULL);
  xmlParseChunk(c, text, strlen(text), 1);
  xmlFreeDoc(c->myDoc);
  xmlFreeParserCtxt(c);
  ```
  libxml2 needs no init call for threads since 2.14 (`threads.c:400`), only the build switch.

## The finding
Four packages switch off the locks that let several threads call them. Programs with real threads link them:

| package | switch | what is then unprotected | threaded programs that link it |
| --- | --- | --- | --- |
| `openblas` | `-DUSE_THREAD=0` without `USE_LOCKING` (`demos/python/Dollyfile-openblas:29`) | the table of work buffers: `driver/others/memory.c` 2874-2924 finds a free one and marks it used with no lock, so two threads can take the same buffer and overwrite each other | `scipy` |
| `sqlite` | `-DSQLITE_THREADSAFE=0` (`demos/tools/Dollyfile-sqlite:51`) | every mutex is left out (`sqlite3.c`: `SQLITE_MUTEX_OMIT`), so also the process-wide list of open files (`inodeList`) and the random generator, even with a connection for each thread | `python`, Blender's Python, Ladybird |
| `libxml2` | `-DLIBXML2_WITH_THREADS=OFF` (`demos/zero-ad/Dollyfile-libxml2:24`) | its last error is one for all threads: every parse error is copied into it and frees the former text (`error.c:731`, `globals.c:183`) | GTK 4's icon threads, Evince; whatever is built with `cc -pthread -lxml2`. Not Ladybird: its XML parsers all run on its one WebContent thread |
| `sdl2` | `-DSDL_THREADS=OFF` (`demos/sdl2/Dollyfile-sdl2:39`, the same in `Dollyfile-sdl2-x11:53`) | SDL's mutexes do nothing (`SDL_sysmutex.c:75, 104, 136`), so also the lock of its event queue | `Xsdl` alone |

**The whole catalog, as far as it is certain.** Every recipe was searched for a switch that turns threads or locks off, and the built programs that link such a library were read (`scratch-A4/threaded.py`): a threaded one exports `dolly_thread_start`, and SQLite's text in it says `THREADSAFE=0` or `1`.
- Threaded, with a SQLite without locks: `python`, `blender`, `ladybird`. With locks, from a SQLite of their own: `duckdb`, `padu-daemon`, `codex`, `cargo`.
- Threaded, with this libxml2: `ladybird`, `mousepad`, `netsurf-gtk`, `evince`, `geany`, `pcmanfm`, `gtk4-check`, `update-mime-database`. Read since: in Ladybird only one thread parses XML; GTK 4 loads icons on threads (`gtkicontheme.c:2389`) and Evince reads a document's XMP on its job thread, so two can meet there, but only two texts that are both not well-formed do harm. The other programs were not read for it.
- Threaded, with this SDL2: `Xsdl`. Its input thread waits in `SDL_WaitEventTimeout` while the server's thread calls `SDL_PushEvent` (`demos/x11/xsdl/sdl.c:747, 874, 1196`), so both change one queue without a lock. Lost or mixed events are possible, not seen. X11 is being taken out, so this needs no work of its own.
- Not affected, though a library in them is built for one thread: the 12 other SDL2 programs read (0 A.D., Xonotic, ClassiCube, Seven Kingdoms, cyndi, amy-gui and others) have one thread, so OpenAL's serial build in 0 A.D. is right too; libevent is linked by tmux alone, which asks for no threads.
- A library whose own configure script finds no threads would say nothing in its recipe, so the built archives were read too (`scratch-A4/archives.py`, `archives2.py`): every library archive in the built packages but Chromium's, for references to a mutex, `call_once` or a thread. No further case is certain. Those one would suspect have their locks: cairo, fontconfig, HarfBuzz, GLib, ICU, Little CMS, dav1d, libwebp, X11, poppler, FFmpeg, OpenSSL, Mesa, Qt.
  Most of those with no reference have no lock upstream either, as far as I know them (zlib, libpng, FreeType, Expat). `libsodium` is built without `HAVE_PTHREAD` (`demos/zero-ad/Dollyfile-libsodium`) and refers to no mutex; only 0 A.D. links it, which has one thread. A reference shows that a library has locks, not that it has all of them.

Upstream says it for OpenBLAS in `Makefile.rule:66-70`: a build for one thread that is called from several needs `USE_LOCKING=1`. SQLite says a `THREADSAFE=0` build must not be used by more than one thread.

Python does call them at the same time: `_sqlite3` releases the interpreter lock around open, prepare and step (`Modules/_sqlite`, 56 places), and SciPy marks some of its LAPACK wrappers `threadsafe`, which releases it too: `getrf` and `getrs` among them (`scipy/linalg/flapack_gen.pyf.src:186, 202`). So a `ThreadPoolExecutor` over
`scipy.linalg.lu_factor` and `lu_solve`, or a `ThreadingHTTPServer` that opens a database for each request, runs unprotected. `sqlite3.threadsafety` says 0 here, which few programs read.
In Ladybird the browser's stores (cookies, history) and the disk cache's index use SQLite from two threads (`LibWebView/Application.cpp:742`, `LibHTTP/Cache/DiskCache.cpp:65`), because its helper processes are threads here. On another system each has a process.

The reason given for SQLite, "a -pthread library would need threads@0 in every program", is not so: see A4-threaded-library-belief.

`scipy.linalg.solve` is probably not affected (an earlier version of this finding named it): in SciPy 1.18.1 it goes through `_batched_linalg`, whose sources release the lock nowhere. The run found nothing wrong with it.

NumPy alone is not affected: its recipe links no OpenBLAS (`demos/python/Dollyfile-numpy`).

## Ways to reconcile
Recommended, all in the packages, none in the core:
- `-DSQLITE_THREADSAFE=1` (SQLite's default), `-DUSE_LOCKING=1`, `-DLIBXML2_WITH_THREADS=ON`. Programs without threads keep one thread and need no `threads@0`. Rebuilds the three packages and what links them (Python and its libraries, Blender, Ladybird, the GTK programs): a demo round.
- Together with 20261224-021906 (SQLite's locking) and 20261224-020037 (OpenBLAS with threads), which touch the same two recipes. If OpenBLAS gets threads, it locks by itself.

## Done when
`python3 -c 'import sqlite3; print(sqlite3.threadsafety)'` prints 3, and a test solves many systems with `lu_factor` and `lu_solve` on eight threads and gets the results one thread gets.

State, 27 December 2026. OpenBLAS has its lock in the release (2c9404ab5, `USE_LOCKING=1`): the wrong numbers are mended there. SQLite and libxml2 keep their locks on `round/next-core` (8e76b3b06), not built; the crash with several threads is in 0.1.11 and in this release.
