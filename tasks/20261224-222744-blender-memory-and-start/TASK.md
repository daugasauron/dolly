# Two large programs on a phone, and Blender's start

- STATUS: CLOSED
- PRIORITY: 180
- TAGS: blender,phone,performance,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

Emulated phone (390x844, scale 3), Chrome, memory as Pss of the page and the GPU process in GiB, one run each on 24 December.

| | Blender under Godot (creature 8) | in turns, half the image (26fd8bb7b) |
|---|---|---|
| the image alone, ready | 1.1 | 2.3 (Blender has begun) |
| the clay | 3.8 | 2.4 |
| the abbey | 2.6 | 2.4 |
| the second clay | 4.05 | 2.5 |
| the most at a change-over | not seen apart | 3.2 |

- The image itself was 762 MB of page memory, since every file lies in Wasm memory: the compiler, its headers and static libraries, the CJK font and a second set of textures were about half of it. The demo removes them.
- Blender's start: 10.5 s to its first picture. `Overlay` makes every overlay shader at once (`overlay_private.hh`, `ensure_compile_async`), also with the overlays off, and `wgpu_backend.cc` (`GCaps.max_parallel_compilations = 0`) compiles them one after the other on the main thread. With `GPU_shader_async_compilation` emptied, so that each is made as it is first drawn with, one run took 7.6 s instead of 9.1 s, with the same picture. A change for the `blender` package.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
