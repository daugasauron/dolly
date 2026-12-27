# A Godot scene of 2,500 draws takes three to four times as long a frame in Dolly as natively

- STATUS: CLOSED
- PRIORITY: 240
- TAGS: gpu,godot,performance,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done.** The Abbey (`demos/godot/abbey`, branch `swarm/godot-real`), Godot 4.7's Forward+ at 2560x1440 with everything on, at the native frame rate. The card is not what stops it: it needs 16 to 17 ms in Dolly and 14 to 16 natively. The rest is the way of the drawing commands to the card.

**Measured** (24 December, RTX card, one still view, 36.8 million triangles, 2,536 draws by Godot's count, 3,153 DRAW_INDEXED recorded; the PC under load 35 to 50; picture drawn into a 1440p SubViewport in a 480x360 window, both sides)

**All of Dolly's numbers here come from Chrome on a virtual screen (Xvfb), which has a ceiling of its own.** Agent 10 measured a bare page that only clears a WebGPU canvas: 15.6 pictures a second at 2560x1440, 55.4 at 1280x720, 60.4 without a canvas, with Chrome's GPU process filling one processor (one run each, `scratch-10/sweep/bare.mjs`). The pages here were 480x360 with the 1440p picture drawn inside, so those ceilings are not theirs; the one at 480x360 has not been measured. Part of the difference to native below, the wait for the oldest of three pictures above all, may be the virtual screen and not Dolly (guess). To be settled: the Abbey at 1280x720 with the bare page beside it.

| | native | Dolly, Chrome |
| --- | --- | --- |
| card's time asked for | 40 to 45 fps | 11 to 15 fps (67 to 91 ms) |
| not asked for | 46 to 51 fps | 19 to 23 fps (44 to 54 ms); in a second session, busier, 12 to 21 |
| without plants (116 draws), asked for | 55 to 105 fps | 27 to 30 fps |

Natively Godot's main thread takes 18.5 to 19.7 ms of processor time a frame. That includes the graphics driver.

One frame in Dolly, card's time not asked for (first session, 44 to 54 ms):

| part | ms | whose |
| --- | --- | --- |
| Godot between frames' packets, one stretch | 8 to 18 | Godot |
| 24 to 28 gaps between packets, median 0.25 each | 5 to 10 | wake-ups there and back, and Godot copying the next 1,024 records; not separated |
| records run (calls into Chrome's WebGPU) | 10 to 11 | gpu@0's worker and Chrome's binding |
| records decoded and checked | 6 to 7 | gpu@0's worker |
| waiting for a picture to retire | 0.1 to 8 | the card and the screen |

The parts are ranges over frames and don't add up to one frame. Beside them Chrome's GPU process works about 25 ms a frame on another thread (2 s trace).

With the card's time asked for, one MAP_READ a frame adds a wait of 25 to 39 ms. That was Godot's driver: it resolved a frame's timestamps only when it read them, behind the newest frame's work. Changed on the branch; the measurement is queued.

A frame's records: about 25,200, namely 9,447 SET_BIND_GROUP, 8,991 SET_VERTEX_BUFFER, 3,153 DRAW_INDEXED, 3,017 SET_INDEX_BUFFER and 600 others, 1.7 MB in 26 packets. Only 24 of them set what is set already, so leaving out repeats wins nothing.

**In turns within one run** (seven seconds each in Dolly, six natively, so that the load falls on all alike; ms a frame)

| | native | Dolly, Chrome |
| --- | --- | --- |
| as it is, 2,536 draws | 22.8 to 25.8 | 39.4, 40.2 |
| card's time asked for | 21.2 to 26.7 | 68.3, 79.9 |
| without plants, 116 draws | 7.8 to 10.1 | 16.9 to 18.7 |

Natively the frame is about as long as the card needs, and asking for the card's time costs nothing one can see. In Dolly it costs 29 to 40 ms.

**Where a plain frame's time goes, with many draws and with few** (the served worker's own clock; ms a frame, one four-second stretch each; no MAP_READ and no WAIT in any of them). Two sessions: "older" (real/old-turns.log), and 24 December 03:22, load about 63, priority 15 (real/few-turns.log). Compare within a session only.

| | many, 2,536 draws (older) | few, 377 draws (03:22) | no plants (older / 03:22) |
| --- | --- | --- | --- |
| frame | 41.4 | 54.1 | 16.9 / 27.9 |
| Godot between its calls | 22.6 | 20.3 | 9.7 / 14.9 |
| worker: decoding and running | 12.5 | 7.0 | 3.0 / 4.2 |
| three pictures queued already | 0.8 | 24.4 | 3.7 / 7.9 |

With many draws the processors' work, one piece after another, is the frame. With few it is 27 ms, and then the frame waits for the oldest of three pictures. The card needs 17.6 to 20.5 ms for the picture in Chrome and 15.7 to 20.0 natively, so the card is not what is slow. Whether it is Chrome's GPU process without a processor (load), or the animation frame that a picture waits for before it retires (`worker.mjs`, `present`), is being measured at priority 5. On a PC that isn't crowded this wait may not be there at all.

**The price of a draw.** Plants against no plants, divided by the 2,420 draws between them: about 9 microseconds in Dolly and 6 natively. Both are upper bounds, since the plants also bring triangles; natively most of it may be the card's. Of Dolly's 9, gpu@0's worker takes 5 to 6 to decode and run the eight records of a draw. For Godot's main thread alone the native price could not be told from the noise: 2,535 draws took 18.5 ms of it, 313 draws of the same plants 16.7.

**Packets by count.** 26 packets because a packet holds 1,024 records; by bytes (1 MiB) two would do. Each packet is a full round trip, since the program sends one and waits until it has run. The most that lifting the count can win here is most of the 5 to 10 ms above, less the copying.

**Where**
- `host/gpu/dolly-gpu-0.wat:25`, `gpu-abi.h:20`, `abi.mjs:19`: 1,024 records. `host/gpu/client.c:117` refuses more, `worker.mjs:354` too.
- What the limit protects: no comment says. It sizes the pass timers, `worker.mjs:196` (2 x 1,024 queries; WebGPU allows 4,096 in a set), and line 491 already leaves passes untimed when they run out. It doesn't bound the time of a batch (a full one takes about 0.65 ms here, while a single dispatch can take any time), nor memory, which the 1 MiB does.
- `worker.mjs`, `execute`: the answer is published after `runBatch`, so the program sleeps while its records run.
- MAP_READ (`worker.mjs:740`) is answered when the map is there; nothing asks for a map and comes back.

**What it would unlock.** Other people's Godot scenes, and any engine that draws thousands of objects one by one, without being rewritten. The Abbey itself gets fewer draws (376 instead of 2,536 with three shapes a plant and larger beds, for 43 million triangles instead of 37); that doesn't help the next scene.

**Ways to do it**, by what they can win here at most
1. A batch that creates nothing and maps nothing is answered once it is checked, before it runs. Godot then prepares the next packet meanwhile. Up to the 10 to 11 ms of running. No image is rebuilt, but what an answer means changes, so the owner decides (below). A trial in a served copy of the worker is queued.
2. One record that sets groups, vertex and index buffers and draws: eight records become one. It cuts the decoding (6 to 7 ms) and the packets; the calls into WebGPU stay. Additive to the contract, and Godot's driver must write it. How much of the decoding remains is a guess until tried.
3. More records a packet: the constant raised, the timers' number made one of its own. 5 to 10 ms less the copying. The constant is compiled into programs, so it needs a feature bit or a limit the program can ask for, as `DOLLY_GPU_FEATURE_LARGE_BATCH` was for 256 to 1,024.
4. Render bundles kept in the browser for what doesn't change. They would save decoding, running and packets for those draws, the largest win for a still scene. gpu@0 has no record for them, and Godot has no place for them: it writes every draw anew each frame, and its secondary command buffers, the nearest thing, are switched off (`rendering_device.cpp`, `SECONDARY_COMMAND_BUFFERS_PER_FRAME 0`) and also written anew. The driver would have to recognise a repeated pass itself. Its push constants lie in a ring, bound at an offset that changes with the frame (`rendering_device_driver_webgpu.cpp:441`), and a bundle fixes its offsets, so each pass would need one bundle for every frame of the ring.
5. A map asked for without waiting. No longer needed for Godot's timers if the driver's change holds; for programs that read back every frame see `08-gpu-one-at-a-time.md`.

**Belongs with** 20261224-020029-gpu-submissions, which measured the same path with a synthetic page. Its branch `swarm/fast-gpu-transfer` (6f7500259, page side only) reads records without an object for each and keeps the packet's buffer: it aims at the 6 to 7 ms of decoding here, and has not been tried with this scene. One change to `worker.mjs` should settle both.

**A refusal after the answer** (for way 1)
- What is checked before the answer, as today: the framing, each record's layout and its values. A refusal there is the batch's own answer.
- What is only found while running: a handle that names nothing, a span outside its buffer, a command outside its pass, an unsubmitted encoder. The program has had a 0 for that batch by then.
- No later packet can build on it. The worker runs a scope's requests one after another and answers a batch when its turn comes, so the one before has run by then. The next request is not run at all and gets the earlier refusal as its answer. The program learns of it exactly one request late, and what is lost is the rest of the refused batch and the whole of the next.
- Whatever creates something (a buffer without memory, a pipeline that doesn't compile) or maps is answered after it has run, as today. Those depend on the machine, not only on the program, so a program may well act on them.
- What gets worse: the error names a batch the program has left, so a program that retries the batch it was told about retries the wrong one; and one that never sends again never hears of it, except in the page's console. A CLOSE does not report it.
- Not a new kind of lateness: WebGPU's own validation errors already come after the answer and fail the scope's next WAIT (`worker.mjs`, `validated`). There, later batches do run in between.
- The program's memory: free at once, as today. A packet carries its data within it (`client.c`, `dolly_gpu_write`), and the worker copies the packet before the kernel's call comes back (`worker.mjs`, `answer`), before anything is answered.
- With `swarm/fast-gpu-transfer` (6f7500259) that no longer holds by itself: it keeps one buffer for each scope and copies every packet into it, so with an early answer the next packet overwrites records still waiting to run. The two can only be joined if each packet has a buffer of its own until it has run, as in the trial.

Provoked in Chrome (`scratch-06/real/refuse.c`, `EARLY=1 bash scratch-06/real/refuse.sh`; today's worker and swarm/fast-gpu-transfer's gave the same answers in every case):

| | answered after it ran | answered early |
| --- | --- | --- |
| write 1, a wrong handle, write 2 | EBADF | 0 |
| the next batch: write 3 | 0; the buffer holds 3 | EBADF, not run; the buffer holds 1 |
| the one after it | 0 | 0 |
| a copy only the browser refuses | 0, then EINVAL from WAIT; batches between them run | the same |
| a wrong last batch, then WAIT | EBADF from the batch, 0 from WAIT | 0 from the batch, EBADF from WAIT |
| a wrong last batch, then CLOSE | EBADF from the batch | 0 and 0: the program never learns of it |
| a wrong last batch, then the program ends | EBADF from the batch | 0: only the page's console says it |
| 20 writes of 800 kB, the program's array and packet overwritten after each answer | all words right | all words right |

After each a new program ran as it should. CLOSE could carry the refusal, which would leave only the program that ends without one. A program that doesn't look at its answers loses a whole batch where today it loses part of one.

**This is the owner's decision.** An answer of 0 would mean "accepted" where today it means "done". That is a change of the contract, not of the page alone, and programs that take a batch's answer as proof that it ran have to be looked for first.

**How to know it's done.** `SIZE=480,360 PACK=1 PACKNAME=abbey-bench5.pck SCENE=res://bench.tscn COUNT=1 bash work/swarm/scratch-06/real/dolly.sh chrome NAME "level=3 hour=1.4 still at=0,-12,3.3,0.12,-0.02,9 swap=7"` prints SWAP lines, plain, card asked and no plants in turns; the plain one near the native 20 to 22 ms.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
