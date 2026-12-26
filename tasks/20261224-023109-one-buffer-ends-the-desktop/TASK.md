# One buffer the card refuses ends the window manager, and every window with it

- STATUS: CLOSED
- PRIORITY: 220
- TAGS: audit,cher,aretha,tina,gpu,phone,parked

## State
Found by reading, 24 December 2026, at main f238e231c (code as 069e5a4c0; the same on round/0.1.12). Nothing is changed.

**Seen**, with the card's refusal stood in for, 24 December, natively on the PC with cher's own desk (`work/swarm/audit/scratch-A5/show/big.sh`, 4 GiB of memory at most, the big window's file sparse):
- `sh big.sh`, no limit on a buffer: **not seen**. The window of 20,000 by 20,000 is taken (1.6 GB) and the others stay. A large card may do the same.
- `BUFFER_MAX=1073741824 sh big.sh`, a buffer over 1 GiB refused as the Worker does: the error leaves `desk.manage` and ends the program. In cher that is every window.
- the same with `caught`: the error caught and another window opened, the compositor counts on 401,048,576 words where its buffer has 1,048,576. A `try` alone is therefore no mend.

Not run: cher in the browser, a real card's limit. The sizes are arithmetic, the paths were followed by reading.

## The finding
**All windows' pixels lie in one buffer** (those with a surface of their own are copied into it), and it only grows. `demos/aretha/aretha/compositor.mojo:263-276`: it starts at 1 << 20 pixels (4 MiB) and becomes `max(twice, what is needed)`; nothing makes it smaller.
Where the windows pass 128 MiB (13 of a phone's 1080 by 2400, 4 of a 4K screen) it asks for 256 MiB, though a little more would do. Nobody asks for the card's limit: `host/gpu/worker.mjs:536` refuses a buffer over `maxBufferSize` with ENOMEM,
and one over `maxStorageBufferBindingSize` (often 128 MiB) only fails when it is bound, which the manager never hears.

**A refusal ends the manager.**
- The compositor writes its new size down before it has the buffer (:270-271, :298-299, :366-367; `resize` :104-106), so even a caller that caught the error would go on with a wrong size.
- mojo-gpu records a buffer's creation and raises its failure from a later, unrelated call. There is no one place to catch it.
- `demos/cher/cher.mojo:363` (`desk.manage`) and :378 (`desk.draw`), and the same two in `phone-shell.mojo`, are in no `try`. `main` ends; `Dollyfile-cher-session:38` prints "cher has ended" and offers a recovery shell.

**How to get there.** One program that sizes its window to 20,000 by 20,000: the kernel lets a side be 65,535. Or enough windows on a small card. A lost device ends it the same way: A5-lost-device-nobody-comes-back.

**Small, same place:** `file_image` answers -1 where the window went between its announcement and the open; the managers use the number unasked. A very narrow moment.

## Ways to reconcile
Recommended, in this order, all in demos, no core:
1. tina tells the card's largest buffer (gpu@0 already reports it). The compositor grows to what is needed, at most to that, and writes its size down after the buffer is there.
2. A window that does not fit is shown as a plain tile with its title, and the manager goes on.
Or: `try` round the loop, and a new compositor filled from the windows' files, which the kernel still has. Cheap, and covers 2 roughly; the old compositor must not be used again.

## Done when
A program that asks for a window of 20,000 by 20,000 beside two others leaves those two in use.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
