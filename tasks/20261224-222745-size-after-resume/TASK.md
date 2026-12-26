# A program does not hear of the page's size when it has none of its own input

- STATUS: CLOSED
- PRIORITY: 230
- TAGS: input,host-modules,phone,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

`input@0`, 24 December, in the creature (Blender with `touch-fingers` holding the lease above it, then Godot). Turning the emulated phone (`TURN=1 phone.mjs OUT 390x844`) left both at 780x1688 on a page of 1688x780. Two causes:

- **Blender.** The page sends `SURFACE` to whoever reads (`host/input/input.mjs`, `pushSurface`), here `touch-fingers`. A lease taken above another gets no first size, though the comment there says a program learns it as it takes the lease: the page pushes it only as `leased()` goes from no to yes. For the same reason a lease that resumes gets `FOCUS` alone (`release_lease` in `host/input/kernel.c`). Read in the source, not tried by itself.
- **Godot.** `demos/godot/platform/display_server_dolly.cpp` has no case for `DOLLY_INPUT_EVENT_SURFACE`; only an X window's size reaches `resized()`. A change for the `godot` package.

What would do: the size with every change of who reads.
The creature goes round both: `touch-fingers` lets go for 0.7 s while the page moves its canvas by one point, and the page writes its size to a file that the game follows.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
