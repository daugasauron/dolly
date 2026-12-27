# The creature in the next version: made inside Dolly

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: demos,godot,blender,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

Decided 26 December: it does not ship while its abbey comes from Blender and Godot for Linux. Branch `swarm/creature-4`.

What the page needs: the image `creature`, and beside the page `abbey.pck` (130 MB) and `fine.pck` (84 MB, larger textures, not for phones).

### What is there

- `demos/godot/Dollyfile-abbey` makes `abbey.pck` in Dolly: Blender carves, bakes the light and draws the moss, Godot's editor makes the meshes and
  packs. Never built as it stands: its source hash is all zeros.
- The scripts it runs are in `demos/godot/abbey/make/`; three of them compared equal with the scratch ones today (`abbey.py`, `moss.py`, `beast.py`).

### What is missing

1. The steps that only scratch scripts do (`scratch-06/real/pack.sh`, `creature/pack-make.sh`): the plants' beds (`beds.gd`), the pack of larger textures
   (`fine.gd`), the other creatures one begins with (`starts.py`) and the lump. The recipe runs none of them.
2. The shaders' translations in the pack (`shader_cache`, 98 names in it) were taken out of a played session. A build has no such session: either Godot's
   editor makes them in Dolly, or the abbey translates its shaders at each start. To measure what that costs.
3. The source hash, from the photographs by their pinned hashes (`polyhaven.txt`). They are not in the main tree's `.cache`, so preparing it fetches them.
4. Time. For Linux, one bake on 16 threads took 65 s for the sky and 87 to 290 s for each of the sun's places logged (four; load not noted). The recipe asks for
   a coarser carving and fewer samples (0.14, 8) than the scripts' defaults (0.08, 64); with what the present pack was made is not noted. First one place of
   the sun in Dolly on a quiet PC, with the recipe's values, times seven, before anybody promises it.
5. The packs as packages of their own: split and cached as other packages are, no new rule for packaging. The page then asks for them instead of
   fetching files beside itself, and the phone leaves the second out. To check: that a file reaches the session without a second copy in memory.
6. The recipe on the tip's Blender and Godot, the test in Chrome and Firefox, the notice where there is no WebGPU. Merging into `round/unlock` today
   conflicted in three files of `demos/godot` only (`README.md`, `prepare-sources.sh`, `upstreams.json`): old demos taken out there. The branch must not
   bring them back.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
