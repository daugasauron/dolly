# shakira: windows in space

- STATUS: OPEN
- PRIORITY: 50
- TAGS: cher,gpu,desktop

## State

24 December 2026, branch `swarm/wm-3d`. Played through in Chrome 156 on this PC's card at 2560x1440 (`test/shakira-browser.mjs`): the desktop
tipped into the room, typing into a turned terminal, a line drawn on a turned page within 1.2 pixels of the pointer, glass, cards, the shelf,
a window behind the seat and the turn round to it, a window that breaks as it is closed, a window on the wall with the eye before it, the
fire, and a shell taken out onto the terrace and typed into there. Not yet run: Firefox, a phone's size in a browser.

## What it is

A window manager whose windows hang in a room at night: a floor of oiled oak that mirrors, concrete walls the windows light up, and a wall
of glass to the sea, a moon and a town on the far shore. It begins as an ordinary flat desktop. A drag on the desktop tips it
into the room. A window is carried, thrown, turned, bent by its flight, made of glass; its program runs on and answers the
pointer or the finger where the bent sheet shows it, because the picture is drawn and the finger is looked up by the one function (`hit` in
`demos/shakira/sheet.mojo`). In Mojo on cher's and tina's sources, one kernel a pixel, no triangle.

What else is in it:

- a window's past: copies of its picture, one whenever it changed and three seconds went by, six at most, stand behind it; one is pulled forward;
- a row of windows on their feet on the floor: knock the first and they fall against each other;
- a window thrown up lands on the far wall, thrown to a side it hangs on that wall, thrown down it lies on the floor, on those that lie there;
- a window hung on a wall is gone to: the eye stands straight before it, and it keeps the keys;
- a terrace behind the glass, over the sea: the front window is carried out there; evening with a low sun, or night;
- a shelf on the floor before the seat, and a second side of the room behind it, with a fire in the wall;
- any program may bend any window, by a file of 25 by 17 heights (`bend.c` does: a flag, a roll, rain);
- a window may be a door: its program draws the whole screen from the room's eye, with depth, and the eye walks through, the other windows with it.

## Try it

```sh
npm run image -- shakira
npm run serve    # /shakira/
```

Drag the desktop. The leader is `` ` ``: Space room or desktop, 1-9 a window before you, a the arc, s cards, r the row, p the past, g glass, e the
door, w onto a wall, x out onto the terrace, o evening or night, h back before you, l onto the floor, d the shelf, B behind the seat, b turn round to the fire, t a terminal. Fingers: two turn and near the room; the page's bar has space, cards, past, next.

## Numbers

- The kernel in Chrome at 2560x1440: 22.4 ms a frame as Mojo prints it, 1.8 ms with ifs and loops in place of its block number (`plain.c`),
  the picture equal in every byte (`work/swarm/needs/01-wgsl-loop-of-blocks.md`). That is the kernel before the room had walls.
- The start, one run on 24 December: the first picture, a flat desktop still without its programs, 4.0 s after the page was opened, and the
  room's kernels compiled 8.0 s after shakira began. They are compiled by a process of its own (`shakira --compile`) once that picture is
  shown; begun with the window manager they held it up: nothing was drawn at 14 s.
- Key to picture: the terminal without the room 13 to 16 ms. The times for the room taken before the key test was mended (dfc161841) are
  withdrawn: it went to window 4, which is not the shell since there are five programs, and took any yellow block for the cursor.
- A point of a bent sheet is found again within 0.0002 pixels of where it is seen (`test/play.mojo`, natively).

## Not there

- A game's picture (SDL's window) goes up from the CPU each frame; only surfaces of the graphics card are copied on the card.
- The door has been seen with a still of a canyon only, not with a running program.
- The phone's tilt: Dolly gives none (`swarm/motion-0` has a design).
