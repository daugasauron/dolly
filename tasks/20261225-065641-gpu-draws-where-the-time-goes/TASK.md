# Where a draw's and a submission's time goes through gpu@0

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: gpu,performance,core,parked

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

### A real program: Truck Town (25 December, 07:03 to 07:21)

Godot's vehicle demo, standing or driving in the town, page 1600x1000, on images of 22 December with the page side of 16d0dbd62 plus clocks (`scratch-r1/truck.sh`, `gsum.py`; stretches of five seconds; other plays beside it, load 19 to 45). Two runs a browser and one with more clocks; the first stretch of a run, in which it still loads, is left out where it is far off.

| | Chrome | Chrome, nothing copied to the canvas (one run) | Firefox |
| --- | --- | --- | --- |
| Frames a second | 23 to 40 | 57 to 60 | 55 to 59 |
| Requests a frame | 3 to 4 | 3 to 4 | 3 to 4 |
| of them cut at 1,024 records | 0 to 1.1 | 0 to 1.1 | 0 to 1 |
| Records, draws | 540 to 1,510, 64 to 257 | 710 to 1,510, 101 to 257 | 500 to 1,460, 54 to 244 |
| Godot, the kernel, waking (ms a frame) | 5 to 16 | 10 to 11 | 7 to 12 |
| The page reads and runs the records | 0.9 to 2.9 | 2.6 to 2.9 | 1.5 to 3.6 |
| Handing over and answering | 0.4 to 2.8 | 1.7 to 1.9 | 0.8 to 2.7 |
| Waiting for room among three frames | 14 to 27 | 1.7 to 3.3 | 0.6 to 8 |

- **Way 1 does nothing one can see here.** At most one request a frame is there because of the 1,024 records; one less saves 0.1 to 0.7 ms (arithmetic). Hand-overs are 6 to 18 % of what a frame costs without the waiting. Where it counts is a scene like the Abbey: 26 requests a frame, 5 to 10 ms in the gaps between them (`06-godot-frame.md`).
- **What holds Chrome here is showing the frame on the virtual screen**, not the way to the card: the card reports a frame done after 75 to 126 ms, after 14 without the copy to the canvas, and the page itself gets 33 to 43 animation frames a second instead of 60. Agent 10 saw the same ceiling with a bare page. Not measured on a real screen.
- **The largest part is Godot's own turn**, 5 to 16 ms, which also holds the kernel and the waking; these three are not separated.
- Way 2 as "one record for many draws of the same kind" does not fit Godot: it sets three to five things before each draw (about six records a draw). One record that sets and draws would.

### Immediates (a bare page, Chrome 156, 2,000 draws or dispatches each with its own bytes; one run, load 54)

| Milliseconds a frame on the page's side | 16 bytes, draws | 64 bytes, draws | 16 bytes, dispatches | 64 bytes, dispatches |
| --- | --- | --- | --- | --- |
| a dynamic offset into one buffer (possible today) | 1.44 | 1.29 | 1.68 | 1.76 |
| immediates | 0.50 | 0.63 | 0.48 | 0.58 |
| a bind group for each | 6.39 | 5.45 | 5.32 | 5.78 |

Of our programs none would use them as they are. Godot is the one that needs such bytes a draw; it takes 128, and WebGPU gives 64. The port of wgpu (Craft) reports none, and nothing in it asks. No Mojo program or demo has them. So no record now.

### Godot's own turn in Truck Town, taken apart (25 December, 07:23 to 07:27)

The same scene. Clocks round every call in the process Worker (`scratch-r1/calls-worker.mjs`), and each thread's processor time and its wait for a processor from `/proc` (`schedstat`). Three runs a browser, load 21 to 26; Chrome without the copy to the canvas, so that the virtual screen does not hold it. 60 frames a second in Chrome, 58 to 59 in Firefox (46 in one run whose window still held some loading). Again: `scratch-r1/truck-calls.sh`, `csum.py`.

| Milliseconds a frame, Godot's main thread | Chrome, three runs | Firefox, three runs |
| --- | --- | --- |
| Outside any call | 4.1, 6.8, 5.6 | 5.1, 6.6, 7.9 |
| The thread's processor time, calls included | 4.1, 4.8, 4.8 | 5.0, 5.1, 5.7 |
| It was ready but had no processor | 0.4, 4.0, 1.8 | 1.0, 1.1, 3.3 |
| Kernel calls but gpu@0's: 2 to 3 a frame | 0.15, 0.85, 0.46 | 0.28, 0.49, 0.88 |
| gpu@0's calls, 3 to 4 a frame, without the page's work and the waiting for a frame | 0.7, 2.9, 1.7 | 1.2, 1.5, 2.1 |

- **Godot's turn is its own computing**, 4 to 6 ms of processor time a frame. What came on top in the earlier runs (up to 16 ms at load 30 to 45) fits waiting for a processor on the crowded PC; those runs did not measure it.
- **Which calls:** the clock, 48 a frame, of which 1.0 to 2.3 reach the kernel and the rest are answered in the process's Worker; `touch@0`'s read, one a frame; gpu@0, 3.1 to 3.7. No file, no pipe, no semaphore call.
- **Its other threads** hardly run: the sound thread sleeps (1.2 to 1.7 sleeps and 1.3 to 2.2 sound calls a frame), the input thread waits for the next event, the four of the pool made no call in five of the six windows and took at most 14 ms of processor a second each. So waking threads is no part of a frame here. A wait on a lock inside the program makes no call and would be counted under "outside any call"; as the processor time and the wait for a processor nearly fill that row, little is left for it.
- **Not known: how long the same scene takes natively.** No native Godot is on the disk. Only that comparison says whether 4 to 6 ms is Wasm's price or the scene's.
- The rows come from two clocks whose windows differ by up to a few seconds, so the last row is good to about half a millisecond.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
