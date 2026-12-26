# Switching a module off while it works can stop the whole session

- STATUS: CLOSED
- PRIORITY: 140
- TAGS: audit,host-modules,nena,packages,upload,http,parked

## State
24 December 2026, at main 35cb5208e. The first two were run in Node with the real `transport.mjs` files (`scratch-A1/p/switch.mjs`), the third natively with the real kernel (`scratch-A1/k/modules.c`, `FAULTS=32`). Not run in a browser. Nothing is changed.

## The finding
`nena disable NAME` promises: "programs that need it are refused, a running one's calls fail". The modules leased per process keep that (`lease-bridge.mjs` answers what still waits). Three others end a request only when the kernel cancels it, and forget that they may go first.
Needs an image with nena@0 (default, cher, desktop, landing) and a switch at the wrong moment, by a script, an agent or a second terminal.

- **packages@0: the session hangs.** `close()` ends the wait, but the loop in `publish` leaves only when the kernel has cancelled (`host/packages/transport.mjs`). It then turns for ever on a promise already settled, and the kernel, in the same Worker, never runs again: no keys, no
  output, only a reload helps. Hits when a piece of a package still waits to be taken, so `amy install X &` and then `nena disable packages`.
- **upload@0: no upload until a reload.** `close()` ends the picker, not a transfer that waits. `completed` is never written. After `nena enable upload` each upload answers "Resource busy" for ever. (Were the hang above mended the same way, packages@0 would wait for ever here.)
- **http@0: a slot lost for each program killed meanwhile.** With the module off, the kernel's cancel answers ENOSYS and `http_cancel` leaves the slot in use, its owner gone. Of 16. Programs that read their error free theirs. 10 of 166 runs lost some.

## Ways to reconcile
1. **Recommended, page side only, no image is rebuilt:**
   - both transports remember that they are closed, and `publish` returns then;
   - a transport that starts writes `completed` = `request`: what was asked before it is over;
   - http@0's Worker side, when it starts, sets every slot idle. A program that still holds one gets ESTALE.
   The two transports are nearly one file (20261224-021845-one-file-transfer-written-twice): mend it there once.
2. Refuse to switch a module off while it has a request. Simple to say, but a stuck request could then never be ended that way.

## Done when
A test without a browser closes each transport with a piece waiting: the next turn of the event loop comes, and a new transport on the same mailbox serves the next request. The same for a program killed with http@0 off.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
