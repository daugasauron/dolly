# Programs on the graphics card stand behind each other's waits; ending that did not make them faster here

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: gpu,host-modules,performance,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What it is.** `gpu@0` does the requests of all programs in one chain (`host/gpu/worker.mjs` at 9a110a9bf, line 1807), and a batch waits inside that chain for its own program's pictures (`queueFull`, line 1603: a surface with three pictures not yet retired). WAIT, too, waits there for the card (line 1689). So one program's wait holds up the others. `08-gpu-one-at-a-time.md` tells of the same waits within one program.

**Measured**, 25 December, 01:49 to 02:06, RTX 5070, Chrome. gorge's street under `glass` under cher, canvas 1018x870, drawn at 763x652, standing still. Clocks in a copy of the worker. The host as it is, against a prototype in which a batch waits for its own pictures before it joins the chain. In each session glass drew once per picture of gorge's and at every tick, one after the other, in changing order. 20 s each, after 32 s to load.

| host | sessions | gorge stands behind others, of 5 s | gorge's requests in 5 s | gorge's own count, frames a second |
| --- | --- | --- | --- | --- |
| as it is, glass once per picture | 4 | 2.0 to 3.3 s | 142 to 185 | 21.0, 25.8 |
| as it is, glass at every tick | 4 | 0.9 to 2.2 s | 155 to 174 | 26.8, 28.3 |
| prototype, once per picture | 4 | 0.001 to 0.01 s | 150 to 187 | 26.2, 38.9 |
| prototype, at every tick | 4 | 0.001 to 0.03 s | 160 to 196 | 24.1, 20.8 |

Frames were counted in two of the four sessions of each kind (the script read the wrong folder before), once each, over gorge's last moments. The requests are means over the 20 s.

**What it says**
- The wait is real. Almost all of it is `queueFull` of others, and the program that holds the chain longest is cher: 2.3 to 3.5 s of each 5.
- The prototype ends it for gorge.
- No gain in speed is shown. The requests don't rise. The frame counts scatter as much within a kind as between the kinds; the 38.9 has no more requests beside it than the others.
- That glass slows its program by drawing at every tick isn't shown either. An earlier comparison said so (16 to 20, 17 to 23 frames a second): one run each, other plays beside. It does not hold.

**What sets the pace** isn't known. cher sends about as many pictures as gorge, and has three pending most of the time, with either host. Whether cher waits for gorge, for the card or for the page's animation frames was not looked into.

**Limits.** One pair of programs, one card, one browser. The load of the machine was 13 to 39, and other plays may have used the card. The prototype was tried with these programs only: not with a batch left open (`BATCH_CONTINUE`), nor with a program that ends while it waits.

**Who could gain by it.** A program that computes beside one that draws: it has no pictures to wait for and stands behind those that do. Not measured. That is the test to make before anything is changed: A draws to a surface as fast as it is let, B sends small compute batches; B's time for a batch with A, against alone, with either host.

**The change, should that show a gain.** Page side only, no contract, no image rebuilt: about four lines around line 1807. The prototype and the clocks: `scratch-02/build/instrument.py`; the runs: `scratch-02/glass/pair.sh`, `pairs.sh`, `pairs2.sh`; the numbers: `scratch-02/tmp/pairs.txt`.

**Also from** 20261222-095837-gpu-batches-wait-for-another-scope, closed as the same queue: Pi GPUI's window under cher in Chrome, 22 December, ten runs
each: 95 % of its frames under 22 to 39 ms, against 6 to 12 in Firefox. In one trace 46 of 242 frames took 18 ms or more, 25.6 ms of them waiting for the
batch's answer while the GPU Worker was idle. Trace: `work/evidence-2026-12-22-pi-gpui/evidence/pi-gpui/chrome-gpu-frames-wait-behind-cher/trace.json.gz`.
Why Firefox does not show it is not known. A mend keeps one program's batches in order, and a batch that uses another's shared surface keeps its place.
Measure Pi's window again with it.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
