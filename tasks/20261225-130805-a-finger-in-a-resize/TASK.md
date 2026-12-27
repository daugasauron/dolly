# A finger that goes down before a program has drawn at its new size lands wrong

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: touch,display,contract,parked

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

# The design (R5, 25 December, 13:50; on paper, nothing written or built)

**In one line:** touch@0 says where a finger is, and how far it moved, as shares of the picture, and no longer in pixels of a frame. A program multiplies by its own size.

This corrects "The answer to weigh" above. A size in the record mends the place, not the movement: a resting finger is at 1100 of 2113 pixels and then at 1100 of 2202, and
nothing in two such records says whether the finger moved or the picture grew. Only the page knows, because it has the finger's place on the screen.

### 1. The record

| Field | Now | Then |
|---|---|---|
| x, y | pixels of the frame last published | the place as a share of the picture; `DOLLY_TOUCH_WHOLE` (1 << 24) is its whole width or height |
| dx, dy | not there | how far the finger moved since its record before, in the same shares; zero in a down |
| the rest | | unchanged |

- The page works dx and dy out from two places on the screen, both measured in the picture as it is now. So a resting finger has 0 whatever the picture does. The movement of
  records dropped for lack of room is added to the finger's next one.
- 32 bits hold 128 pictures to each side, so a finger that leaves the canvas still fits. One share is under a hundredth of a pixel up to 160,000 pixels.
- The record grows from 32 to 40 bytes, the mailbox by 4 KiB. A press keeps its labels word in x.
- **The version stays touch@0**, as with its earlier changes. A program carries the contract's digest, and the page admits only its own: an old program is refused by name at its start,
  it doesn't read wrong numbers. No compatibility layer.

**input@0's pointer:** the same shape fits. Its movement is already a record of its own (POINTER_MOTION, from the device), so only POINTER's x and y would become shares, with no
new field. But about ten programs read them, besides the terminal (Blender, Craft's winit, raylib, Godot, GTK 3 and 4, Qt, SDL2, tina, Wine), x11-window and pi-pane write such records, and nobody has measured a fault there. I would
first run the same row with a mouse and with a tap on today's images: red, and it goes into the same round; green, and it stays as it is.

**Weighed and left out**
- *Width and height in the record:* also 40 bytes, and doesn't solve the movement.
- *Pixels of the canvas, with its size told in the same stream:* needs no new field, but every program that draws smaller than the canvas would have to work out the black edges itself.

### 2. Who changes (lines estimated from the source of ac664f58d)

| Place | What | Lines |
|---|---|---|
| `host/touch/dolly-touch-0.wat`, `touch.h` | the two meanings, two fields, the constant, moved offsets | 25 |
| `host/touch/touch.mjs` | shares and movement on the page, movement of dropped records in the Worker | +20, -10 |
| `host/modules.mjs`, `host/display/display.mjs`, `host/gpu/gpu.mjs` | this round's mend goes: the Worker needs no frame size any more | -15 |
| `host/touch/kernel.c`, `client.c` | nothing by reading: they copy whole records | 0 |
| SDL2 (`DollyPumpTouch`, `DollySendTouchMotion`) | share to SDL's fraction; the held pointer moves by dx, dy | 15 |
| Godot (`read_touches`) | times its window's size; the drag's relative from dx, dy | 6 |
| raylib (`Dollyfile-raylib`) | times its screen's size | 4 |
| tina (`leases.mojo`) and its readers, cher first | two fields; times the screen's size where a finger is read | 15 |
| Tests: `touch-ring.test.mjs`, `fixtures/touch.c`, `sdl2-turn`, `docs` | | 40 |

Programs under cher change nothing: cher writes a finger into the window's own events in the window's pixels, and the window's new size is an event in the same queue, before it. By
reading; one row checks it.

**What it rebuilds:** the kernel, so every image. Only in a round that is due anyway.

### 3. The perimeter

Nothing gets looser. The page and its Worker write shares and movements, computed from the browser's own events and layout. Nothing new comes from the userspace, and one thing less is
read from it: the size of the frame last published, which this round's mend takes from the display's words and gpu@0's status. The program learns no more than now: a finger's
movement follows from its places. `docs/browser-boundary.md` keeps its line for touch@0.

### 4. The proof

1. Without an image: the ring's unit tests (record layout, movement summed over dropped records, zero at a down), and the page's arithmetic with a picture that grows, shrinks, has black edges and is
   shown by a busy page.
2. In Chrome and Firefox, on images of the round: `sdl2-turn`'s row "the program has not drawn yet" at 0.400 and checked, all its other rows as now, on SDL's surface and on gpu@0.
3. A resting finger while the picture grows, the pointer held: the mouse's movement across and down is 0 in 12 of 12 rounds (now 8 of 12 with the mend, 2 of 12 before it).
4. The same two under cher, and Godot's own touch test.
5. Every touch test there is, once a browser, since a program left out would put every finger in the top left corner. That fails loudly, not now and then.

# Written (branch `next/touch-share`, 81dd31b00, on round/unlock; the coordinator agreed on 25 December)

It waits for the next core round. No image has been built from it and no browser has run it.

- The contract's words are in `host/touch/dolly-touch-0.wat`. A share is a whole number, 1 << 24 the picture's whole side: a pixel of 7680 is 2,184 shares. The picture is the frame without the
  page's borders; a finger outside it has a place below 0 or above the whole.
- No rounding has to be carried on: the page rounds both ends of a movement as places, so while the picture keeps its size the movements add up to exactly the change of the place.
- A dropped move's movement is in the finger's next move or up. A down and a cancel move by zero, and a cancel's place says nothing.
- Unit tests, nine of nine (`test/touch-ring.test.mjs`): a resting finger while the picture grows, a drag across a growth, a hundred tiny moves, a full queue, borders and outside, a cancel and a
  return. The kernel's part, SDL2's and the test programs pass a native compiler's syntax check, and tina's conversion ran natively. Godot's, raylib's and cher's lines are not compiled.
- `sdl2-turn` now checks the row "late" and has a new one, a finger held through the change with the mouse held.

**The pointer's contract waits, on its own branch** (`next/pointer-share`, 3e4d9afa5); touch@0's part is `next/touch-share`, up to 07c09f835, and goes without it. The same row with a mouse, and with a finger that is the pointer (`SDL_DOLLY_TOUCH=0`), on wave 2's images and the page before the mend, one play a
browser on the card, load about 90. The mend that is in the round covers fingers of touch@0 only, not the pointer:

| Second click, right at 0.400, 0.250 | Chrome | Firefox |
|---|---|---|
| once the page shows the new frame, surface and gpu@0 | 0.400, 0.250 | 0.400, 0.250 |
| while the page is busy, surface and gpu@0 | 0.200, 0.167 | 0.200, 0.167 |
| busy from before the first frame | 0.677, 0.997 | 0.258, 0.583 |
| the program has not drawn at its new size yet | 0.200, 0.167 | 0.200, 0.167 |

Mouse and finger gave the same numbers. A pointer record's x and y are now shares of the picture (`DOLLY_INPUT_WHOLE`, `dolly_input_pixel` and `dolly_input_share` in `input.h`), 0 left of it or above it as
before. Its readers: the terminal, SDL2, raylib, Godot, Blender, GTK 3 and 4, Qt, Wine, winit (Craft), tina with cher; its writers: `x11-window`, `pi-pane`. Relative motion and the wheel are as they were.
Checked without an image: every pixel of the sizes tried up to 9,000 comes back exactly; the input ring's six tests; SDL2, raylib, `x11-window` and the fixtures by a compiler; tina, solo and the phone shell built
natively, cher type-checked. Since then compiled alone, types and syntax: GTK 3 and 4, Qt, Wine, Blender, Godot
and winit against their own sources with the host's compilers, the terminal's `display.c` and `pi-pane` for wasm64. cher itself still stops at the unrelated `mkdir` conflict. Nothing linked, nothing run.
Two readers more came with round/next-core and are not converted (R3): `Stage.drag` in tina's `stage.mojo` reads /dev/input itself, so it builds and reads wrong without an error; `windfield.mojo` stops at the compiler.
`sdl2-turn` has
the rows with a mouse too.

Writing raylib's drag found a fault of 81dd31b00: a finger's mouse position was the share itself. Mended in 07c09f835.

**The page's half, for the pointer too** (`round/pointer-frame`, 1b46254ef, on c1c5c084c): the Worker places a click in the frame last published, as it does a finger. No contract, reader or image changes.
Played on `next/touch-row` with the same page files, one run a browser on the card: shown, busy (surface and gpu@0) and open read 0.400, 0.250 in Chrome and Firefox, mouse and finger; "late" still reads 0.200, 0.167.

**Decided 25 December (coordinator): the page's half goes into round/next-core, and the pointer's shares stay out.** It is `next/pointer-frame` (d9d4fd8a4, 1b46254ef merged onto b9e2f8872). It is not in the unlock round, whose page
is proven already. 1b46254ef alone would mend nothing there: touch@0's shares had taken the size of the last frame out of the Worker, so display@0 and gpu@0 tell it again, as they do in the unlock round.

Why the shares stay out: they gain one case only, below, and every reader has to change for it; one of them, `Stage.drag` in tina's `stage.mojo`, would build and be wrong without an error. `next/pointer-share` stays as a branch.

**Known limit:** a click while a program has taken a new size and has not drawn at it yet lands at the old frame's pixel. Its test is `test/new-size-click.mjs` on `next/pointer-share`, not in the suite. Red as meant on 25 December in Chrome and Firefox: 512, 180 read in place of 256, 90 (7a4378aaf);
`sdl2-turn` showed the same case red (0.200, 0.167) in both browsers. For a finger, touch@0's shares mend it.

**Open:** `sdl2-turn` on round/next-core with this branch, on its own images, in both browsers and more than once; until then the merge does not count. The finger's row (`test/new-size-browser.mjs`, not committed)
goes in once it is green on that kernel.

**Still to do in the round:** the pins, then points 2 to 5 of the proof.

**Decided 25 December (coordinator):** yes to shares with movement for touch@0, on a branch with unit tests, for the next core round together with the kernel's other branches. The pointer joins only if the same row is red with a mouse.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
