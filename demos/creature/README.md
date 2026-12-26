# A creature

- `creature`: pull a clay beast into shape, WALK, and it wades through a church.
- `creature-church`: the ruined church it walks in; the image fetches it.

One Godot program (`game/`): the clay is worked on the graphics card (`clay.gd`, `clay.glsl.txt`) and walks by how it was built
(`creature.gd`). The church is fetched while the clay is worked, and WALK lights up once it stands. On a phone
nothing of either is fetched before a tap on a button that says how much it is.

## Its list

A creature is the body it begins with and the list of strokes made on it, so the same list gives the same creature, and it fits in the
page's address. `game/strokes.gd` writes and reads it: at most 120 strokes of 24 points each, 8,000 characters. Every number of a list
that came with a link is held to its bounds; a list that breaks them gives the plain creature.

## How richly it is drawn

`game/pace.gd`. It begins with everything (a phone with less) and gives up one thing after the other where the middle picture of three seconds
comes too late: first what nobody sees, the plants last and slowly. Nothing is given up while the creature is shaped or anything loads, and
what was given up comes back.

## What is made on Linux

`make/pack.sh GODOT PROJECT` packs `start.pck` (the clay) and `church.pck` with Godot's editor; `source-pins.sh` pins both. The project is `game/` and what
is too large for this repository, all of it in the two packs:

- `abbey/`, `assets/`: the scene of `demos/godot/abbey` at commit c11cf5282, by its `make/` (Poly Haven's files in it: its `polyhaven.txt`),
  its plants and stones without their plain materials (`make/bare.gd`).
- `beast.body`: the beast of the same commit's `make/beast.py`, with each point's neighbours (`make/body.mjs`). `scales.png`: `make/scales.mjs`.
- `first/`: a triangle of each kind of mesh, by `make/first.gd`, for the card to have every shader ready before the first picture.
- `shader_cache/`, `clay.steps`: Godot's translations of the shaders, taken from `app_userdata` after a play that shows everything. What
  does not fit a changed shader is not used, and Godot translates anew.
