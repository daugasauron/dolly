# A full packet in the middle of a frame ends a program

- STATUS: CLOSED
- PRIORITY: 190
- TAGS: gpu,library,core,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What happened.** The dominoes ended at once in a window of 1098x650, with "the graphics card: Invalid argument", and drew at 1100x650 (agent 08, 25 December). A program's packet to `gpu@0` holds 1 MB (`DOLLY_GPU_PACKET_BYTES`). When it is full, the program has to send it and begin another. If it does so with `dolly_gpu_batch` after the frame's first pass and before its SUBMIT, `gpu@0` refuses the batch: "GPU batch has an unsubmitted encoder" (`host/gpu/worker.mjs`, `runBatch`). The right call there is `dolly_gpu_continue`. Where the packet is cut hangs on the data, here on a strip of words as wide as the window, so the fault comes at some sizes and stays away at the ones that were played.

**Numbers.** With the old `card.h`, checked by a stand-in for the card: nearly every width tried below about 1100 failed at 650 high, below about 1320 at 400 high. With `dolly_gpu_continue`: 0 of 2,542 sizes, though the packet was cut inside a frame at 1,029 of them.

**Who else.** Blender, Craft and Godot call `dolly_gpu_continue`: three ports that each found it for themselves. `demos/rise/card.h` is a copy of the dominoes' (agent 02 knows). `demos/glass/frame.c` sends wherever the packet is full, so a kept frame over 1 MB with passes should fail: read, not tried. Our six drawing programs submit before each send and are safe. The other programs were not looked at.

**What the program is told.** Only the error number. The reason goes to the page's console ("Dolly GPU: ...", `host/gpu/gpu.mjs`), which neither the person nor the program sees. When a record does not fit, `dolly_gpu_record` prints "GPU client packet capacity exceeded" and aborts.

### Could libdolly-gpu go on by itself?

Yes, as far as I can tell from reading it; nothing of this is built.

1. **`dolly_gpu_record` goes on when the packet is full**, in place of the abort: it sends the packet with BATCH_CONTINUE and begins the next. About ten lines in `host/gpu/client.c`, no change to the contract. Programs then need no `room()` of their own. To settle:
   - It returns a pointer and has no way to report an error, so an error must be kept and returned by the next `dolly_gpu_batch`.
   - A pointer from an earlier record would be dead after it. Today that case aborts, so no program that works now changes.
   - A single record over 1 MB still cannot go; large writes stay cut by the program.
   - It does not help a program that sends for itself in the middle of a frame, as mine did, until it drops that code.
2. **The reason in the program's hands.** The reply area is empty when a request fails. The worker could put the message there, and a call such as `dolly_gpu_error()` give it. Whether the kernel passes a reply on with an error I have not checked. This also touches the page's side.

I would do the first, and the second when the module is opened for something else. The first changes the client library, so everything linked with it is rebuilt: for a later round, together with others.

**How to know it's done.** A fixture beside `test/fixtures/gpu-explicit.c` draws one frame of 3 MB of records without ever looking at the packet, with the cut before, inside and after a pass, and reads the right picture back.

### The stand-in as a tool for all demos?

`work/swarm/scratch-04/gpu-standin.h`, about 50 lines: it takes the place of the native renderer under `client.c`, keeps the rules above, and draws nothing. The dominoes ran through 2,542 sizes with it without a card or a place in the queue. What speaks against keeping it in the repository:
- its rules are a second copy of `worker.mjs`, and would fall behind it;
- it knows only the opcodes of the dominoes and rise;
- the program must also build for the host, which most demos do not.

So: no tool in the core. Whoever has a host build can include the file from there now; if it is to stay, then in `demos/dominoes/test/`, beside the one program that uses it. With the first way above done, the trap it finds is gone, and the fixture guards it by the real rules.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
