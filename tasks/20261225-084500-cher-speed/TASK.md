# cher's speed: the start, a key to its picture, dragging and tiling

- STATUS: OPEN
- PRIORITY: 215
- TAGS: cher,whitney,performance

Branch `next/cher-speed`, from `next/cher`; the look and the controls are 20261225-080500-cher-as-a-newcomer's.

## The start

The released cher, Chrome on the card, 1600x900, an empty profile, 25 December, load 50 to 58: the first frame 3.1 to 4.8 s after
opening (three starts); an emulated phone, its renderer and GPU process running a quarter of the time: 8.6 s (one start). In a trace of
one start (first frame at 4.3 s) the runtime Worker fetches and unpacks the image from 0.5 s on; cher, bar and terminal take 0.2 s after it.

The image is 272 MB unpacked, 75 packed:

| | MB | |
| --- | --- | --- |
| Ladybird: program, ICU's data, symbols, fonts | 194 | out of the session on `next/cher`; enya fetches it |
| whitney's four font faces | 59 | 13.6, below |
| all else | 19 | |

**The fonts.** 39,000 of a face's 57,000 glyphs have no character: whitney never asks for them. `whitney-fonts` now holds
what the terminal's own font does (`scripts/fetch-iosevka.sh`, the same tool): every character and icon and what the default features
reach. 58.8 to 13.6 MB, the archive 20.0 to 7.0. whitney's own code (`glyphs.c`), run natively over both, gives the same boxes and coverage for all
18,160 characters of each face at 16 and 48 pixels: 0 different. Every whitney program also reads the regular face whole into its memory: 3.4 MB
instead of 14.4.

Open: pi-gpui and padu, which use the same package, have not been started with the new fonts, and the recipe has not been built in Dolly yet.

## Keys and dragging (the released cher, load 50 to 71, ms from the key's own time to the frame's report; the phone at a quarter of the processor time)

| | PC | phone |
| --- | --- | --- |
| a letter in the terminal, median of 15 | 15 to 17 | 43 |
| the leader's panel, of 8 | 11 to 12 | 38 |
| a letter in enya, of 6 | 15 | 43 |
| a title bar dragged, 5 s | a frame for each the page gets, 32 a second on this display | - |

## A window opened

A second terminal in the released cher: its first frame 189 ms after the key in a traced run, all of it there after 256 (one run). In that trace the terminal spends about 100 ms
reading its font: the 14.4 MB file into a list that doubles and is copied each time, 33.5 MB of memory at the end. whitney now reads a font at its size. Natively, median of three: 13.8 ms
before and 2.6 after for the old file, 1.7 and 0.4 for the new one, 3.4 MB of memory a program instead of 33.5. In Dolly not measured yet.

## The start, to cher's own picture

The first-frame times above, of the released image and the new one, are the console's first text. cher's own first picture on the GPU, 25 December, Chrome on the card, in turns, released image against
01's second (`serve-01-cher2`, served 9387), medians:

| | released | new | runs each, load |
| --- | --- | --- | --- |
| PC | 7.0 s | 4.4 s | 6, 59 to 72 |
| emulated phone, renderer and GPU process at a quarter of the time | 14.1 s | 7.1 s | 4, 59 to 71 |

The console's text stands about a second (PC) and 1.4 to 2.2 s (phone) before cher's picture. Where that goes, in one trace of the new image on a PC (load 60 to 70), from the image restored:

- 0.24 s until the start's first program runs: the terminal's module made ready 60 ms, the console's first picture painted 48 ms, a Worker for the program and its compiling the rest.
- 0.23 s for three programs one after the other (foreground, slop, cher): a Worker, compiling and instantiating each, 40 to 60 ms; the console painted once more, 31 ms.
- 0.3 s in cher until its first picture. 72 ms of it is the browser compiling one function, func 99, 115 KB of code: cher's loop with everything inlined into it, compiled whole when it is first
  called. The terminal has one of 40 KB, 13 ms. If parts of the loop were functions of their own the browser would compile only those that run; not tried, so no number for the gain.

## Ladybird on workspace 2 and ImGui on 3, first shown (`serve-01-cher2`, 25 December)

| | workspace 3, all fetched | workspace 2, its window |
| --- | --- | --- |
| PC, 2 runs, load 43 and 46 | 3.2 and 3.3 s | about 8 to 9 s |
| phone, 1 run each, load 55 and 53 | 8.3 s | between 25 and 30 s |
