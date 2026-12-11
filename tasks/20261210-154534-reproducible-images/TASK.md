# Images reproducible across days: no build dates, times or random paths

- STATUS: OPEN
- PRIORITY: 300
- TAGS: build,reproducibility,0.1.11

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
