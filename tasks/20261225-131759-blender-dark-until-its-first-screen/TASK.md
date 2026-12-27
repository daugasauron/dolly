# Blender has the page dark and wordless for half a minute (01, 25 December 2026)

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: blender,cher,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

For Blender's package, not the display's contract and not cher.

**Seen** (cher4 and cher5, card, machine at load 60 to 80, one run each): from cher the bar counts "starting blender, 6 s"; then the page
is one plain grey, 20 to 30 s and more, until Blender's window with its splash is there.

**Whose grey it is:** the pictures at 30 and 40 s are #181818; cher's ground is #262626. `wm_window.cc` presents it itself: "Until screens
get drawn, draw a default background using the window theme color" (`wm_window_ghostwindow_add`). So handing the page over at the
program's first present instead of at its acquire would not help: that grey is a first present. The display already leaves the last
picture of who had the page until then (from the source, `host/display/kernel.c`).

**What would help, in `demos/blender/blender-dolly.patch`:**
1. That early present left out on GHOST Dolly: cher's last picture, "starting blender, 6 s", then stands until Blender's first screen
   (its number stands still, since cher cannot draw there).
2. The wait itself: the overlay's shaders are all made at once, one after another, at the start
   (`tasks/20261224-222744-blender-memory-and-start`: 7.6 s instead of 9.1 s with them made when first drawn, one run each).
Neither is tried here. Blender's build takes hours, so both belong into its next rebuild.

**For the next Blender build**, with `next/blender-size` (the last size after fast drags) and the shaders kept in the image: one build of hours for all three. As cher's words stand still once Blender starts, they should then say how long it usually takes ("starting blender, about half a minute") instead of a number that stops.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
