# Every program on whitney writes the same dozen helpers, and C cannot do what Mojo can

- STATUS: CLOSED
- PRIORITY: 240
- TAGS: audit,whitney,unlock,design,phone,parked

## State
Found by reading, 24 December 2026, at main f238e231c (code as 069e5a4c0; the same on round/0.1.12). Not run: a comparison of sources. Nothing is changed. Compared with the programs on `swarm/apart` (590a361c8: light, live, play, splice, talk) and the `swarm/mojo-app-*` branches (strata, every-moment, time-block, every-byte, tunnel).

## The finding
**What Mojo has and `whitney.h` has not:** moving a part of the window (scrolling without drawing it again), more than one damaged rectangle, a clip for fills, images and text (only triangles take one), a line's width and height without drawing it,
bold and italic, a font of one's own, the scale in one call, and why something failed (C gets NULL or -1).

**What neither has, and who wrote it by hand:**

| Needed | Written again in |
| --- | --- |
| Sizes by the screen's scale | all ten: `px()` in talk, light, live, `sketch.h`, `hand.c`; `max(16 * scale // 1000, 14)` in the five Mojo ones |
| The scale before the first frame | `play.c:394-418` and `splice.c:443-460` read cher's own `/tmp/cher/scale`, or guess it from the first RESIZE |
| A line's width | talk, light, live: draw "0000000000" 200 pixels outside the window, divide by ten |
| Two fingers (`struct Finger`, pinch) | strata, every-moment, time-block, every-byte |
| When to draw, when to wait | all; `pace.mojo` is the same 57 lines in four, `room.mojo` the same 79 in three |
| Breaking text into lines | talk, light |
| A text field: caret, selection, clipboard | talk alone; the others have none |
| The colours | all, each its own list |

**The wheel is read in different units**, and once wrongly. A SCROLL record's action is 0 for pixels, 1 for lines. talk, light and live take 1 as three lines; time-block and every-byte divide pixels by 40. `strata.mojo:775` has it the wrong way round
(3 rows for a pixel, 0.05 for a line). whitney.h refers to tina.h for actions and gives no example.

**A phone's keyboard:** no program can ask for it when a text field is tapped; `git grep` finds no such call in tina, aretha or whitney. The user opens it with the page's Keyboard button (`docs/display.md:116-119`).

## Ways to reconcile
Recommended, by what it saves:
1. In `whitney.h` and Mojo alike: `whitney_scale`, with the first size and scale known after `whitney_open`; a line's width and height; a wheel in pixels whatever the driver sent.
2. In `whitney.h`, what Mojo already has: a clip for all draws, a move, several damaged rectangles, bold and italic. Each is a few lines in `abi.mojo`.
3. The phone's keyboard: a command to the manager ("keyboard 0|1") like `cursor`. Needs a decision, since the page must play along.
4. A small Mojo module beside whitney with the pace, the fingers and the house's colours, taken from the four programs that already share them by copying.
A text field and buttons: not yet. One program wrote one; wait for the second.
All rebuild whitney and what links it, no core (3 perhaps the page).

## Done when
One of the ten, in C and one in Mojo, is rewritten on 1 and 2 with none of the helpers named, and looks the same at scale 1 and 2.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
