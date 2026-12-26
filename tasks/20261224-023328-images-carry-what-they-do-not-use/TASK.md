# Images carry build files and test suites that nothing in them uses: 36 MB of FFmpeg libraries in the home planner, 38 MB of tests and a static Python in python-data

- STATUS: CLOSED
- PRIORITY: 130
- TAGS: audit,packages,phone,parked

## State
Found by measuring, 24 December 2026, on the built images of round/0.1.12 (edf841846), all 33 application images: every file's size read from the images' packs (`work/swarm/audit/scratch-A4/sizes.py`, `more-sizes.py`). Nothing is changed.
"Unused" is read from the recipes, not tried by removing the files. Download is each file's share of its compressed pack, so an estimate.

## The finding
A package has one content: a recipe that wants a command also gets the library, its headers and its tests. All of it is copied into Wasm memory at the start.

| What | Images | In memory | Download | Used there by |
| --- | --- | --- | --- | --- |
| FFmpeg's static libraries and headers | `home-planner` (265 MB) | 36.2 MB | 10.6 MB | nothing: the image has no compiler, and its tools are `ffmpeg` and `ffprobe` |
| test suites of pandas (15.3), NumPy (6.9), Matplotlib (2.3) | `python-data` (288 MB), `cyndi-sales` (296 MB) | 24.5 MB | 4.9 MB | nothing |
| `libpython3.14.a` | `python-data`, `cyndi-sales`, `blender-flyover` | 13.3 MB | 4.6 MB | only a C program that embeds Python |
| `ladybird.symbols` | `ladybird-browser`, `desktop`; `cher`, `cher-cpu` | 18.4; 15.5 MB | 2.1; 1.8 MB | a person who reads a trap's stack; no program opens it |
| pictures in Pi's documentation | the 8 images with Pi | 2.5 MB | 1.7 MB | nothing (Pi's agent reads the text beside them) |

Filed already, and larger: the C compiler that Python brings (20261224-021703, 122 MB: here also `cyndi-sales`, `blender-flyover`) and the four faces of one font (20261224-021706, 59 MB: `cher`, `cher-cpu`, `cher-phone`, `terminal`, `workspace`).
`pi-agent`, `pi-local` and `dollyfile-studio` carry the compiler too, but on purpose: people build in them.

Not worth a change: manual pages (at most 0.1 MB outside Pi and the studio), headers and libraries elsewhere (under 7 MB in memory). The other images are clean.

SciPy shows the way for tests: its recipe installs without them, "17 MB" (`demos/python/Dollyfile-scipy:11`, `--tags=runtime,python-runtime,devel`).

## Ways to reconcile
Recommended, each in a recipe, no core change:
- **home-planner:** `COPY` the two commands and `/usr/share/ffmpeg` from the ffmpeg package in place of `INSTALL`. Rebuilds that image alone.
- **NumPy, Matplotlib:** SciPy's `install-args` line. **pandas** names `tests` among its folders without a tag, so its recipe removes `pandas/tests`. Rebuilds the packages on them.
- **`libpython3.14.a`:** a package of its own (`python-embed`), in the same rebuild as 20261224-021703, which touches the same recipe.
- **`ladybird.symbols`:** beside the image as a file of the site, or a package `ladybird-symbols`, when Ladybird is next built.

## Done when
`home-planner` is under 230 MB, and `python-data` is under 252 MB before the compiler is taken out (about 130 MB after), with their tests passing.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
