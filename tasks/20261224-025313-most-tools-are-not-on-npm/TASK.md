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

## Proposal, 25 December: which go first

Nine tools, and four packages their recipes INSTALL that npm lacks too: 13 names, 118 MB. The order is a judgement of what an agent's sandbox
misses first. Publishing them is the owner's. Sizes: each package's own packs, compressed, read from images on this disk, which come from
different trees (ffmpeg, zlib: tree-gate; scipy, typescript: tree-09; the rest: serve-03-forest2). None was packed for npm or tried in a sandbox.

| Tool | For | MB | Also needs |
| --- | --- | --- | --- |
| poppler | read PDFs | 15.6 | |
| duckdb | questions of CSV and Parquet | 13.9 | expat 0.1, zlib 0.1 |
| typst | write PDFs | 18.7 | noto-sans-jp 7.9 |
| imagemagick | change pictures | 2.5 | |
| ffmpeg | cut and convert video and sound | 25.5 | zlib |
| tesseract | read text off a scan | 11.6 | |
| scipy | statistics, fits | 16.5 | |
| typescript | check and compile TypeScript | 5.2 | |
| zip | pack files | 0.2 | unzip 0.2 |

If only some go: poppler, duckdb, typst, imagemagick, zip.
