# While one program's kernel is compiled, no other program draws

- STATUS: OPEN
- PRIORITY: 300
- TAGS: gpu,host-modules,performance,unlock

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done:** the room of windows compiles its large kernel in a process of its own (`shakira --compile`), so that the window
manager goes on drawing a sketch of the house meanwhile, with the programs' windows in it as they come.
**What stopped it:** the screen stands still for the length of the compile all the same.

### Read in the code (`host/gpu/worker.mjs`, swarm/wm-3d at 5af61b4ba)

- `serial = serial.then(() => execute(request, scope, parsed))`: one chain for the requests of all programs.
- `runCompactCompute` awaits `createComputePipelineAsync`, and `runBatch` awaits `compiled(batch)`, inside that chain.

So the compile is asynchronous for the browser, and still every other program's next batch waits for it. `02-programs-wait-for-each-other-on-the-card.md`
is about the same chain, held there by a wait for a picture.

### Measured, 25 December, 01:59 to 02:07, Chrome on this PC's card, load about 20

`scratch-01/room/pairs.sh`: the browser's screencast over the first 16 s, the old and the new start in turn, five pairs a size.
The longest time without a new picture, ms:

| | two kernels compiled (old) | one (new) |
| --- | --- | --- |
| 2560x1440 | 9283, 4200, 7350, 5183, 4899 | 4617, 4616, 5966, 4683, 4450 |
| 390x844, scale 3 | 8516, 4950, 5099, 2767, 3683 | 4150, 2584, 2083, 2800, 2183 |

The old start also began its programs before the first picture, so not all of the difference is the kernel's.

**What this doesn't show.** The compile was not timed inside the host; that the standstill is the wait in the chain is concluded from the code and from
the standstill's place, right after the compile is asked for. Whether Chrome's GPU process would hold the screen too, were the chain free, is not known.

### What it would unlock

Every program that comes to the card while others draw: a game started in a window freezes the desktop once for each large kernel.

### The way round today

Compile as late and as little as possible: something worth looking at first, and a kernel only slow devices need only on those.

### A way out, for whoever owns the core

A chain for each program, or the compile awaited outside the chain: only the batch that uses the pipeline waits. A decision about the host
module's order of work, so not touched here.

## On round/gpu (25 December, 05:40)

A chain of requests for each program (`scope.serial`). Chrome 156, RTX card, load 36 to 48, main and changed in turn, same worker file otherwise:

| A second program's longest wait | main | changed |
| --- | --- | --- |
| beside a compile of 2.5 to 4.3 s, raw packets, no image, 3 pairs | 2646, 2922, 2683 ms | 8, 5, 8 ms |
| beside a WAIT of 0.1 s, the same runs | 133, 86, 81 ms | 8, 3, 5 ms |
| in Dolly: a drawing program's longest gap between frames, beside a compile of 2.6 to 5.0 s | 3108 ms (one run) | 88, 122 ms |

So Chrome compiles beside other programs' work; the standstill was ours. What the one chain gave besides order, and what gives it now:
- the device's one stack of error scopes: each stretch of a batch without a wait has its own pair;
- the 128 MiB of writes the browser has yet to run: counted for all programs together, every write waits for room;
- an ended program's memory back before the next one's: OPEN waits for the programs that end.

`gpuProgramsBesideProof` (test/fixtures/gpu-boundary.mjs) holds compiles and completions back by hand, so it needs no time limit. It fails on main, with
a chain for each program and nothing else, and without the wait of OPEN; it passes on the branch. Where the 88 to 122 ms in Dolly come from is not known.
