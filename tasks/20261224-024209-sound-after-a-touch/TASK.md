# A program must keep about 21 ms of sound waiting, because it sees its queue only in steps of 10.7 ms

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: audio,performance,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** Things that sound when touched: a tube in a hall (`swarm/hall`), a porcelain bowl (`swarm/kintsugi`), a window played as a drum (`swarm/drumhead`). The hand notices lateness here before anywhere else. A program that keeps little sound waiting answers sooner, but under `audio@0` it then has holes: it learns how much is left only when the browser's clock moves, which is every 512 frames.

This page first blamed the 10 ms in `provider.mjs`, line 87. The second measurement below seemed to show that they are not what matters. **Open again, 24 December 03:24:** between 512 and 1024 frames they do seem to matter. Chrome, one run each, load 60, holes with 10 ms and with 3 ms: 640 frames kept 310 and 18; 768 frames 308 and 26; 1024 frames 23 and 6. With 3 ms, 640 frames would hold about as well as 1024 today, some 10 ms sooner. Repeats are queued.

**Measured** (Chrome, 24 December)

*Holes.* A program plays a constant level for 6.5 s and refills in packets of 128 frames whenever fewer than so many wait; an AudioWorklet between it and the speakers counts what isn't that level. The page was given a provider with other values for the 10 ms. Load 50 to 60. Holes, and what they add up to:

| queue kept | 10 ms (today) | 5 ms | 3 ms | 0 ms |
| --- | --- | --- | --- | --- |
| 128 | 609, 4893 ms | 610, 4883 ms | 608, 4888 ms | 605, 4883 ms |
| 256 | 607, 4067 ms | 601, 3315 ms | 606, 3285 ms | 606, 3277 ms |
| 512 | 305, 2472 ms | 308, 877 ms | 303, 856 ms | 8, 45 ms |
| 1024 | 7, 37 ms | 4, 64 ms | 6, 43 ms | 11, 109 ms |

- About 608 holes in 6.5 s are 94 a second, one every 10.7 ms: one for each step of the clock, whatever the constant, at 128 and 256 frames.
- Only 1024 frames nearly hold, and there the four values differ no more than single runs do. Then a packet waits 13 to 18 ms.
- Overlaps, which the constant seems meant to prevent: one, of 2.3 ms, in all sixteen.

*In between, and a program with a clock of its own.* A second session, load 60, one run each. "Own clock": the program takes the earliest beginning that STATUS gave in the last 200 ms and counts on from it. Holes in 6.5 s, and how long a packet then waits:

| queue kept | STATUS, 10 ms | STATUS, 3 ms | own clock, 10 ms | own clock, 3 ms |
| --- | --- | --- | --- | --- |
| 256 | 597, 10.0 ms | 607, 5.7 ms | 73, 18.0 ms | 36, 11.0 ms |
| 512 | 367, 12.7 ms | 309, 5.7 ms | 32, 18.0 ms | 9, 16.3 ms |
| 640 | 310, 12.7 ms | **18, 5.7 ms** | 21, 18.0 ms | 12, 16.3 ms |
| 768 | 308, 12.7 ms | 26, 8.3 ms | 8, 20.7 ms | 17, 19.0 ms |
| 1024 | 23, 15.3 ms | 6, 13.7 ms | 7, 26.0 ms | 5, 24.3 ms |

- With 3 ms, 640 frames held about as well as 1024 do today, and a packet waited 5.7 ms instead of 15.3. Firefox agrees (load 62 to 68): at 640 frames 303 holes with 10 ms and 20 with 3 ms, a packet waiting 12.7 and 8.3 ms; at 1024 with 10 ms 29 holes and 15.3 ms. Three rounds of 10, 5 and 3 ms in turns are queued.
- A clock of its own has fewer holes but no sooner sound: it keeps more waiting than it means to.
- Firefox does the same, with 10 ms and 256, 512, 640, 768 and 1024 frames: 604, 313, 303, 308 and 29 holes by STATUS; 68, 44, 10, 8 and 5 by a clock of its own, whose packets wait 15.3 to 26.0 ms.

*A press to a click.* Medians of 12 presses, load 46:

| queue kept | program to its write | then waited | press to the browser's output |
| --- | --- | --- | --- |
| 128 (full of holes) | 8.0 ms | 10.0 ms | 19.6 ms |
| 512 (holes) | 4.0 ms | 10.0 ms | 15.8 ms |
| **1024 (nearly holds)** | **8.0 ms** | **12.7 ms** | **21.2 ms** |
| 2048 | 6.0 ms | 34.0 ms | 41.5 ms |

- A demo shows the same: kintsugi refilled below 640 frames (13 to 19 ms ahead) and found its queue empty 25 times in one Chrome session at load 45. 18 of them fell while one whole vessel stood there, none in the seconds of its two breaks: the short queue fits this, a heavy picture doesn't. With 1024 frames and a clock of its own it still found it empty 21 times, in a session at phone size (Chrome, load about 60, at the builds' priority): a longer queue alone doesn't end it on a machine this crowded.
- A bare page's AudioWorklet that watches a shared flag: -5.1 ms on the same clock. Below nothing, because the sample joins a step the clock has already counted: an offset, not a speed. The distance to it is 26 ms at 1024.
- The press reaches the program in 0.2 to 1.0 ms. One STATUS costs 0.22 to 0.38 ms.
- The browser's own output comes after all this and is not Dolly's: it reported 24 to 64 ms.
- Firefox is queued for both. No native program and no real phone was measured.

Again, in `work/swarm/scratch-08`: `need/steady.sh`, `need/click.sh`, `own.sh`, `floor.sh`, `counton.sh`.

**Where** (`host/audio/provider.mjs` at edf841846)
- STATUS counts what has been played from `context.currentTime`, which moved in steps of 512 frames here (`baseLatency` 10.7 ms).
- Line 87, `start = Math.max(stream.end, now + 0.01)`: used when the queue is dry. The commit that brought it (faf8f364c) gives no reason and `docs/audio.md` doesn't mention it.

**What it would unlock.** Instruments, drums, games and toys whose sound seems to come from the finger.

**The way round today.** Keep 1024 frames or more waiting. A clock of the program's own doesn't help (above).

**Ways to do it**
1. STATUS counts on from the last step by `performance.now()`, so the queue is seen to shrink evenly. The page's side only: no contract, no image rebuilt. A served copy is queued; it has to be shown that the estimate never runs ahead of the speakers.
2. An AudioWorklet that reads the program's samples from shared memory: no steps, no packets to time. This is what the bare page shows. It needs a page isolated across origins and a ring in `audio@0`, a change of the contract.
3. The 10 ms alone: open, see the top. If the repeats agree, one constant on the page side wins about 10 ms.

**How to know it's done.** `steady.sh` at 256 frames counts no more holes than at 1024 today, and `click.sh` at 256 gives a press to the browser's output of at most 10 ms.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
