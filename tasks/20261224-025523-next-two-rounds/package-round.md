# The packages in one round

**What users would notice**
1. A Python program that uses SQLite or SciPy from several threads can rely on its results (today a library without locks; a fault was seen on the PC, not yet in Dolly).
2. Two programs can use one SQLite database: `sqlite3 app.db` no longer says "locked" while a Python server runs.
3. pandas, Matplotlib and everything on Python need 122 MB less memory; `pip` names `amy install cc` when it needs a compiler.
4. The home planner needs 36 MB less, `python-data` another 38 MB.
5. Sums with Python's `decimal` get faster (not measured; first see whether it compiles in good time).
6. Emacs probably reacts faster (a guess until measured).
7. Geany and other GTK programs start a build in the right folder without a patch each.
8. A sandbox on cher needs 30 MB less memory if italics become a package of their own.

**The answer in short.** Two steps. Step 1 stands alone: 24 images, about 45 minutes. Everything under Python, GTK and Ladybird goes *with* the core round: a change to Python rebuilds 195 of 380 images,
because LLVM, Rust, Mojo, Blender and Godot are built with it, and that is 70 % of all building time. The core round builds all of them anyway.

*Where the times come from:* the "ran N s" line in `work/night-1201/build/image-logs`, each image's last build; the recipes' graph at edf841846 (`rebuild.py` beside this file). "Sum" is one image after another. "Clock" is the longest chain or
sum / 4.1, whichever is more: the full round of 21 December took 380 minutes for a sum of 1,563. Estimates, on a machine that was also doing other things. Nothing was built for this list.

## 1. What recipes alone can mend

| # | Mend (task) | Rebuilds | Sum | Proof |
| --- | --- | --- | --- | --- |
| a | OpenBLAS: `USE_LOCKING=1` (022837) | openblas, scipy | 18 min | `scratch-A4/run/blas.c` and `lu.py`, eight threads against one |
| b | NumPy, Matplotlib, pandas without their tests (023328) | 9 | 20 min | `python-data-browser.mjs`, plus a figure saved as PDF (024616) |
| c | home planner: `COPY` ffmpeg's two commands (023328) | 1 | 0.4 min | its own test; image under 230 MB |
| d | Emacs at `-O2` with `--spill-pointers` (021900) | emacs, emacs-gtk | 45 min | the recipe's collector check, byte-compiling timed before and after; slower means close it |
| e | DuckDB takes the minizip-ng package, by a link in its own recipe (021903) | 1 | 11 min | an `.xlsx` read and written |
| f | whitney's italics a package of their own (021706) | 10 | 9 min | Pi's window beside today's picture |
| g | SQLite: locks, no exclusive mode, no write-ahead log (022837, 021906) | 196 | 1,108 min | `sq0`, `sq.py`; a second program reads and writes while the first is open |
| h | Python without `cc`; `libpython` apart; `_decimal` and `__uint128_t` back (021703, 023328, 021956, 021943) | 195 | 1,107 min | `python-browser.mjs`, `test_decimal`, `amy install pandas` under 125 MB |
| i | libxml2 with threads (022837) | 34 | 190 min | the GTK and Ladybird tests |
| k | GLib starts programs in a folder; the hunks of Geany and PCManFM go (021902) | 41 | 207 min | a small `g_spawn_sync` with a folder; Geany's build command |
| l | Ladybird: the libwebp package, symbol map apart, limits that are gone (021903, 023328, 021907) | 9 | 134 min | `ladybird-browser.mjs`, `ladybird-whitney-browser.mjs` |
| m | ffmpeg split into commands and libraries (023451) | 11, Ladybird among them | 138 min | `amy install ffmpeg` under 45 MB |
| n | Licence texts (20261223-100300), written and built on `swarm/company-licences` | 35, by its task | about 120 min | its own check passes |
| o | Codex: its id by std's lock, `cc`'s patch, `unix-dotfile` (021907, 021906) | codex, codex-agent | 37 min | a fresh home, two starts, one id |
| p | 0 A.D.: SpiderMonkey's false `libclang` path (021907) | 5 | 36 min | `0ad-engine-browser.mjs` |
| q | CMake told it does not cross-compile (021858) | 284 | 1,194 min | each package's files before and after |

With h, a recipe that got `cc` through Python must name it. By a rough search that is only `demos/zero-ad/Dollyfile-spidermonkey`; the lint should decide.
Not worth a round: comments about `configure` (021859), since a comment changes the pin; put each in when its recipe changes. Not for now: 0 A.D. on threads and Lean's two jobs (206 minutes), before anybody has measured a gain; the pictures in Pi's documents (18 images for 2.5 MB each).

## 2. Grouped so that nothing is built twice

**Step 1, now, without the core: a, b, c, d, e, f.** 24 images, sum about 93 min, clock about 45 (Emacs is the longest; the rest is ready in about 20). None needs a decision; f is recommended: it is only packaging and can be undone.
The core round builds these once more, as it does everything. What step 1 buys is the proof beforehand and the smaller images earlier.

**Step 2, in one go with the core round:**
- *Under Python:* g and h together. Four tasks change Python's recipe and three SQLite's: write them as one change each.
- *Under GTK:* i and k together. Of the 48 images of GTK, ffmpeg and Ladybird 46 also stand under Python, so a GTK round before it is built twice (1.5 hours by the clock).
- *Under Ladybird:* l and m, with SQLite and libxml2 from above. Ladybird is a chain of 2 hours by itself (libraries 54 min, browser 58): once, not three times.
- *Beside them:* n (it touches the same GTK, Ladybird and Python recipes), o, p, and q last, only if its comparison is wanted.

**If no core round comes soon:** g to p alone are about 200 images, clock about 4.5 to 5 hours, against 6.3 for a full one. The locks in SQLite (g) can't be had for less: they reach Python only through a new Python, and that rebuilds all the rest.

**Before the round, to prove each mend cheaply** (a tree of one's own, only the image named): sqlite 1 min, python 3.5, glib 1.5, libxml2 under 1, ffmpeg 4. The expensive ones above them are then only the round's confirmation.

## 3. What must wait for the core round, and for which part

| Port | Waits for | Task |
| --- | --- | --- |
| Python `start_new_session`, Lean `setsid`, Janis `detached`; the cuts in Emacs, Codex, Padu, Pi's window | libc and kernel: a new session at spawn | 021905 |
| `process_group` in Python | kernel: process groups | 020036 |
| seven patches in five ports, Emacs's two answers among them | kernel, process contract, libc: `FIONREAD` | 021901 |
| OpenBLAS on threads worth having, `ffmpeg` and Blender by themselves | libc: the number of processors (`swarm/fast-processors`, never compiled); how threads wait (023528) | 020031, 020037 |
| HTTP clients that sleep and ask again | kernel and `http@0` | 021844 |
| Zig's Emscripten headers (zig-llvm, then ghostty-gtk, cyndi, amy-gui, system-monitor) | nothing in the core; its task puts it in this batch | 20261221-081849 |
| shorter recipe rows | the Dollyfile language; changes every pin, so only with a full round | 021946 |
| SDL's cursor and clipboard | the decision how SDL is cut when X11 goes, not the core | 021912, 020035 |

**X11.** The owner's direction is that it goes, without a date. So the GTK and licence work (k, n) is planned for what stays: no mend for `desktop`, `icewm`, `dmenu` or X's own programs alone.

*Short task numbers are those of 20261224.*
