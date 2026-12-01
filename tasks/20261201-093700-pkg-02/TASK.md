# Packages that are COPY views of a demo's build image: numpy, pandas, matplotlib, rust, cargo, llvm

- STATUS: OPEN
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
