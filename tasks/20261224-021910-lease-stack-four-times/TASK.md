# The rule "a descendant takes over from its holder" is written four times, and the four differ

- STATUS: CLOSED
- PRIORITY: 140
- TAGS: audit,core,architecture,cleanup,display,input,parked

## State
Found by reading, 24 December 2026, at main e65e5edec (code as 069e5a4c0). Not run. Nothing is changed. Still so on round/0.1.12.

## The finding
display@0, input@0, touch@0 and clipboard@0 each keep their own stack of leases, four deep, with their own acquire, look-up, release and generation
counter: `host/display/kernel.c:69-120,276-300`, `host/input/kernel.c:29-46,136-183`, `host/touch/kernel.c:27-45,87-131`,
`host/clipboard/kernel.c:23-78,109-121`. About 60 lines each, the same text but for names, and where they part a program sees it:

| | a covered holder's calls | given back |
| --- | --- | --- |
| display | present says EAGAIN | its cursor is shown again; nothing is said |
| input | wait as if nothing came | a FOCUS record |
| touch | wait | a cancel for each finger |
| clipboard | EBUSY | nothing |

They are taken one by one, so a program may hold a parent's display and not its input: a child that takes the display and fails on the input
(depth, or it was never the reader's descendant) draws over its parent, which still gets the keys. Every driver takes them in a row and goes on
alone where one is refused (Blender `GHOST_SystemDolly.cc:95-113`, Godot `display_server_dolly.cpp:612-642`). Two open tasks are of this
kind: 20261221-161915-nested-lease-rotate (the covered lease misses a resize), and the wait for keys in task 20261223-070200.

## Ways to reconcile
1. Recommended: one `lease.h` or `lease.c` in the kernel with `acquire`, `held`, `release` and a callback for "covered" and "shown again";
   the four modules keep only what is theirs. No change for programs. Kernel only, to go with the next core round and nested-lease-rotate.
2. One "screen" lease that covers display, input, touch and the paste chord together: fewer states, and what every program wants, but a contract
   change for ten drivers. Worth deciding once X11 is out, since then most programs hold no lease at all.

## Done when
`git grep -c 'lease_depth' host` counts one file.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
