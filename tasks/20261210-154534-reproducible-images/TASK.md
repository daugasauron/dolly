# Images reproducible across days: no build dates, times or random paths

- STATUS: CLOSED
- PRIORITY: 300
- TAGS: build,reproducibility,0.1.11

## Closed, 15 December 2026

Done: fix/reproducible-images merged for round 11g (582a7516c), 20 images byte-identical across a
397-day shift and opposite zones, and `npm run image -- ps --reproducible` builds again on another
day in another zone. Round 11n passed every stage on it (c9fb364ae).

## Decisions (11 December, 05:20)

- **Queued for the next round's batch.** The branch rebuilds about 60 images, among them the
  libjpeg-turbo and qtbase cascades (GTK apps, Blender, Ladybird) and the desktop. It is verified
  by its targeted builds. It merges into main right before that round starts, not on its own.
- **The engine-wide SOURCE_DATE_EPOCH (core/source-date-epoch, 7b0b40afb) is not taken.** The
  per-recipe fixes suffice, and the change would rebuild every image. The branch is deleted.
- Evidence (the pass scripts and logs): work/evidence-2026-12-11/reproducible-images/.

## State (2026-12-11 05:00, lane A, branch fix/reproducible-images)

Fixed per recipe and verified (`a5f88829c`, pins `48786aa4c` and `6352b8d7e`); left: merging, and
the 23 dependents rebuild with libjpeg-turbo's new pin in the next round.

Verified in work/repro-build (fix/reproducible-images-build, 11b's images), each image built
twice, the second time 397 days, 1 h, 1 min and 1 s later on the build's clock and 26 hours east
(Etc/GMT+12, then Pacific/Kiritimati): libjpeg-turbo, zip, unzip, geany, wabt,
wordcraft-handbook, qtbase, contourpy, zig-llvm, codex and blender came out byte-identical
(snapshot digests 6d6b9bc6, 4ff8dc1c, 03459019, 1466529c, 0976f291, 5352d11f, e870aacc,
72d685e3, 4fed9e5a, c662f19c, 0f7bd050). In them: "build 19800102", "Jan  2 1980", a man page
footer without a date, 1980-01-02T00:00:00Z in the handbook, gzip MTIME 0, `/tmp/contourpy-1.4.0`,
Zig manifests with inode and time 0, codex's `leftright`, NumPy .pyc dated 315619200.
geany, qtbase and blender were built against the cascade the fixed libjpeg-turbo rebuilt, which a
third pass on the moved clock rebuilt byte-identical too: libtiff, gtk-build, openimageio,
blender-deps, gtk3, gtk-runtime, librsvg2.40, shared-mime-info, adwaita-icon-theme-legacy. Of the
34, the other 20 (codex-agent, qt-check and libjpeg's linkers) were not rebuilt: what differed in
them was codex's binary, QtCore's gzip header or libjpeg's string. zig-llvm's browser test passes in Chrome and Firefox against the
rebuilt package: Zig compiles neither its maker nor its translator again.

The check, end to end: `npm run image -- ps --reproducible` passes; a probe image whose step
writes `ctime(time(NULL))` into a kept file fails with "cold-2 snapshot differs from cold-1".

Causes and fixes:

| Images | Cause | Fix |
| --- | --- | --- |
| libjpeg-turbo and the 22 that link it | `string(TIMESTAMP ...)` at configure (CMakeLists.txt:91) | `SOURCE_DATE_EPOCH=315619200` on its configure |
| zip, unzip, geany | `__DATE__` (zip unix.c:1024, geany about.c, libmain.c) | `SOURCE_DATE_EPOCH` on their compile; cc passes it to cc1 |
| qtbase, qt-check | the gzip header's MTIME of QtCore's MIME database (CMake's `file(ARCHIVE_CREATE)`, QtCompressMimeDatabase.cmake) | `SOURCE_DATE_EPOCH` on its build: CMake then writes no time |
| wabt | `.Dd $Mdocdate$`, which mandoc formats as today | pages formatted with `.Dd` (no date) |
| wordcraft-handbook | `stamp_save` writes `now` into docProps/core.xml | created and modified rewritten to 1980-01-02 with zip and unzip (INSTALLed: an APPLICATION cannot USE) |
| contourpy | pip's `pip-install-*/contourpy_*` source directory in `_build_config.py` | built from `/tmp/contourpy-1.4.0` |
| zig-llvm | not a date: each cache manifest records the source's inode, which is WasmFS's heap address of the file | sources dated 2099 before the setup: Zig records time and inode 0 for a file not yet past (`isProblematicTimestamp`) and checks it by contents, as a session already does |
| codex, codex-agent | not a date: i18n-embed-fl's `fl!` emits a message's arguments in a `HashMap`'s order, seeded at random (age's `left`/`right`) | crate patch sorting them (`demos/codex/config/i18n-embed-fl.patch`) |
| blender (besides libjpeg) | NumPy's .pyc record the build's time of their sources | Blender's tree dated 1980-01-02 (UTC) before the checks compile them |

emacs-gtk's 1-byte longer binary and its pdmp follow libjpeg's string, which moved in the merged
strings; pillow's RECORD follows its .so.

315619200 is 1980-01-02, the time every image file has in a session (kernel/system-snapshot.c).

The check: `--reproducible`'s cold-2 runs 397 days, 1 h, 1 min and 1 s later and 26 hours east
(`Etc/GMT+12`, then `Pacific/Kiritimati`): `DOLLY_BUILD_CLOCK_SHIFT` moves `Date.now` in every
script the build's server serves; Chrome's Workers take the zone from `TZ` (checked).

Builds see the browser's time zone (`handOverTimeZone` runs in the kernel phase). The toolchain
bases (system-build, tools-build, cmake-build, gtk-build…) have no zoneinfo, so musl reads it as
UTC there, but `system` and every image that installs `core` (tzdata) have it: those builds run in
the builder's zone, which the check now varies.

A scan of all 343 of 11b's images (work/night-1201/dist; two model packs over 1.5 GiB skipped) for
9-11 December 2026 as text (day and month formats, epoch seconds) and in gzip, ZIP and .pyc
headers finds only the causes above: libjpeg's string in its 22 linkers and in donna, cyndi-sales
and desktop; QtCore's gzip header in qt-check and Ladybird (its Qt build); zip, unzip, geany,
wabt; NumPy's .pyc in blender and blender-flyover. Nothing month-level.

A core alternative is on `core/source-date-epoch` (`bb774ffd4`): the engine sets
`SOURCE_DATE_EPOCH=315619200` for every build step and five recipes drop their own. It rebuilds
every image and is unverified. Per the coordinator (11 December): the per-recipe fixes alone make
the 34 reproducible, so they are preferred.

## Seen (rebuild-only-changed, 11 December)

Lane A compared rounds 11a and 11b, built a day apart. Of the 293 images whose recipes did not change:
- 230 are byte-identical;
- 29 differ only by the two changed files every build runs (`/bin/dollyfile` and the seed compiler);
- 34 differ in their own output.

The 34:

| Images | Why |
| --- | --- |
| 23: libjpeg-turbo and everything linking it (GTK apps, Ladybird, Blender, Xonotic, Pillow, Poppler and others) | Its CMake writes the build date into `libjpeg.a` |
| `zip`, `unzip`, `geany` | They embed the compile date |
| `wabt` | Its manual pages carry the day they were formatted |
| `wordcraft-handbook` | Its docx carries created and modified times |
| `qtbase`, `qt-check` | A timestamp in seconds in `libQt6Core.a` |
| `contourpy` | It records pip's random temporary directory |
| `zig-llvm` | Zig's cache files are kept in the image |
| `codex`, `codex-agent` | One binary, 47 bytes apart; the cause is not found |

The `--reproducible` check builds twice on the same day, so it cannot catch any of this.
Evidence: `work/evidence-2026-12-10/lanea/` (compare-full.txt, why-all.txt, diff-all.txt).

## Work

- Prefer one general fix: the build sets `SOURCE_DATE_EPOCH` from a fixed value, such as the
  recipe's or the source's date. CMake, the compile date and most formatters read it. Find where
  it belongs, and weigh the impact first (AGENTS.md "Changing the core"):
  - if the fix is in the Dollyfile engine or `system-build`'s environment, it is a core change
    for core/next;
  - if it is per recipe, it rebuilds only its images.
- Fix the rest per recipe:
  - fixed dates in the manual pages and the docx;
  - no random temporary paths in what pip records;
  - no caches kept in an image;
  - find codex's 47 bytes.
- Verify with targeted builds: each affected image built on two different days, or with the clock
  moved, must be byte-identical. Extend `--reproducible` so it catches dates, such as a second
  build with a different clock.

## Done when

- The 34 images are byte-identical across two builds on different days (or with different clocks).
- The reproducibility check catches a date or a random path.
