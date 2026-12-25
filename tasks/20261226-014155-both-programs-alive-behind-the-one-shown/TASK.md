# Blender and Godot both alive, whichever is shown (the creature's way back)

- STATUS: OPEN
- PRIORITY: 150
- TAGS: display,kernel,demos

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

Read in `host/gpu/kernel.c` and the creature's recipe on 26 December; nothing built. To measure on the quiet PC before anything is spent on it.

- Today on a PC: SHAPE IT starts Blender anew over a Godot that stays, so the way back waits for Blender's start and the next WALK does not wait for
  Godot's. A phone runs them in turns and starts each anew.
- Without a core change, on a PC: Blender stays and starts Godot as its child. A descendant may open its surface over Blender's, and when Godot ends,
  Blender's is shown again. SHAPE IT then waits for no start, but every later WALK waits for Godot's. `clay.py` would have to wait without drawing,
  start touch-fingers again and read the creature again (A NEW ONE).
- Both without a start need the core: the program shown hands the page's surface to another living one, which hands it back. The same gap keeps
  a program from getting ready behind the one shown (the wait after WALK; the bell's abbey and The Sleepers wait the same way).
- Memory is no new question on a PC: both live there at once today.
- To measure first, quiet PC, once each: SHAPE IT to the clay, WALK to the abbey, the second WALK.
