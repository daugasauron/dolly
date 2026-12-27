# whitney_read keeps records back that the descriptor no longer tells of, so a program can wait for a frame it was already told

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: audit,bug,whitney,input,parked

## State
Found by reading, 24 December 2026, at main f238e231c (code as 069e5a4c0; the same on round/0.1.12). Nothing is changed.

**Seen**, 24 December, natively on the PC, on the CPU, with the tree's own Mojo and C and a stand-in for the window's files (`work/swarm/audit/scratch-A5/show`: `sh build.sh [TREE]`, then `sh run.sh read`). 40 records at once, the last a FRAME, 16 read a wake: one wake, 16 records, then `poll` sleeps with 24 still inside the program, the FRAME among them.

## The finding
`demos/whitney/abi.mojo:68-83`: a call reads all that one read of the window gives (up to 64 records) into `pending` and hands out at most `capacity`. The rest wait inside the program, where `whitney_fd` is not readable for them.
`demos/whitney/whitney.h:30-35` calls that descriptor the one "to poll" and does not say that a full answer may have left some.

A program that polls without an end and reads once per wake then sleeps on records it already has: a FRAME (it draws no more) or a RELEASE (a drag that goes on), until the next record comes. It takes more than `capacity` records at
one wake: a slow frame under a fast mouse, or two fingers.
- In the tree: `demos/whitney/test/c-window.c:43` reads 16 once.
- On `swarm/apart`, 32 once after `poll(-1)`: `demos/live/sketch.h:137`, `demos/talk/signs.c:93`, `sofa.c:188`, `start.c:30`, `wind.c:238`. With a time limit, so only late: `garden.c:175`, `live.c:408`, `talk.c:544`, `light.c:540`, `play.c:684`.
- Right, by a loop until 0: `demos/whitney/imgui/main.cpp:43`, `demos/ladybird/ui/BrowserWindow.cpp:467`, gpui-whitney's `window.rs:46`. Whoever wrote `splice.c:519` found it out and left a comment.

Ten of eleven new C programs read once. That is how the call reads.

## Ways to reconcile
Recommended: `whitney_read` reads no more than `capacity` from the window, as `tina_window_read` (tina.c) does, and `pending` goes. The descriptor is then right by itself. Rebuilds whitney and what links it.
Or: one sentence in `whitney.h` ("call it until it returns 0"), and the test mended.

## Done when
With 40 records waiting, a program that reads 16 a wake after `poll(-1)` gets all 40 with no further input.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
