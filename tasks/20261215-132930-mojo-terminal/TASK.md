# The terminal in Mojo on aretha: full page or a /dev/win window, CPU+SIMD and GPU

- STATUS: CLOSED
- PRIORITY: 550
- TAGS: mojo,aretha,terminal,window-system

The owner, 15 December: "I'd like to just rewrite display.c completely into mojo with both CPU/GPU
paths and make it possible to run without window manager or with aretha."

Today programs/ghostty/display.c (1,277 lines of C) is the kernel's one resident plugin: libghostty-vt
plus stb_truetype rendering into display@0's frames.

Plan:
1. A terminal program in Mojo: libghostty-vt for the grid, a glyph atlas of masks (resident on the
   GPU), aretha draw lists for the dirty rows; full page through the display lease (or gpu@0's present)
   without a manager, a /dev/win window with one. A package, outside the core. Measured against today's
   terminal: input-to-shown latency, frame time, size, start time.

## State (17 December 2026, 06:00)

Built, in round/seed-10 (round 16's third run): the mojo-terminal package and the terminal image,
with synchronized output (mode 2026) and Slop's one-write prompt (the owner: "the kind of snappiness
all apps should have", 16 December). terminal-browser passes in Chrome and Firefox on aretha@0's
kernel (17 December 01:51). Left from the plan: the measurements against today's terminal
(input-to-shown latency, frame time, size, start time) on round 16's images.

## The owner, later on 15 December

"Actually.. keep display.c but I want to create this new way to render things in parallel so both can
coexist." So stage 2 is dropped: display.c stays the kernel's resident terminal and the core does not
depend on Mojo. The Mojo terminal is a second, coexisting way to render: an ordinary program (a
package), full page through the display lease or gpu@0's present, or a /dev/win window under a
manager, on aretha's CPU+SIMD and GPU paths.

## The owner on the terminal's feel (15-17 December)

- 15 Dec 08:04: "I'd like to see ghostty next with a true port to mojo through whitney."
- 15 Dec 12:37: "The terminal app you sent me is a bit laggy/slow when I spam stuff. Fixing that is
  highest priority. The terminal should be EXTREMELY snappy."
- 15 Dec 22:16: "If I jsut spam asdf + enter it is snappy but sometimes it flickers a bit, I think
  just spamming enter is enough to trigger the flicker. This is prio one." Fixed by synchronized
  output (mode 2026) and Slop's one-write prompt (fix/terminal-sync-output, in feature/cher-day
  8c4f1a7fa and round/seed-10); the owner, 16 Dec: "the kind of snappiness all apps should have".
- 17 Dec 09:20: in cher it is workspace 1 ("workspace 1 is terminal").

## It begins in aretha (lane B, approved 15 December)

- **Draws binned by tile, on both paths.** The managers' few dozen draws hide two costs that a
  terminal's do not:
  - the GPU kernel scans every draw for every pixel;
  - the CPU path checks each draw against every draw above it, in each damaged rectangle.
  A 200x60 redraw is about 12,000 glyph draws. So the host bins the draws by the 16x16 tiles they
  reach, once a frame, and both paths walk a tile's bin.
- **A mask draw names a sub-rectangle of its mask.** Then one glyph atlas, resident on the GPU,
  serves every glyph.
- Measured on both paths: a full 200x60 redraw and a one-line change.
- The seam for shared GPU surfaces (tasks/20261215-132928-shared-gpu-surfaces) stays open. A
  window's image that is a surface handle takes the place of its frame file, so the GPU path makes
  no copy.


## The terminal, 15 December (lane B, feature/aretha)

The owner: "ghostty next with a true port to mojo through whitney". `terminal` (demos/mojo-terminal,
the mojo-terminal package) is one program: a shell on a pty, libghostty-vt's terminal and render
state, whitney's window and font, aretha's two paths. It runs as a window under wm, phone-shell or
solo, the same binary: the `terminal` image is solo and it (the try-it /terminal/); cher starts it
among its windows, cher-phone has it as the first tile. Its glue in C (terminal.c, about 90 lines)
is what Mojo cannot say on every target: `environ`, the variadic ioctl and fcntl, and the structs
libghostty-vt takes by value.

What it does, as display.c does: keys through libghostty-vt's key encoder (legacy, the cursor keys'
application mode, kitty's protocol); the kernel terminal's colours; bold and italic faces; 16 MiB of
history and the wheel; a program's mouse reports; the primary button's selection (Shift even then,
Alt for a rectangle), copied to /dev/clip at its release; paste on the chords the page sends once
the text is in /dev/clip; Ctrl+= and Ctrl+- for the font's size; resize to the window. Its font is
whitney's: Iosevka Term Nerd Font Mono in four faces (whitney-fonts), then Noto Sans JP, Droid Sans
Fallback and Noto Emoji for what it lacks.

Measured against display.c (work/evidence-2026-12-15/mojo-terminal/terminal-measure.mjs): Chrome,
1280 by 800, typed through the page; keystroke to shown is a key's keydown to the next frame the page
paints, 40 keys 300 ms apart; `ls -R /usr` is from its Enter to its last frame:

| | display.c | Mojo terminal, CPU path | Mojo terminal, GPU path |
| --- | --- | --- | --- |
| keystroke to shown, median (95th) | 17.1 ms (45.3) | 21.5 ms (46.6) | 19.1 ms (34.0) |
| `ls -R /usr` | 2813 ms, 118 frames | 1178 ms, 13 frames | 268 ms, 4 frames |
| a frame painted, median (95th) | | 6.3 ms (110.8) | 9.5 ms (74.8) |
| size | 2,284,071 (libdisplay.so) | 1,676,245 (/usr/bin/terminal) | |

- The machine's load was about 45 (other lanes' browsers); the CPU runs headless, the GPU run headed
  on Xvfb :154 with the adapter.
- A keystroke costs about 4 ms more than display.c's on the CPU path: solo's hop and the scanout.
- The Mojo terminal draws a frame once the manager says the last is shown, and takes in all the
  output between: a screen of output ends far sooner.
- A frame painted whole (a scroll marks every row dirty) is its weak point: 111 ms on the CPU path in
  Wasm, 75 ms on the GPU path, where the rows go back through a readback into the frame file.

Then a scroll moves rows (aretha's `move`, whitney's window shows the moved rows): rows whose cells
are another row's from the last frame are moved within the window rather than drawn again, and rows
unchanged are not painted again. Measured again, three runs each, load 31 to 37
(`after-move/` in the evidence):

| | display.c | Mojo terminal, CPU path |
| --- | --- | --- |
| keystroke to shown, median of each run | 15.2, 17.7, 10.6 ms | 13.8, 12.5, 15.5 ms |
| its 95th percentile | 30.6, 28.4, 26.9 ms | 34.8, 29.1, 24.2 ms |
| `ls -R /usr` | 658, 453, 510 ms; 36, 24, 27 frames | 292, 468, 411 ms; 12, 13, 16 frames |
| a frame painted, median (95th) | | 1.7 to 2.3 ms (32 to 36) |

- The first measurement's `ls -R` (2813 ms for display.c) was the load's: a run alone says little here.
- Keystrokes are on par; a screen of output ends sooner, in half the frames or fewer.
- On the GPU path (headed, one run: 18.9 ms a keystroke, a frame 8.9 ms (159)) each frame still
  waits for the GPU and reads its rows back into the frame file: in Dolly the CPU path is the faster
  one until shared GPU surfaces take the readback away.

Next:
- Shared GPU surfaces take the readback away: the window's pixels stay on the GPU for the manager.
- Kitty's graphics protocol, which display.c draws (its images under and over the text).
- The page's theme reaches only the kernel's display driver (its mailbox); a program has no way to
  read it, so the terminal uses the defaults. A core question for a round: the palette as a file.
- Ctrl+V pastes here: with the lease the page takes every Ctrl+V as a paste and sends the chord after
  the text, so a program cannot read ^V (display.c reads it; its paste is Ctrl+Shift+V).

## Closed (18 December 2026, 18:59)

Done: the terminal in Mojo on aretha, in a window or the whole page, on the GPU and the CPU, cher's workspace 1; its test passes in both browsers.
