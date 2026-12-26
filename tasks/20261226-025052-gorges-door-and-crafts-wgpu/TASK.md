# Gorge's door comes back with craft's wgpu, next version

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: demos,gorge,craft,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

Gorge went into 0.1.12's row without `src/door.rs`: the canyon seen through a door in another program's room (shakira's). It calls
`Buffer::dolly_surface`, 13 lines in `demos/craft/platform/wgpu/mod.rs`, which craft's images of this version were built without.
Both together, in one change: the door from branch `r2/gorge-door` (demos/gorge: src/door.rs, main.rs, still.rs), craft's wgpu from
ce11ae5ee (`git diff next/demos ce11ae5ee -- demos/craft/platform`, with TIMESTAMP_QUERY in convert.rs: gorge times its card where it is there).

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
