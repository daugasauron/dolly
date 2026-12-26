# The Sleepers

- `sleepers`: walk an island whose hills are asleep, and wake a giant.
- `sleepers-models`: A build stage: the models made and baked in Blender, and the sounds.

A puffin gathers small lights; they fly with it. Enough of them wake the giant under the hill, which carries it over the water to a
high isle. There three lamps hang over the largest mushrooms, which throw up whoever comes onto them. With all three the old lamp
burns, and a ray that slept in the fog takes the puffin on its back: it flies where the player steers, over the sea and round the island to
the lighthouse. Then the morning comes, and one flies, lands and walks on as one likes.

- `models/make.py` makes every model in Blender; the `.blend` files are what it made. The package `sleepers-models` runs it, bakes the
  models and reckons the sounds; Blender itself stays out of the image.
- `models/bake.py` writes what the game reads: `NAME CORNERS INDICES` on a line, then float32 places, normals and colours (the paint
  times the shade reckoned on each corner; alpha is a light's own share) and int32 indices.
- `sounds/make.py` reckons the sounds.
- `game/` is the Godot project. `land.gd` holds the island's height, `puffin.gd` the walker, `view.gd` the camera and the hands,
  `tortoise.gd` the sleeper, `lights.gd` those that follow, `finds.gd` what hides on the first island, `valley.gd` the isle's bowl,
  `ray.gd` the one that flies. `models.gd` reads what was baked and lets grass grow on the giants (`fur.gdshader`).
  `main.gd` leads the evening on and says what is next (`next()`): the first light waits on the way there.
- `shaders/` is Godot's own translation of every shader the game uses, taken out of a session on a page with WebGPU
  (`~/.local/share/godot/app_userdata/The Sleepers/shader_cache` after a walk that shows everything). It goes into the project as
  `.godot/shader_cache`. After a change of a shader, of Godot or of its renderer take it out again: what does not fit is not used, and
  Godot translates anew.
- `public/` is its own page, a picture of the island until Godot draws it; `serve.mjs` serves it at `/play/`. The console says after how
  many ms each step of the start was reached (`TIMES`):
  it reads `/tmp/words`, what the programs print.
- `test/sleepers-browser.mjs` plays all of it with real keys, in Chrome and in Firefox, and by thumb at phone size; `test/player.gd` says where to.

Keys: W A S D or the arrows, the mouse looks (a click takes it, Escape gives it back), Space hops, held it glides. A finger on the left
walks, another looks, a tap hops.
