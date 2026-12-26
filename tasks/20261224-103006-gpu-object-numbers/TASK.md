# gpu@0: "GPU object quota" says there are too many objects where a number is out of order

- STATUS: CLOSED
- PRIORITY: 160
- TAGS: gpu,host-modules,errors,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** `glass` stands between a running program and gpu@0 and draws the edges of one draw's triangles. For that it adds a pipeline, a buffer and groups of its own to the program's batch. gpu@0 refused the first one: `record 49 (opcode 21): GPU object quota`, ENOSPC (24 December, 10:25, Xonotic, Chrome, the PC's card).

**What it is not.** Not a count. I had numbered my objects from 2^40. `host/gpu/worker.mjs:1618` takes a new object only if its number is higher than every one before and at most 0xffffffff, and gives both cases that message. The fault was mine; the message sent me, and the coordinator after me, looking for a limit on how many. The same check has a clearer text at line 553: "Invalid or exhausted GPU object IDs".

**The numbers asked for.** How many objects Xonotic had at that moment: **not measured**. Its renderer keeps itself below 3800 ("below the scope's 4096 objects", `demos/xonotic/dpgpurast.c:36`). I found no count of 4096 in today's `worker.mjs`; whether that comment is out of date, I have not tested. Glass needed 2 objects and one for each group of the draw, usually 3 or 4, let go of again at the end of the batch.

**What stays, with right numbers.** Numbers only rise, so something between a program and gpu@0 cannot add an object to a program that goes on making its own: the program's next would be lower and be refused. In glass the edges therefore work only for a program that makes nothing after its first frame (written, not run yet).

**What it would unlock.** A capture tool, an overlay or a frame counter for any program on the card, without changing the program.

**Ways to do it.**
- The message at line 1618 says what line 553 says, with the number and the highest so far. Small, on the page side.
- Numbers may be in any order as long as they are not in use. Whether something depends on their rising (a released number that comes back while work is in flight) I have not looked into.
- Nothing in gpu@0: the layer between renumbers every object in every record. It must then know each record's layout.

**Done when** an object numbered below the highest is refused with a text that says so; or, for the second way, when it is taken.

**Since (24 December, 23:00).** glass took the third way: it renumbers every object in every record, and knows each record's layout for that. It works for Xonotic and for Godot. Its own records count towards the 1024 of a batch: Godot fills its batches, so glass sends a full one in two (`DOLLY_GPU_BATCH_CONTINUE`).

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
