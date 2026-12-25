# A finger that goes down before a program has drawn at its new size lands wrong

- STATUS: OPEN
- PRIORITY: 200
- TAGS: touch,display,contract

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

For the next version (the coordinator, 25 December: SDL's part is out of the unlock round). Found by R5 after sdl-cher was red once in three runs in Chrome.
The page's half of it goes into the unlock round (`round/touch-frame`).

**Measured** in Chrome, an emulated phone: an SDL window goes from 320 to 640 pixels wide, a finger goes down at 0.400 of the width.

| Moment | The page's canvas is | Read before the page's mend | Read with it |
|---|---|---|---|
| before the change | 320 | 0.400 | 0.400 |
| after it, the page shows the new frame | 640 | 0.400 | 0.400 |
| after it, the page's thread is busy | 320 | **0.200** | 0.400 |
| the program has its new size and has not drawn yet | 320 | **0.200** | **0.200** |
| the same, the page's thread is busy | 320 | **0.200** | **0.200** |

**Why the last two stay.** A finger's record is in pixels of the last frame. A program divides by, or compares with, its own window's size, which it changes
as soon as it is told of a resize. Between the two lies the time until its next frame: one frame for a game that draws all the time, as long as it takes for one
that loads first. Records it reads after its first new frame, but that were written before it, are wrong too.

**Who** (read in the sources of cef3b1bf9, not run, except SDL):

| Program side | What it does with the position | Wrong in that gap |
|---|---|---|
| SDL2 on the page (`demos/sdl2/SDL_dollyvideo.c`, `DollyPumpTouch`) | divides by the window's size | yes, measured with its window surface |
| SDL2 under cher (`DollyWinSendFinger`) | divides by the window's size; the record is in the window's pixels, from cher | the same division; when cher changes the size it counts in is not looked at |
| Godot (`display_server_dolly.cpp`, `read_touches`) | takes the pixels as they are | yes, against the layout of its new size |
| cher (`cher.mojo`, `touched`) | takes the pixels as they are, against its own layout | yes, after a turn of the phone until its next frame |
| tina's lease (`tina/leases.mojo`), so whitney's programs and the terminal alone on the page | hands the record on as it is | as the program that reads it |
| Xsdl and Blender | take no fingers: a tap is input@0's pointer | see below |

**The pointer too.** input@0's positions are measured by the page in the same way (`host/input/input.mjs`, `pushPointer`) and did not get the page's mend. A tap read as a
pointer, or a click just after a resize, can be wrong in rows 3 to 5. Read, not measured.

**gpu@0.** A program that closes and opens its surface to resize it has none until its first new frame; the Worker then takes the display's last frame, the terminal's
(R1, by reading). It was wrong in that gap before as well, by another factor.

**A finger that rests while the picture grows.** Its place in the picture really changes though nobody moved, and SDL makes a movement of it: a program that holds
the pointer and turns by the finger jumps once. Seen in sdl-cher without cher (`/tmp/fingers captured`): the page's row of buttons goes as the program takes the
fingers, and the picture grows from 2113 to 2202 pixels. The mouse then moves 44 or 45 pixels up or down where it should move sideways only.

Twelve rounds each in Chrome, 25 December, 13:19 to 13:28, load 73 to 95 (rounds in which the mouse jumped):

| The probe's fingers | Old page | With the page's mend |
|---|---|---|
| height worked out anew after the picture grew, as the test did (its finger really moves) | 1 | 8 |
| height fixed on the screen | 10 | 3, and one finger first read at 0.12 instead of 0.40 |
| go down once the canvas shows the program's frame at full size | 0 | 0 |

The first row is the test's own fault: the old page happened to hide its movement. The second is the one that counts. sdl-cher now waits as in the third, so no test
shows the jump any more. To see it again: put the fingers down as soon as the canvas is wider than 320, at a fixed height, and read the mouse's movement across and down.

A mouse the browser holds should not have this: its movement comes from the device, and input@0 passes that on (read, not measured). For a finger the movement has to be
the difference of two places in one and the same size, so it needs the size with each place as well.

**Not the answer:** SDL dividing by the size of the frame it set. It helps only programs that draw through SDL's window surface; Xonotic and 0 A.D. draw on gpu@0,
where SDL knows no frame.

**The answer to weigh:** the record carries the size it was measured in, so that a program divides by that, and takes a movement from two places in one size. It is touch@0's contract (`host/touch/touch.h`,
`dolly-touch-0.wat`), and input@0's if the pointer gets the same.

**What it rebuilds:** touch.h is part of the kernel's and libdolly-touch's sources, so the kernel and with it every image; then SDL2, Godot and tina have to use it.
A round of its own size: only together with other core changes.

**Done when** the two last rows read 0.400 and a resting finger moves no held pointer while the picture grows, in Chrome and Firefox. `demos/sdl2/test/sdl2-turn-browser.mjs` prints the fourth ("late") without checking it; it is checked then.
