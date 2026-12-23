# A sandbox of one's own can go home as an npm project only if it avoids 27 of 39 tools

- STATUS: OPEN
- PRIORITY: 210
- TAGS: npm,packages,unlock

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** The composer promises that what was put together can be taken home: an npm project, `npm install`, `npm run build`, a page. The first one, made for sales reports with DuckDB and Typst, could not be installed: npm has neither.

**Measured.** Of the composer's 39 tools `config/npm-images.txt` lists 12: sqlite, pandas, matplotlib, seaborn, openpyxl, jq, pillow, python, cc, nvim, tmux, rclone. Not there, among others: duckdb, typst, ffmpeg, imagemagick, tesseract, poppler, scipy, blender, godot, rust, go, zig, typescript.

With tools that are there it works: sqlite, pandas and jq from this machine's copy of the 0.1.12 packages, in a network namespace with nothing but loopback: `npm install` 1.6 s, `npm run build` 79 s, then the page with Pi and SQLite, no request to anywhere else (`bash work/swarm/scratch-03/home-try.sh PROJECT NAME`; load about 48).

**Where.** `config/npm-images.txt` is kept by hand, 110 names. `scripts/package-npm.mjs` takes each name to its tarball.

**What it would unlock.** "Take it home" for every tool Dolly shows on its own page; an agent that writes a sandbox needn't know which half of the packages it may use.

**Ways to do it**
1. List the missing ones. No contract, no seed. The missing 27 bring 47 packages, 2.4 GB packed; without the language models, speech and Lean (lfm3, parakeet, lean, lean-meta, lean-std) 0.5 GB.
2. `dolly-build` takes a package npm lacks from a Dolly site's own directory, by the digest in the recipe's INSTALL row, as `amy` does in a session. One place for packages, npm for the tool alone; a build then needs that site.

**How to know it's done.** Every tool of `demos/compose/shelves.txt` in a project of its own is installed, built and started from the release's packages.
