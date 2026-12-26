# A program alone on its page that goes from the graphics card back to rows keeps its last card picture

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: cher,gpu,display,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** The jumping jack draws its king through the graphics card and an empty sheet of paper in plain rows. Alone on its page, a press on New leaves the king standing; what is drawn shows only after Play.

**Measured** (24 December, Chrome on the PC at 1600x900 and its phone emulation; also in the copy of the day before)
- 8 seconds after New the king is still there. The program works on: the drawing appears after Play.
- 4 seconds after New the page's `gpu-display` canvas is still displayed, above the ordinary `display`.
- Not shown: whether the paper is really underneath.

**Where** (read) `demos/cher/solo.mojo`, the branch taken when the window shown has no surface any more: it drops the imported buffer and asks for the kernel's scanout, but keeps its `Device`, so most likely the card's last frame stays on top. A failing scanout is passed over in silence there.

**What it would unlock.** Any program under solo that uses the card for one view and rows for another.

**Ways to do it.**
1. solo gives up its card surface when the window goes back to rows, and takes it again when one comes. In cher alone, no core.
2. solo keeps the card and uploads the rows to it: one path, a copy per frame.
3. In the program: stay on the card. Mends the jack only.

The first. First show that the ordinary canvas holds the paper.

**How to know it's done.** A test presses New alone on the page and finds the sheet's colour in the picture, then Play and finds the figure, on the PC and by touch.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
