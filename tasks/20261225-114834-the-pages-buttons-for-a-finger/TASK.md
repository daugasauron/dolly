# The page's row of buttons is too low for a finger and moves the picture under it

- STATUS: CLOSED
- PRIORITY: 220
- TAGS: page,touch,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**Measured**, 25 December, Chrome with an emulated phone, 390x844 and 844x390, thirteen demos with fingers only (`scratch-r5/fingers.md`):

- The row (programs, Paste, Keyboard, Esc) is 26 px high; a finger needs 44.
- It appears at the first touch and makes the picture 34 px lower, 67 px where it takes two rows, so what the finger aimed at moves away under it.

**Wanted.** On a screen used by finger the row has its place from the first picture on, 44 px high, and nothing moves at the first touch. On its side the phone has 390 px of
height: there it may stand at the edge, or be one button that opens it. With a mouse nothing changes.

**How to know it's done.** A browser test: the picture's size is the same before and after the first touch, upright and on its side; each button is at least 44 px high; with a
mouse there is no row, as today. Page side only, no image is rebuilt.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
