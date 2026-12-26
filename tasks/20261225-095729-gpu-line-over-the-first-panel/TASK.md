# The adapter's line lies over what a program shows in the first ten seconds (agent 01)

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: page,gpu,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**Seen.** cher2, 1600x900: "GPU: nvidia blackwell · no shader-f16" lies in the bottom right corner for ten seconds
(`page/page-indicators.mjs`, `showIndicators`), over the panel of keys, which cher shows along the bottom when the leader is pressed.
A visitor presses it within those ten seconds, because the first screen tells them to.

**Why cher cannot avoid it.** The line is the page's own and lies over the frame on purpose; the program isn't told that it is there.
The panel's words stand at the left, so none was covered in the pictures at 1600x900 and 390x844.

**Wanted.** While no holder is set, the first press of a key or a pointer hides the notes at once, instead of after ten seconds.
Ctrl+Shift+F still shows them; "No GPU" and a software adapter could stay their ten seconds.
Page side only (no image is rebuilt). Not tried.

**25 December, 14:23.** Written and tested on `next/gpu-line` (87c55aa47): the word "GPU" for 3 seconds, the warning for a software adapter for 10 seconds with a button, the
adapter's name with Ctrl+Shift+F. In `round/next-core`. Open: the owner's word on the name's place; on a phone without a keyboard the name can't be reached.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
