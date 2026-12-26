# The first start waits for the graphics driver to compile, and nobody is told

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: gpu,performance,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** The engine (`swarm/engine`) should show ground at once. The first time a machine sees its shaders,
nothing appears for 6 to 7 s. The time is the driver's, not Dolly's, but a program in Dolly can neither do it beforehand nor ask how far it is.

**Measured** (RTX 5070, driver's and browser's caches new folders each time, load 40 to 55, one run each). A bare page with the engine's own
shaders, no Dolly (`createComputePipelineAsync`, `createRenderPipelineAsync`), in ms:

| bare page, Chrome | canyon, as it was | canyon now | street now |
| --- | --- | --- | --- |
| nothing cached, one after another | 9470 | 3718 | 3337 |
| nothing cached, all at once | 5896 | 3482 | 3767 |
| the driver's cache only | 689 | 587 | 972 |
| the driver's and Chrome's caches | 158 | 110 | 197 |

Natively, whole program to its first picture, canyon as it was: 10.6 s cold, 2.0 s warm. In Dolly, Chrome: 6 to 7 s to the first ground cold,
0.63 s warm (first image; the shaders as they were). Dolly after the change: not run yet.

Again: `node work/swarm/scratch-05/bare/compile.mjs canyon` (then `city`), after `python3 work/swarm/scratch-05/bare/make.py`; natively
`bash work/swarm/scratch-05/gorge/cold.sh BINARY`.

So compiled shaders are kept already, by Chrome and by the driver, and a second start is quick. Only the first is slow, and a new
version of a program's shaders is a first again.

**What it was in the shaders.** The world's function stood in five shaders, with some 40 calls of the noise, each written out in full. Gathered
into lists that one loop goes through (`noises` in `src/wgsl/kit.wgsl`), it compiles in a third of the time and makes the same world to within one
vertex. Loops with a count the compiler cannot know did not help. All at once is hardly quicker than one after another now: the longest shader
decides.

**Where** (`host/gpu/worker.mjs` at be49e0cc8)
- Line 511, `compiled()`: a batch's pipelines are compiled together, and the batch is answered when the last is done.
- `answer()`, `serial = serial.then(() => execute(...))`: one chain for all programs. By the code, while one program's shaders compile, no
  other program's request to the card is served, a window system's included. Read, not measured.
- WebGPU itself gives a page no compiled shader to keep or ship: there is no pipeline cache in the standard. That part is the browser's limit.

**What it would unlock.** A picture and a bar in place of a dark page for every program with large shaders (this engine; Godot, local models and
Blender are a guess), and a window system that goes on moving while a program in it starts.

**The way round today.** One small shader draws a picture first (85 ms natively), then the rest is asked for. The picture stands still.

**Ways to do it**
1. Page side: a program's batch that waits for its compiles leaves the chain, so that other programs' batches are served. The same program's order stays.
   No contract, no image rebuilt. It must keep the order between programs that share a surface.
2. Contract: a record that asks for pipelines and is answered at once, and one that asks which are ready. The program draws meanwhile. Rebuilds what uses
   `libdolly-gpu`.
3. Page side: a recipe names shader files, and the page compiles them while the image is still being fetched, so the browser's cache is
   warm when the program asks. It works only if text, layout and entry point are the same; not tried.

**How to know it's done.** With empty caches: a second program that draws every frame drops none for longer than 50 ms while the engine starts (1), or
the engine itself draws while it compiles (2).

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
