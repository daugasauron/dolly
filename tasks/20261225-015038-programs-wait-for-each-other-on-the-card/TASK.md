# Two programs on the graphics card wait for each other's pictures

- STATUS: OPEN
- PRIORITY: 120
- TAGS: gpu,host-modules,performance,unlock

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**Correction, 25 December, 02:00. The wait is real; that it limits the frame rate is not shown.** Timed in a copy of the host's worker (gorge's street under glass, size fixed, 20 s samples, two sessions a variant, load 13 to 24): with one chain gorge's requests stand about 2.7 s of every 5 s behind other programs' waits, mostly cher's. With way 1 below as a prototype that falls to 1 to 4 ms. But gorge sends no more requests for it: 166 to 185 in 5 s with the chain, 172 to 187 without. When glass draws at every tick, gorge waits less in the chain, not more. The frame rates in the table are one run each beside different plays and are not relied on any more. Nothing should be built on "this makes pairs of programs faster" until the frame rates are measured.

**What was to be done, and what stopped it.** `glass` runs a program inside a window of its own: the program draws a frame, glass draws a window around it, cher draws the screen. gorge's street ran at 16 to 17 frames a second there while the card worked 12 to 14 ms of a frame of about 60. Its thread stood 34 to 42 ms of each frame in the calls that send its work.

**The rule, read in the code** (`host/gpu/worker.mjs` at 9a110a9bf)
- Line 1807: `serial = serial.then(() => execute(request, scope, parsed))`. One chain for all programs. The next request, whoever sent it, starts when the one before is done.
- Line 1603, `runBatch`: a batch first awaits `queueFull` of its own program. With a surface and three pictures not yet retired, that is the oldest picture: finished by the card and shown at an animation frame.
- Line 1689, WAIT: it awaits all work on the card, inside the same chain.

So a wait that is meant to slow one program down holds up all the others. `08-gpu-one-at-a-time.md` tells of the same two waits within one program; this is what they do to its neighbours.

**Measured** (RTX 5070, Chrome, 25 December, 00:44 to 00:50). One change in glass only: it drew at every tick, and now draws once for each new picture of the program's. gorge's own count (`~/gorge/numbers`), canvas 1018x870, read 30 and 35 s after its start:

| gorge draws at | glass draws at every tick | once per picture |
| --- | --- | --- |
| 763x652 | 15.9 frames a second; 34.2 ms in sending; card 14.3 ms | 19.6; 9.6 ms; card 8.9 ms |
| 865x739 | 16.9; 42.0 ms; card 12.0 ms | 23.1; 17.6 ms; card 10.4 ms |

One run each, 5 s apart within a run. The run held the card's lock, but other plays ran beside it, not the same ones in both. gorge picks its size by how long the card seems to take, so only equal sizes are set side by side.

Before that, on 24 December, load 16 to 20, clocks in glass itself, Lantern Drift (Godot) under it: 4.4 to 4.7 batches a frame; of a frame's 60 to 96 ms, 13 to 20 ms went by until gpu@0 had answered the batches glass sends ahead of the last one. Glass's own work was about 1 ms.

**What this doesn't show.** The wait in the chain was not timed itself. That it is `queueFull` of the window and of cher is concluded from the code and from the gain. Drawing the window less often also saves the card and the processor work, and part of the gain is that: the card's time fell too. No program was measured with and without a neighbour that only waits.

**What it would unlock.** Every pair of programs on the card: a game in a window under cher, a model that computes while something draws, glass, live, two windows with 3D.

**The way round today.** A program that shows another's pictures draws only when there is a new one, and keeps at most two pictures pending. Then its batches don't wait, and nobody stands behind them. In glass: `now_due` and `wait_for` in `demos/glass/glass.c`.

**Ways to do it**
1. Page side only: a batch that has to wait for its own program's pictures, or a WAIT, waits outside the chain and joins it when it can run. The order within a program stays, as a program has one request at a time. No contract change, no image rebuilt. To look into: a batch left open with `BATCH_CONTINUE`, and the count of the queue's progress, which all share.
2. A chain for each program. More change, and the shared bookkeeping has to bear it.

**How to know it's done.** Program A draws to a surface as fast as it is let. Program B sends small compute batches and no picture. B's time for a batch with A beside it is within a fifth of its time alone.
