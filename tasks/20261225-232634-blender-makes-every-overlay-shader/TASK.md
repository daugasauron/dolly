# Blender makes 74 overlay shaders before its first picture, also with the overlays off (R5, 25 December 2026)

- STATUS: CLOSED
- PRIORITY: 140
- TAGS: blender,gpu,speed,creature,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

For the next Blender build that has to run anyway (it takes hours; none was started for this). It goes with `needs/01-blender-dark-until-its-first-screen.md`
and `next/blender-size`.

**The place** (Blender 5.3.1's source): `DRWContext::enable_engines` (`draw/intern/draw_context.cc`) uses the overlay engine for every 3D view, whatever
its overlays say. `Resources::init` (`draw/engines/overlay/overlay_private.hh`, from line 699) then calls `ensure_compile_async()` for all 74 of its
shaders. That is meant for compilers on other threads. Dolly's backend has none (`demos/blender/webgpu/wgpu_backend.cc`:
`GCaps.max_parallel_compilations = 0`, `ShaderCompiler` with 0 threads), so each is made at once, one after another, on the main thread: GLSL to
SPIR-V to WGSL. A pipeline is the page's work on top.

**The seconds**
- 7.6 s to the first picture instead of 9.1 s with `GPU_shader_async_compilation` emptied, one run each, same picture (24 December,
  `needs/06-blender-memory-and-start.md`).
- The creature, one start each on 25 December: from the end of `clay.py`'s start to the clay on the page 23 s on the phone's shape (load 52) and
  20 s on the PC's (load 74). In that time Blender's log names overlay shaders. How much of it is theirs is not measured.

**The mend:** `StaticShader::ensure_compile_async` (`gpu/GPU_shader.hh`) does nothing where there is no thread to compile on
(`GCaps.max_parallel_compilations` is 0). `get()` already makes a shader that was not made before, at its first draw. A few lines in
`demos/blender/blender-dolly.patch`. What to look at: the first use of an overlay then takes its own shader's time.

**The larger one, for the same build:** what the backend made could be kept (WGSL under a hash of the GLSL) and brought in the image, as Godot's cache is
(`needs/06-shader-cache.md`). `warm_cache` in `wgpu_shader.hh` is empty.

**A trial without a build** (not counted, it did not reach the clay in 170 s at load 76 and more, and neither did the unchanged program from the
same copy): `scratch-r5/blender-src/empty.py` replaces the body of the exported function in the built program.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
