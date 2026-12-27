# A Godot program can bring its translated shaders along (06, 26 December 2026)

- STATUS: CLOSED
- PRIORITY: 130
- TAGS: godot,gpu,speed,demos,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**Found.** Most of what a Godot game waits for at its start is Godot translating its own shaders (GLSL to WGSL, on the processor). Godot
keeps the result in a folder. A new session never has it, so every visit pays again. The folder can be part of the image.

**Measured** in The Sleepers (Mobile renderer, Chrome, RTX card, `godot --path`), one play each on a busy PC (compare only within a load; other builds took the processors):

| seconds after Godot's start | load | first line of the game | island laid out |
| --- | --- | --- | --- |
| no folder | 74 to 76 | 35.0 | 38.7 |
| folder left by a run before in the same session | 74 to 76 | 7.2 | 11.0 |
| no folder | about 60 | 9.7 | 11.8 |
| folder in the project, `.godot/shader_cache` | about 60 | 2.1 | 3.0 |

Not in these figures: the download, the browser's compile of Godot before, and the time from there to the first picture.

**The folder.** `user://shader_cache`, here `~/.local/share/godot/app_userdata/NAME OF THE PROJECT/shader_cache`: one file for a shader and
a group of its variants. Godot also reads the same files from the project, `res://.godot/shader_cache`, where nothing is ever written
(`renderer_compositor_rd.cpp:353`, `shader_rd.cpp:621`). That is the better place: no home folder, and it goes into a `.pck` too (R5, 26 December: the creature's abbey brings it so, from the export's shader baker, and Godot translated nothing itself in two plays).

**When it is thrown away.** Never as a whole. A file's name is made of hashes of the shader's text, its defines and the renderer's settings
that become defines. Another Godot, a changed shader or another setting asks for another name, finds none, and translates as before.
An old folder is dead weight, never a fault.

**How a recipe makes it.** Not in the image build: a build has no `gpu@0`, and `--headless` translates nothing. It is taken out of a play:

1. Run the game on a page with WebGPU and show everything once (each shader is translated when it is first used).
2. Pack the folder (Dolly's own `tar` only unpacks; Python's `tarfile` packs) and bring it out.
3. Keep it with the demo's sources and put it into the project as `.godot/shader_cache` (`demos/sleepers/prepare-sources.sh`).

**Another card, another browser.** By reading, the names do not know the card: our driver says "unknown" for every vendor
(`rendering_context_driver_webgpu.cpp:27`), offers no subgroups and no 16-bit floats, and takes one path for both browsers.
**Not measured** on another card, on a phone or in Firefox. A visitor whose names differed would wait as long as today.

**What it does not save.** The card's own compile of the pipelines, which the browser does for each visitor
(`needs/06-godot-makes-pipelines-it-never-uses.md`).

**Who could use it.** Every Godot demo without it: Lantern Drift, Voxel Flyover, Airtime, the home planner.
The creature's abbey has it already. Upstream's own way is the export's "shader baker" (`swarm/3d-baked-shaders`).

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
