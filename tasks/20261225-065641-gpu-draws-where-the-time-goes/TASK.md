# Where a draw's and a submission's time goes through gpu@0

- STATUS: OPEN
- PRIORITY: 260
- TAGS: gpu,performance,core

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done.** After round/gpu (16d0dbd62) a C program in Dolly still draws 2,000 draws a pass at about a fifth of the bare page's rate in Chrome, and a submission of one copy costs about four times the bare page's. This says where that time goes. Nothing here is built.

**In one line.** Handing a request over and back (sleeping threads that are woken, the kernel's turn) is about half of a draw's time and about four fifths of a small submission's. The page's own reading and checking of records is most of the rest of a draw's; the browser's call is about a sixth.

**Measured.** Clocks inside copies of `worker.mjs` and `bridge.mjs`, mean over 900 to 6,000 batches a run, the middle of 3 runs, load 40 to 46 on 16 processors. In microseconds. The parts are middle values of their own, so they do not add up exactly. The clocks cost something themselves: with them the draws' middle value was 12 % lower in Chrome and 24 % in Firefox, with runs that scatter by up to three times.

| | A batch of 1,000 draws: Chrome 156 | Firefox 162 | A batch of one copy and its submission: Chrome | Firefox |
| --- | --- | --- | --- | --- |
| The program packs its records (with the last wait) | 9 | 14 | 4 | 4 |
| The page copies, reads and checks the records | 114 | 80 | 5 | 7 |
| The page runs them (the loop, its checks and the browser's calls) | 276 | 157 | 57 | 40 |
| waiting for the browser within that batch | 0 | 0 | 14 | 17 |
| All else: handing over, answering, the kernel, waking | 500 | 379 | 314 | 248 |
| Whole turn, from one request to the next | 894 | 629 | 394 | 316 |

- The browser's `draw` calls themselves: the same worker without the call runs its 1,000 records in 138 us instead of 276 in Chrome, 71 instead of 157 in Firefox. So about 0.14 and 0.09 us a draw are the browser's, and 0.25 and 0.15 us the page's reading, checking and loop. A bare page's whole draw is 0.19 us in Chrome and 0.13 in Firefox.
- "All else" for 1,000 draws in Chrome: 78 the end of the admission, 132 from the runtime Worker's ring to the GPU Worker's start and back, 80 the answer's way back, 115 from there to the next request (the kernel, the program's waking and its packing).
- The kernel's own part of those 115 is not separated from the program's waking.
- Why the end of the admission costs 45 to 99 us after a batch of 1,000 and 12 to 30 after one of two is not known; it holds the wake of the runtime Worker, and perhaps the collection of the records' objects.

**What follows, as arithmetic and not as a measurement.** With no hand-over at all, 1,000 draws would take about 400 us in Chrome and 250 in Firefox: 2.5 and 4 million a second. That is about half the bare page's, the task's target. So hand-overs alone could just reach it, and the page's reading alone could not.

**Ways to do it, in this order**
1. More records in a batch. `DOLLY_GPU_MAX_COMMANDS` is 1024 where the packet's 1 MiB holds 43,000 draws, so 2,000 draws are three requests. A bound derived from the packet's bytes makes them one. It changes `dolly-gpu-0.wat` and the client's check, and lets one batch hold the GPU Worker longer: at 0.4 us a record, 43,000 records are 17 ms in which no other program's request is served. So it needs a pause within a batch, or a bound chosen by that time.
2. One record for many draws of the same kind (an array of a draw's arguments). It saves the hand-overs and most of the reading, and fits a loop over objects only together with per-draw data: immediates, or an offset for each.
3. A batch answered when it is admitted, not when it has run, so that the program packs the next one meanwhile. This changes what a batch's return value means: today it carries the error of the record that failed. A design decision, not only speed.
4. The page's loop: a lookup of the operation and two set lookups a record. Small, page only; its share of the 0.25 us is not measured.

**Who gains.** Programs that draw object by object: Godot, Xonotic, 0 A.D. Not one that draws with few instanced calls.

**How to know it's done.** 2,000 draws a pass at half the bare page's rate in both browsers; a submission of one copy at twice the bare page's time or less.

**Again.** `scratch-r1/prof.sh chrome|firefox` (through `heavy`, with `gpu-155.lock`), then `python3 scratch-r1/sum.py scratch-r1/prof-c.log`. The runs: `scratch-r1/prof-c.log`, `prof-f.log`. The bare page's values are from the evening's other series (`rows-c.log`, `rows-f.log`), not taken in turn with these.
