# A Godot game in Dolly compiles its renderer's shaders again at every start

- STATUS: OPEN
- PRIORITY: 190
- TAGS: gpu,performance,godot,unlock

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done.** The creature (`demos/creature`, branch `swarm/creature-3`): a page that shows a beast in Blender's clay, soon after its address is opened. The clay came after 37 to 81 s.

**Measured** (24 December, Chrome on a virtual screen with the RTX card, load 40, V8's samples over the whole start; tracing slows it, 81 s in all; one run)

| from, s | to, s | what |
| --- | --- | --- |
| 0 | 12 | the page and the image |
| 16 | 40 | Godot's main thread waits for its worker threads, which compile the renderer's shaders (GLSL to SPIR-V to WGSL) |
| 40 | 48 | the rest of Godot's start |
| 48 | 59 | Blender's program is read and compiled |
| 59 | 81 | Blender starts, its own shaders included |

Godot keeps what it compiled: `ShaderRD` writes `user://shader_cache`, in Dolly `/home/dolly/.local/share/godot/app_userdata/NAME/shader_cache` (75 files, 2.4 MB for this game). The files are written and are right. They are in the page's memory and gone with it, so every visit is a first start. The same holds for any program with such a cache (Mesa, Skia, Blender's Vulkan and OpenGL backends). Blender's WebGPU backend has none: `warm_cache` in `demos/blender/webgpu/wgpu_shader.hh` is empty.

**What the demo does about it.** The engine also reads a cache out of the game's pack, `res://.godot/shader_cache`, where its shader baker puts one. `demos/godot/abbey/addons/shaders` puts the files of an earlier run in Dolly there. Nothing in the engine changes. The before and after is below.

**What could keep it for every Godot game**, none of it tried:

1. The packaging step fills the cache. It needs a run with a WebGPU device, since the files depend on the driver (`*.webgpu.cache`) and the game's own shaders. An image build has no GPU. So: a script like `get-cache.mjs` here, run once by whoever builds the game, whose files are pinned like any other source.
2. Godot's own shader baker does it at export, if the driver's shader container for WebGPU can be made by the exporting editor. That is a change to `demos/godot/platform` and the least work for each game afterwards. Whether the editor in Dolly can bake for its own driver was not looked at.
3. The page keeps a folder an image names, as the creature's page keeps its creatures (`demos/creature/public/main.mjs`, console@0 out, `files` in). It helps from the second visit on, for any program's cache, but the first visit stays slow. The bytes come from the sandbox and go back into it, so the page needs to trust nothing in them.

A cache in the pack is only good for the engine build that wrote it; a changed shader is compiled as before, so an old one costs time and is not wrong (its name is a hash of the source).
