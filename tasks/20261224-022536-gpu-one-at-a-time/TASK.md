# A program's GPU answers wait for its pictures, and only one is under way at a time

- STATUS: OPEN
- PRIORITY: 260
- TAGS: gpu,performance,audio,unlock

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** The hall (`swarm/hall`) computes the air of a room on the graphics card and gets the sound at the listener's ears back from it, while the same program draws the room. On the PC run it asked for 9600 steps a second and got 4300 to 4950. The card was busy 130 to 163 ms of each second, so it wasn't the work. Two rules of `gpu@0` add up:

1. **A batch waits for the screen once three pictures are pending**, also a batch that draws nothing. The program's thread stands still until the oldest picture has been shown, one animation frame at a time.
2. **One batch is under way at a time.** The call comes back only when the batch is done, its buffer mapped included, so the card idles while each answer travels.

This belongs beside `09-gpu-round-trip.md`: that is how long a turn takes, this is what else it waits for.

**Measured** (RTX 5070, Chrome, 24 December)

The first rule, from the hall's own log. In each of these lines every batch carried a picture:

| | pictures a second | a batch there and back | card busy in a second |
| --- | --- | --- | --- |
| phone size, load about 35 | 41 to 59 | 16.6 to 23.2 ms | 173 to 262 ms |
| 1600x900, load 34 | 23 to 26 | not timed; about 40 ms by the count of batches | 130 to 163 ms |

So the card worked 3 to 5 ms of a batch that took a screen's whole refresh or two. At 1600x900 the hall sends at most 192 steps a batch, and 25 batches of 192 are 4800 steps: what it got. That the screen is what they wait for is read in the code and fits these numbers. A program that shows it alone (`paced.c`: turns without pictures, with one in each, and after one) is queued, with a bare page beside it, and follows here.

The second rule. A turn is dispatches, a copy of 2 KiB, a map and a read, no pictures; medians of three rounds at load 45. The bare page is a plain Worker in the same browser:

| | Dolly | bare, one at a time | bare, three under way |
| --- | --- | --- | --- |
| 1 dispatch: a turn | 0.65 to 0.79 ms | 0.14 to 0.17 ms | 0.30 to 0.38 ms |
| 128 dispatches: a turn | 3.23 to 3.27 ms | 2.67 to 2.70 ms | 0.92 to 1.21 ms |
| 128 dispatches: one answer every | the same as a turn, about 3.2 ms | 3.09 to 3.17 ms | 0.56 to 0.73 ms |

A bare page with three under way gets answers about five times as often. Native was not measured.

The same in Firefox (two rounds whole and part of a third, then stopped to free the card; three medians for Dolly at 1 dispatch and bare, two bare at 128):

| | Dolly | bare, one at a time | bare, three under way |
| --- | --- | --- | --- |
| 1 dispatch: a turn | 3.26 to 3.58 ms | 100.08 ms | 0.18, 0.26 and 99.82 ms |
| 128 dispatches: a turn | 3.34 to 4.06 ms | 100.08 ms | 4.32 and 100.06 ms |

Here Dolly is thirty times faster than the plain page, by its own doing: Firefox settles `mapAsync` when its queue next submits or on a 100 ms timer, and `settled` (worker.mjs, line 171) submits nothing at 2 ms and every 3 ms after. That the turn is 3.3 ms and not less fits the first of those nudges at 2 ms and the next at 5; an earlier first one was not tried.

Again: `work/swarm/scratch-08/need/turn.sh` and `paced.sh`; the hall's lines are what `hall -v` prints.

**Where** (`host/gpu/worker.mjs` at edf841846)
- Line 195, `queueFull`: with a surface and three frames not yet retired it is the oldest frame's promise.
- Line 1603, `runBatch`: every batch awaits it before its first record. Line 774: every SUBMIT again.
- Lines 48 and 157, `present` and `show`: a frame retires when the card has finished it and it had its own animation frame, one picture for each. A window manager's scope (`SHOW_NEWEST`) retires all at one frame.
- Line 740, MAP_READ: the batch isn't answered before the map is there.
- `host/gpu/gpu.h`: `dolly_gpu_batch` sends and waits; no call sends and comes back.

The wait is there for a reason: Firefox's canvas doesn't pace a program by itself (the comment at line 45), and pictures would pile up in memory.

**What it would unlock.** Sound made on the graphics card while a picture is drawn; simulations whose answers the processor needs several times a frame; picking under a finger; engines that read back each frame. **Checked for Godot, not so** (agent 06, 24 December): in the Abbey at 1440p the waits for three pictures cost 0.03 to 0.05 ms of a 70 to 100 ms frame; its largest wait is one MAP_READ a frame, for timestamps (`06-godot-frame.md`). With that wait gone (44 to 54 ms a frame), the wait for pictures takes 0.1 to 8 ms of it.

**The way round today.** Hold pictures back so three are never pending: the hall now draws only as often as a drawing batch comes back within 9 ms. Its numbers after that are queued. Two buffers mapped in turn hide part of the second rule and add a block of delay.

**Ways to do it**
1. Only a batch that draws to the surface waits for the oldest picture. Batches that compute or read pass. Page side only, no contract, no image rebuilt; pictures stay bounded by three. Small, and the first thing to try.
2. A map is asked for in one batch, answered at once, and awaited by the buffer's first READ, so two or three turns overlap. Page side only, but a program would learn of a failed map later than now.
3. In Firefox, the first empty submit sooner than 2 ms. One number in one line; what the extra submits cost has to be measured.
4. A second mailbox for a process, so one thread draws while another computes. A change of the contract.

**How to know it's done.** In `paced.c` a turn without a picture takes as long beside pictures as without any, within a fifth; and the hall makes at least 9000 of its 9600 steps a second with a picture in every batch.

## On round/gpu (25 December)

Way 1 is done: only a batch that draws to the surface waits for the frames before it (`gpuProgramsBesideProof` holds three frames back and sends one that draws
nothing). The hall's steps a second were not measured with it yet.
