# shakira: windows in space

- STATUS: OPEN
- PRIORITY: 50
- TAGS: cher,gpu,desktop

## State

24 December 2026, branch `swarm/wm-3d`. Seen natively; the image is built in Dolly, whose compiler takes the kernel for WebGPU.
Its first run in a browser had not come through when this was written.

## What it is

A window manager whose windows hang in a dark room with a wet floor. It begins as an ordinary flat desktop. A drag on the desktop tips it
into the room. A window is carried, thrown, turned, bent by its flight, made of glass; its program runs on and answers the
pointer or the finger where the bent sheet shows it, because the picture is drawn and the finger is looked up by the one function (`hit` in
`demos/shakira/sheet.mojo`). In Mojo on cher's and tina's sources, one kernel a pixel, no triangle.

What else is in it:

- a window's past: copies of its picture, one whenever it changed and three seconds went by, six at most, stand behind it; one is pulled forward;
- a row of windows on their feet on the floor: knock the first and they fall against each other;
- a window thrown up lands on the far wall;
- any program may bend any window, by a file of 25 by 17 heights (`bend.c` does: a flag, a roll, rain);
- a window may be a door: its program draws the whole screen from the room's eye, with depth, and the eye walks through, the other windows with it.

## Try it

```sh
npm run image -- shakira
npm run serve    # /shakira/
```

Drag the desktop. The leader is `` ` ``: Space room or desktop, 1-9 a window before you, a the arc, s cards, r the row, p the past, g glass, e the
door, t a terminal. Fingers: two turn and near the room; the page's bar has space, cards, past, next.

## Numbers

Native (RTX 5070 with CUDA, the PC busy with other work): 0.29 ms a frame at 1920x1080 for the first version; 1.0 to 2.9 ms at 2560x1440 with
glass, mirrors, the windows' light and the haze. A point of a bent sheet is found again within 0.0002 pixels of where it is seen
(`test/play.mojo`). In a browser: none yet.

## Not there

- A game's picture (SDL's window) goes up from the CPU each frame; only surfaces of the graphics card are copied on the card.
- The door has been seen with a still of a canyon only, not with a running program.
- The phone's tilt: Dolly gives none (`swarm/motion-0` has a design).
