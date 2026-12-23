# SQLite, OpenBLAS and libxml2 are built without locks and then used by threaded programs, which can give wrong results

- STATUS: OPEN
- PRIORITY: 260
- TAGS: audit,python,threads

## State
Found by reading, 24 December 2026, at main 8b5d1dc35 (the same on round/0.1.12). Not run: that the lock is missing is proven from the sources; a wrong result has not been provoked. Nothing is changed.

## The finding
Three packages switch off the locks that let several threads call them. Programs with real threads link them:

| package | switch | what is then unprotected | threaded programs that link it |
| --- | --- | --- | --- |
| `openblas` | `-DUSE_THREAD=0` without `USE_LOCKING` (`demos/python/Dollyfile-openblas:29`) | the table of work buffers: `driver/others/memory.c` 2874-2924 finds a free one and marks it used with no lock, so two threads can take the same buffer and overwrite each other | `scipy` |
| `sqlite` | `-DSQLITE_THREADSAFE=0` (`demos/tools/Dollyfile-sqlite:51`) | every mutex is left out (`sqlite3.c`: `SQLITE_MUTEX_OMIT`), so also the process-wide list of open files (`inodeList`) and the random generator, even with a connection for each thread | `python`, Blender's Python, Ladybird |
| `libxml2` | `-DLIBXML2_WITH_THREADS=OFF` (`demos/zero-ad/Dollyfile-libxml2:24`) | its global state is one for all threads | Ladybird, the GTK programs |

Upstream says it for OpenBLAS in `Makefile.rule:66-70`: a build for one thread that is called from several needs `USE_LOCKING=1`. SQLite says a `THREADSAFE=0` build must not be used by more than one thread.

Python does call them at the same time: `_sqlite3` releases the interpreter lock around open, prepare and step (`Modules/_sqlite`, 56 places), and SciPy marks its BLAS and LAPACK wrappers `threadsafe`, which releases it too. So a `ThreadPoolExecutor` over
`scipy.linalg.solve`, or a `ThreadingHTTPServer` that opens a database for each request, runs unprotected. `sqlite3.threadsafety` says 0 here, which few programs read.
In Ladybird the browser's stores (cookies, history) and the disk cache's index use SQLite from two threads (`LibWebView/Application.cpp:742`, `LibHTTP/Cache/DiskCache.cpp:65`), because its helper processes are threads here. On another system each has a process.

The reason given for SQLite, "a -pthread library would need threads@0 in every program", is not so: see A4-threaded-library-belief.

NumPy alone is not affected: its recipe links no OpenBLAS (`demos/python/Dollyfile-numpy`).

## Ways to reconcile
Recommended, all in the packages, none in the core:
- `-DSQLITE_THREADSAFE=1` (SQLite's default), `-DUSE_LOCKING=1`, `-DLIBXML2_WITH_THREADS=ON`. Programs without threads keep one thread and need no `threads@0`. Rebuilds the three packages and what links them (Python and its libraries, Blender, Ladybird, the GTK programs): a demo round.
- Together with 20261224-021906 (SQLite's locking) and 20261224-020037 (OpenBLAS with threads), which touch the same two recipes. If OpenBLAS gets threads, it locks by itself.

## Done when
`python3 -c 'import sqlite3; print(sqlite3.threadsafety)'` prints 3, and a test solves many systems with SciPy on eight threads and gets the results one thread gets.
