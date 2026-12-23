# A touch takes 16 to 21 ms to the browser's output, and 10 of them are one constant

- STATUS: OPEN
- PRIORITY: 170
- TAGS: audio,performance,unlock

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** Things that sound when touched: a tube in a hall (`swarm/hall`), a porcelain bowl (`swarm/kintsugi`), a window played as a drum (`swarm/drumhead`). The hand notices lateness here before anywhere else. However short a program keeps its queue, `audio@0` lets a packet that finds the queue dry begin 10 ms from now, and since each packet begins where the last one ended, those 10 ms stay for as long as the sound runs.

**Measured** (Chrome, load 46, 24 December; medians of 12 presses; one run). A press on the page, a program that answers it with a click in packets of 128 frames, by how many frames it keeps waiting:

| queue asked for | press to the program | program to its write | frames it found waiting | then waited | press to the browser's output |
| --- | --- | --- | --- | --- | --- |
| 128 (2.7 ms) | 0.2 ms | 8.0 ms | 96 (2.0 ms) | 10.0 ms | 19.6 ms |
| 512 (10.7 ms) | 0.7 ms | 4.0 ms | 352 (7.3 ms) | 10.0 ms | 15.8 ms |
| 1024 (21.3 ms) | 0.2 ms | 8.0 ms | 608 (12.7 ms) | 12.7 ms | 21.2 ms |
| 2048 (42.7 ms) | 1.0 ms | 6.0 ms | 1632 (34.0 ms) | 34.0 ms | 41.5 ms |

- A bare page beside it, an AudioWorklet that watches a shared flag: **-5.1 ms** on the same clock. Below nothing, because `currentTime` moves in steps of about 10.7 ms (the browser's base latency) and the sample joins a step already stamped. So it is an offset, not a speed: what counts is the distance, 21 to 26 ms.
- With 2 and 7 ms of sound waiting the click still waited exactly 10.0: that is the constant. Below 512 frames a shorter queue gains nothing.
- The browser's own output comes after all this and is not Dolly's: it reported 24 to 64 ms in the same run, 40 for the bare page.
- One STATUS costs 0.22 to 0.38 ms.
- Firefox is queued. A native program was not measured. No real phone was.

Again: `work/swarm/scratch-08/need/click.sh chromium`.

**Where** (edf841846)
- `host/audio/provider.mjs`, line 87: `start = Math.max(stream.end, now + 0.01)`.
- The same file, STATUS: what has been played is counted from `currentTime`, so a program sees its queue shrink in steps of about 10.7 ms. That fits the 4 to 8 ms before the write; it was not taken apart further.

**What the 10 ms protect against.** The commit that brought them (faf8f364c) gives no reason, and `docs/audio.md` doesn't mention them. From reading the code: a source started in the past begins at once, while `stream.end` is still counted from the time asked for, so it would overlap the next packet; and `currentTime` is up to one step old when the page reads it. So the constant covers about one step, and the lateness of the packet after it.

**What 5 ms would cost: not known yet.** `need/steady.sh` plays a constant level with floors of 10, 5, 3 and 0 ms and queues of 128 to 1024 frames, and counts holes and overlaps at the speakers' side. It is queued; its table belongs here, and nothing should be changed before it.

**What it would unlock.** Instruments, drums, games and toys whose sound seems to come from the finger.

**Ways to do it**
1. A smaller floor, or one taken from `context.baseLatency`. One line on the page's side: no contract, no image rebuilt. It gains at most the 10 ms and may crackle under load.
2. An AudioWorklet that reads the program's samples from shared memory. This removes the floor, the packets' timing and the coarse count at once, and is what the bare page shows. It needs a page isolated across origins and a ring in `audio@0`: a change of the contract.

**How to know it's done.** `click.sh` with a queue of 128 gives a press to the browser's output of at most 10 ms, and `steady.sh` counts no more holes or overlaps than with today's floor at the same load.
