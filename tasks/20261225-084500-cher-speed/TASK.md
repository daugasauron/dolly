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
