# Blender takes the page half a minute before it has a picture (06, 26 December 2026)

- STATUS: CLOSED
- PRIORITY: 160
- TAGS: demos,blender,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

For the one Blender build of the next version, with `next/blender-once` and `next/blender-size`. Nothing here is built or played.
Core and `gpu@0`'s contract stay as they are.

**The change is written:** branch `swarm/blender-shown-late` (`work/swarm/tree-06g`), one commit on top of `next/blender-once`, all in `demos/blender`.
The five C++ files changed pass a native type check (`g++ -fsyntax-only`, against the patched source of Blender 5.3.1). That is all that is proven.

**Seen** (The Sleepers: Godot starts Blender; the PC's card, one run each on 26 December; load of the machine not noted):
- Blender's window opens before Python starts, and with it the port takes display, input and surface. The program beneath goes on drawing (17 to
  25 ms a frame) but is covered and gets no keys. So no script can make Blender ready behind a game: tried, the page went dark.
- From the start to the file being read: about 45 s. Drawing its window once, unseen, took 41.7 s of that; most of it is thought to be shaders (guess:
  not split up). Fetching the package and compiling its WebAssembly before that: 27 and 29 s.
- Memory of the whole browser (Pss): 2.05 GB with the game alone, 3.45 GB with Blender beside it.

**What the commit does**
1. Size: the display is taken and given back at once. Display, input, clipboard and surface are taken with the first drawn picture. The surface opens
   offscreen (`OPEN_OFFSCREEN`) and `SHOW` puts it on the page, as a fullscreen window's already does. If the page has another size by then, the
   windows take it.
2. A `--python` script runs before that picture, so one that waits holds Blender ready and unseen. `bpy.ops.wm.redraw_timer(type="DRAW_WIN")` in it
   draws everything once without showing it (this call works in today's build).
3. Each shader stage's WGSL is kept in `/usr/share/blender/5.3/shaders/`, named by the MD5 of its GLSL and its resources' plan, and read from there.

**Left to do with the build**
- Fill the folder: start the built Blender on a page with a card, use what the package should start fast with, copy the folder out, give it to the recipe
  as a `SOURCE`. Files from another build of the translator must not be shipped: the name does not cover its version.
- Look at: the first picture on the page, a page resized during the start, a window in cher and on an X server, Blender under Godot with its keys until
  the picture, and the frame time, since an offscreen surface shown by `SHOW` replaces a direct one.
- The shaders that fail with "SPIR-V capability SampledBuffer" (splats, point clouds, curves) are translated and refused at each start; failures are
  not kept. `next/blender-once` no longer makes the overlay's shaders ahead, which should spare most of that.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
