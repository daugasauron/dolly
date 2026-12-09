# Packages that are COPY views of a demo's build image: numpy, pandas, matplotlib, rust, cargo, llvm

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: audit,packages

From the audit of 2026-12-01 (`work/audit-1201/REPORT.md`, helper packages). Evidence:
`work/audit-1201-evidence/packages/package-kinds.tsv`, `packages.tsv`.

## What it is

Of 250 packages, 215 hold their own build from a pinned upstream source. The rest are data (13)
or views: a recipe with no build step that keeps files of another image.

- Core views, 9: `cc`, `core`, `dollyfile`, `make`, `libdolly-threads` (of `system-build`),
  `posix`, `ninja` (of `system-tools`), `zig` (of `zig-build`), `display` (a COPY of
  `ghostty-build`). `docs/dollyfile.md:352-356` states this shape for the core: "kept from the
  toolchain that builds them".
- Demo views of a build image, 12: `numpy`, `pandas`, `matplotlib`, `seaborn`, `python-dateutil`
  (COPY slices of `python-data-build`), `rust` and `cargo` (of `rust-build`), `llvm` (of
  `llvm-build`), `slopyard-game` and the three `*-game` packages.

The owner's measure: "a thin PACKAGE that is only a view of a demo's build image is a shortcut".
`demos/blender/Dollyfile-blender:58` builds NumPy again with a different link flag rather than
install the `numpy` view, which is what a view costs: a consumer that needs a variant cannot ask
the package for it.

## Why it is so

The owner asked on 2026-11-03 for one build image to COPY the Python data libraries from; they
build together (NumPy's headers, shared wheels) and take long. `packages-00`
(`tasks/20261117-123021-packages-00`) kept the views for builds that are expensive and
interdependent, and the docs allow COPY from an expensive builder. A view is still installable
alone (`amy install numpy`) and tested (`demos/packages.test.mjs`).

## The question

Does the rule against views hold for these, so that `numpy`, `pandas`, `matplotlib`, `rust`,
`cargo` and `llvm` each get their own build recipe, or are views of one expensive builder the
accepted form and the rule is about views that hide a demo's private build? For the core's nine
the docs already answer; say whether that answer stands.

## What would settle it

The owner's ruling. To inform it: build `numpy` alone from its sdist in a recipe FROM `python`
and compare the result with the slice (files, size, time); the audit did not.

## State, 1 December 2026: decided

The owner: "Split the python packages as you suggested, I want the long term correct solution
here. That goes for all packages not only these examples." Every package holds its own build;
a build image that needs one installs it instead of building it and handing out slices. Covers
the 12 demo views and the 9 core views of the list above, and the upstreams built more than once
(`20261201-093700-pkg-03`).

## Plan, 2 December 2026, 09:06 JST

Read from the recipes as they are (main `d8cac5e85`); nothing built yet. One rule throughout: a
package's recipe builds its upstream from the pinned source (or installs its pure-Python wheel,
which is that upstream's build), keeps its own files, and `INSTALL`s what it needs; a build image
that needs a package installs it. Order by what each touches, cheapest first; each lands in the
catalog round it is ready for, since every image it touches rebuilds.

1. **Python's data libraries** (`demos/python`, touches nothing of the seed). Today
   `python-data-build` builds 19 upstreams into `/opt/python-data/NAME` roots and five view
   packages `COPY` them. After: one package per upstream, its recipe `FROM` the system toolchain
   with `python` (and `meson`, `freetype`, `libjpeg-turbo`, `pkgconf` where it builds C), its
   source row and one `pip install --no-build-isolation --no-index` into `/`, its
   `site-packages` folders kept:
   - the PEP 517 build tools, each its own package, installed by the builds that use them:
     `meson-python`, `cython`, `pyproject-metadata`, `packaging`, `pybind11`, `setuptools`,
     `setuptools-scm`, `cppy`, `versioneer`;
   - built from source: `numpy`, `pandas`, `kiwisolver`, `contourpy` (its `werror` and
     build-directory settings move with it), `pillow` (its `LDFLAGS` and the libjpeg-turbo and
     Brotli licences), `matplotlib` (system FreeType, static, Qhull from Meson's package cache,
     the four licences), `markupsafe`;
   - wheels: `tzdata`, `python-dateutil`, `pyparsing`, `cycler`, `fonttools`, `seaborn`,
     `jinja2`, `et-xmlfile`, `openpyxl`, `tabulate`.
   `pandas` keeps today's contents by `INSTALL`ing `jinja2`, `openpyxl` and `tabulate`;
   `matplotlib` likewise its seven. `python-data-build` and its `FOLDER /opt/python-data` go;
   its final check (`import numpy, pandas, seaborn, matplotlib.pyplot`, a saved plot) moves to
   `demos/python/test/`. Consumers (`data-pi`, `python-data`, and each other) keep their rows.
   Blender keeps building its own NumPy: it is another binary (linked with
   `--dolly-cast-emulation` for Blender's Python), which is pkg-03's question, not a view.
2. **The games** (`slopyard-game` and the three `*-game` packages): each game's recipe becomes
   its package, the application `INSTALL`s it.
3. **`rust` and `cargo`** (`demos/rust`): `rust` is the recipe that builds rustc and its
   standard library (today `rust-build`'s first part), `cargo` builds Cargo with `rust`
   installed; `ladybird`, `spidermonkey`, `donna`, `rust-tools` keep their rows. Long builds
   (four rustc): in a round of their own or with arch-06-01, which changes Rust's libc patch.
4. **`llvm`**: after arch-06's seed switch (it touches `llvm-build`, which the pre-round builds
   now). `llvm` becomes the recipe that builds LLVM, Clang and LLD; `llvm-cc` installs it to link
   the seed compiler, and `llvm-build` goes.
5. **The core's nine** (`cc`, `core`, `dollyfile`, `make`, `libdolly-threads`, `posix`,
   `ninja`, `zig`, `display`): after arch-06 step 11, which rewrites `system-build`;
   `docs/dollyfile.md`'s "kept from the toolchain that builds them" changes with them.

Checks for each: `demos/packages.test.mjs`, the demo's own tests, and for the Python split, a
comparison of each package's files with today's slice (names and sizes), so that nothing is lost
or gained by accident.

## Step 1 done, 2 December 2026: Python's data libraries (branch pkg-02/python)

26 recipes in `demos/python`, one per upstream; `python-data-build` is gone. Each installs its
upstream by name from its pinned archive (`pip install --no-index --no-deps
--no-build-isolation --find-links /tmp NAME==VERSION`: by name, pip writes no `direct_url.json`
naming a `/tmp` path) and keeps its `site-packages` folders.
- Measured against `python-data-build`'s roots (every path and size of each
  `/opt/python-data/NAME`): the same files in all 19, but for two moves on purpose: the licences
  of what Matplotlib and Pillow link statically are in `/usr/share/licenses/matplotlib/` and
  `/usr/share/licenses/pillow/` (a package keeps only its own files, and these no longer collide
  with the `freetype` package's), and contourpy's root had a `direct_url.json` it no longer has.
- Found on the way: Pillow 13's `setup.py` imports pybind11, which `python-data-build`'s shared
  root happened to hold; `pillow` `USE`s `pybind11`.
- `data-pi` (an npm project, `demos/pi/data-pi`) pins the published 0.1.9 packages; its rows
  follow when it moves to 0.1.10's (`dolly-build init`), not in this branch.

## Step 2 done, 2 December 2026: the games (branch pkg-02/games)

Each game's package builds it; a toolchain that needs the game installs it.
- `classicube-game` compiles ClassiCube (its Makefile now writes `/usr/lib/classicube/classicube`);
  `classicube-build`, which nothing used, is gone. The package now keeps the licences of SDL2 and
  the nine X libraries it links statically, which the view lacked.
- Xonotic: `xonotic-engine` builds the SDL client and the dedicated server, `xonotic-data` holds
  the release's four archives (946 MB) and the fonts' notices, `xonotic-game` installs both with
  the launcher, and `xonotic-build` (where gmqcc rebuilds the game logic, as its test does) installs
  the engine beside the sources instead of compiling it. Engine and content apart: an engine change
  no longer copies the content again, and the development image does not hold it.
- 0 A.D.: `zero-ad-engine` is the package that builds pyrogenesis, with the licences of what it
  links in `/usr/share/licenses/zero-ad/`; `zero-ad-game` installs it and `zero-ad-data`. The
  SpiderMonkey probe moved beside the ENet and OpenAL ones in `zero-ad-deps`; the engine tests run
  on `default` with `amy install curl zero-ad-engine`. Cost: `zero-ad-data` keeps the engine tests'
  headless data and translated shaders (`/usr/share/zero-ad`, 36.5 MiB), which the game now
  installs with the content (`zero-ad` grew from 1842 to 1878 MiB); making them apart would unpack
  the 1.8 GB release twice.
- Slopyard: `slopyard-box3d` builds Box3D as the game links it (SIMD, pthreads) from an archive of
  its own build files; `slopyard-game` compiles the game; `slopyard-build`, where the tests compile,
  installs both (the test reads the compile line from `Dollyfile-slopyard-game`).
- Measured on the way: a package's `EXPORTS FOLDER` keeps that folder whole, files of packages it
  installs included (`xonotic-game` came out at 915 MB); the games export no folders now. Engines
  declare the modules they run with: a build admits its base's (`threads@0` from `system-tools`).

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 2 December. An audit finding not taken up.
