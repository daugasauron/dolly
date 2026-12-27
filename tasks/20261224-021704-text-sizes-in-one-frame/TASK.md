# whitney: two sizes of text in one frame garble each other

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: bug,whitney,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done.** A C program draws a heading at 34 pixels and two lines at 23 with `whitney_text`, in one frame.
The heading comes out as pieces of other letters. Every program an assistant writes does this: a big number, small labels.

**What stops it.** A window has one glyph atlas. `whitney_text` with another size than the last calls `Atlas.size`, which
empties the atlas and puts the new letters over the old ones; but a frame's draws are only kept in a list until
`whitney_present`, and the heading's draws still point at the old places.

**Measured.** In Dolly (Chrome, tina on the CPU, 24 December 02:02), image `talk`: ask "Does a 1.90 m sofa go round into my hall?";
"It gets stuck here." cannot be read, the two lines after it can. Picture: `work/swarm/scratch-02/session-a/s5.png`.
The same program with one size is right. It happens in each frame, with any two sizes. Besides, each frame rasterizes all its
letters again, twice where two sizes alternate.

**Where.** `demos/whitney/abi.mojo`, `whitney_text` (`h.atlas.value().size(...)`); `demos/whitney/whitney/text.mojo`, `Atlas.size`.
Mojo programs that keep an `Atlas` for each size are not touched by it.

**What it would unlock.** Every C and C++ program on whitney with more than one size of text.

**The way round, and its cost.** `demos/live/live-run.c`, `lettered` (branch swarm/apart): 80 lines that draw text as textured
triangles from an image of 1024 by 1024 which holds every size, 4 MB a program. It helps only programs that `live` or
`talk` runs. The same C file built with `cc` by itself is still garbled.

**Ways to do it.**
1. The atlas's key holds the size too, and the sizes share the mask; it is emptied only when full, after a present. About
   ten lines in `text.mojo` and `abi.mojo`. No contract changes, no seed; whitney's users are built again.
2. An atlas a size, in a `Dict`: five lines, a mask of 1 MB for each size used.

**Done when** `demos/whitney/test/c-window.c` draws two sizes in a frame and the test's picture has both.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
