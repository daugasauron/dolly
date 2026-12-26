# A finger's number is never 0, and the Mojo binding doesn't say so

- STATUS: CLOSED
- PRIORITY: 90
- TAGS: touch,docs,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

`machine` took the first finger's `id` to be 0 (`if touch.id == 0`) and threw every touch away; nothing on a phone could be
pressed (25 December, found by R5 and in my own play). The page counts from 1 and doesn't reuse a number while it runs.

`host/touch/dolly-touch-0.wat:15` says "The id is nonzero". Two places that a program's author reads don't:

- `demos/tina/tina/leases.mojo`, the text of `Touch`: only names the phases.
- `host/touch/touch.h:18`: "id lasts from the finger's down to its up or cancel".

Wanted: one sentence in both, "The id is nonzero and no finger's place in a count: remember the one that went down first."

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
