# Which part of the abbey's wait could run while one still shapes (06, 25 December 2026, for a later version)

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: demo,godot,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**Measured**, seconds after HANG with an empty shader cache (one run, load 51 to 59, from `06-godot-makes-pipelines-it-never-uses.md`): Godot's start
45, plants and stones 15, first light 57, seen after 118. With the driver's cache kept (one run, load 47): 29, 11 and 10, seen after 50.

**So first light is worth the most:** it is nearly all pipelines, and it shrank from 57 to 10 s where the card had made them before.
1. First `next/godot-once` (Godot asks only for the pipelines it uses): written, not built. It helps every Godot program.
2. Then, on a PC only: a second Godot, started without a window while one shapes, draws the abbey once and ends, or stays for HANG. Not tried.
   Guess: it brings the wait near the kept cache's 50 s, and near nothing if it stays. The shaping would stutter while the card compiles.
3. Plants and stones are 11 to 15 s of files and need the running program: only what stays (2) saves them.

**Not on a phone:** Blender and Godot together took 3.8 GiB against 2.4 in turns, which is why they run in turns.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
