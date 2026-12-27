# The terminal scrolls by whole rows and drops a finger's fling

- STATUS: OPEN
- PRIORITY: 200
- TAGS: terminal,touch,smooth

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

The owner, 25 December: "Things should be smooth and feel native, the smallest lags are problematib".

**What it needs.** `programs/ghostty/display.c`, the terminal's plugin: `02-the-terminal-scrolls-by-pixels.patch` beside this file (applies to round/unlock 2e8049f89).

- The viewport's place is kept in thousandths of a pixel, so a touchpad and a finger move the text by what they moved. Today it jumps by a row.
- A key typed or text pasted while scrolled up returns to the last row, as in Ghostty itself. Today the typing isn't seen.
- A frame is filled by copies of a row instead of pixel by pixel.

**What it rebuilds.** `ghostty-build` (its own build is about 115 s) and the 18 recipes that copy from it or stand on one that does: `display`, `cyndi`, `mojo-terminal`, `pi-pane` and theirs. No seed, no libc.

**Measured** on the PC under load, 60 Hz, with the plugin compiled in a tab and put in place of the image's; to be measured again on a quiet PC (`scratch-02/term/quiet.sh`). "Still" is the share of screen refreshes during a steady scroll at which the text had not moved.

| | today | with it |
|---|---|---|
| Chrome, touchpad: refreshes still | 138 of 149 | 10 of 118 |
| Chrome, touchpad: how far the text is from the finger | 32 to 58 px | 6 px at most |
| Firefox, touchpad: refreshes still | not measured the same way | 37 of 146, 4 px at most |
| Chrome, phone, finger: refreshes still | 144 of 147 | 13 of 113 |
| Chrome, phone, finger: distance | 145 px | 8 px |
| Drawing one frame at a phone's 3x | 8 to 11 ms (whole rows copied, pixel fill) | 2.5 to 5 ms |

The page's half (drawing in the frame that paints, the fling after a finger is lifted) is on `next/terminal-smooth` and needs no rebuild; without this patch it helps typing and resizing, not the steps of a scroll.

**Beside it, not in the patch.**

- `DOLLY_DISPLAY_MAX_HEIGHT` is 2304: a 390x844 phone at 3x wants 2532 rows, so the terminal stands between two bars of about 110 pixels.
- Pi redraws its whole screen while it answers, 94 to 120 ms a picture, 268 ms at worst. That is Pi in Janis, no terminal work mends it.
