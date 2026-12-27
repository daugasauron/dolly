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

### The whole of it, largest first

One trace each of the new image, 25 December, load about 70, served from this PC, so the line costs next to nothing. The traced starts took 3.0 s (PC) and 6.7 s (phone), less than the medians
above; the parts are the traces', not scaled. "Download" is the wait for the server and the browser, not a visitor's line.

| phone, s | | PC, s | |
| --- | --- | --- | --- |
| 1.9 | the page and its scripts until the first pack is asked for: 1.0 the page's 75 files and 23 descriptions, 0.9 the runtime Worker, which asks for them again | 1.2 | the same |
| 1.2 | the packs, 12 files, 15 MB, unpacked as they come | 0.6 | the same |
| 1.2 | cher's kernels made and its first picture drawn: 38 KB of WGSL, the fill and the present | 0.35 | the same |
| 1.1 | the first program (0.6: the terminal's module, the console painted, a Worker), then foreground and slop (0.5) | 0.35 | the same |
| 0.7 | the image written into memory after the last pack | 0.25 | the same |
| 0.6 | cher itself until it first draws, 0.26 of it the browser compiling its code | 0.2 | the same |

Compiling runs beside most rows and is not one of its own: functions compiled when first called took 0.71 s of the phone's 6.7, all programs and the kernel together.

**One script for the page and one for the Worker does not help.** The first row looked like the place to save, about 1 s by an estimate, since page and Worker each ask for about 100 small files. A prototype
(esbuild over the sources, outside the tree) says otherwise. Medians to the first pack asked for, and to cher's own picture; Chrome on the card, in turns, a published version's headers, HTTP/2,
compressed, 25 December. These starts are quicker than the ones above: the load was lower, and there the server had the browser ask again for every file.

| scripts | requests before the first pack | PC, 7 runs, load about 54: pack, picture | phone, 5 runs, load 50 to 55: pack, picture |
| --- | --- | --- | --- |
| as they are, all named in the page | 100 | 1.10, 2.28 s | 1.52, 4.58 s |
| shared pieces, a provider a file | 50 | 1.02, 2.16 s | 1.69, 4.62 s |
| one a side | 20 | 0.89, 2.22 s | 1.53, 4.45 s |

The phone's runs spread by 2 s (3.5 to 5.9), more than any difference here. The names in the page have the files come side by side already. Not built; not measured in Firefox, WebKit or over a slow line.

## Ladybird on workspace 2 and ImGui on 3, first shown (`serve-01-cher2`, 25 December)

| | workspace 3, all fetched | workspace 2, its window |
| --- | --- | --- |
| PC, 2 runs, load 43 and 46 | 3.2 and 3.3 s | about 8 to 9 s |
| phone, 1 run each, load 55 and 53 | 8.3 s | between 25 and 30 s |
