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
