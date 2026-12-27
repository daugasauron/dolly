# Five packages and five images that no test starts: the round checks that their files exist, or that the page comes up

- STATUS: CLOSED
- PRIORITY: 110
- TAGS: audit,packages,tests,parked

## State
Found by reading, 24 December 2026: recipes and tests of round/0.1.12 (edf841846), its `suites.log` (23 December) and `gpu.log`; a test that skipped there counts as none. Nothing was run, nothing is changed.
The table is made by a script (`work/swarm/audit/scratch-A4/proof.py`), which matches names and commands in recipes and tests; the last row and the lists under it were read by hand. The counts of the other rows can be off by a few. Chromium's packages are left out.

## What proves that a port works
| Best proof there is | Packages of 309 |
| --- | --- |
| a browser test that ran installs or uses it by name (68 of them are also run by their recipe) | 215 |
| only its own recipe runs it, or a check program built on it: `esbuild`, `ghostty-gtk`, `glib`, `gtk3`, `icewm`, `librsvg2.40`, `mesa`, `naga`, `pcre2`, `scons`, `slopyard-game`, `spidermonkey`, `x11-libs`, `xcb-util` | 14 |
| only as a part of something else: a library, font, module or helper inside a program that a test or a build uses (`pandas`' parts, `libwebp` in ImageMagick, `dmenu` and `system-monitor` by their keys on the desktop) | 75 |
| nothing runs it | 5 |

Many of the first two rows are tested by more than their row says: `icewm` and `ghostty-gtk` are on screen in the desktop's tests.

**Upstream's own tests** run in every round for one port: musl, by `demos/libc-test`. A part of Mojo's was run once (`demos/mojo/target/README.md:57`). For no other port did I find any.

## The finding
Nothing runs these, the most used first:
- **`classicube-agent`** (three commands): the test installs it and asks `command -v` for each (`demos/classicube/test/amy-cases.json:11`). Its JavaScript has unit tests, in Node on the PC; its viewer and `classicube-pack`, both compiled, are never started.
- **`xterm`, `xeyes`** (both in `cher-phone`), **`xclock`, `twm`**: `command -v` too (`demos/x11/test/amy-cases.json:40`). They go when X11 goes (20261224-020035), so no test is worth writing.

A gap beside them: **`fonttools`** is loaded with Matplotlib (its glyph names), but the part that cuts fonts down runs only for PDF and PostScript (`matplotlib/backends/_backend_pdf_ps.py:13`). The tests write PNG, so `savefig("x.pdf")`, a common call, is untested.

No test names these images: **`pi-minimal`** (published on npm), **`cher-phone`**, **`cher-cpu`**, **`blender-flyover`**, **`godot-editor-ui`**. A release opens each until the page says "ready" (`scripts/accept-release.mjs:62-65`), and does not look whether the program then works. Most of what is in them is tested in other images.

**Why it stays unseen.** `demos/packages.test.mjs:13` promises "every package of a demo is installed or named by its tests, or built with". A name in a test file is enough, and so is `command -v`.

## Ways to reconcile
Recommended, tests only, no rebuild:
- one line in `demos/python/test/python-data-browser.mjs`: save the figure as PDF too, and check that it starts with `%PDF`;
- `classicube-agent`: pack and unpack a file with `classicube-pack`, and open the viewer once; or take the package out if nobody uses the agent world;
- `pi-minimal`: its first prompt, as `pi-browser.mjs` does for `pi-agent`;
- the other four images: one test that opens each and waits for its first window, or take out those that only compare or show (`cher-cpu`).

## Done when
Each package and image named here is started by a test of the round, or is gone.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
