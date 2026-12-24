# Only eight programs at a time get the graphics card

- STATUS: OPEN
- PRIORITY: 250
- TAGS: gpu,core

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done:** programs made by others move into the house of four rooms (`serve-01-house5`), as many as one likes.
**What stopped it:** the first snow globe opens; the second and the third, opened beside it, say "no graphics card for WebGPU".

### Read in the code (swarm/wm-3d at 5d49051fd)

- `host/gpu/gpu-abi.h`: `DOLLY_GPU_SLOTS 8`; `host/gpu/kernel.c` keeps that many leases, `host/gpu/worker.mjs` that many scopes, for all programs together.
- `dolly_gpu_open` only says that it failed. The snow globe takes every failure for "no card".

### Seen, 25 December, 04:44 to 04:57, Chrome on this PC's card, one run each

- House started, then three globes one after the other: the first draws, the other two don't.
- House started, one globe, closed with its key, another one: it draws. Then ClassiCube and a second paper king open too.

**What this doesn't show.** Who holds the other places was not listed. That it is this number and not the card's memory is concluded from the code
and from the closed globe making room for the next one. The second king may be drawing on the processors, which it can.

### What it would unlock

A desktop where the ninth program with the graphics card opens like the first; nearly every program of cher's and the house's now takes a place, terminals
among them. Short of that, an error of its own ("eight programs have the card already"), so that a program can say what to close.
