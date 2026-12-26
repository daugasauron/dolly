# Dolly's vi takes +LINE for a file name

- STATUS: CLOSED
- PRIORITY: 40
- TAGS: core,vi,parked

- `vi +12 FILE` treats `+12` as a file and quits. Programs that open an editor at a line call it that way (less, git tools, pagers); the
  notebook on `swarm/lang-notebook` did, and now leaves the line out. Found by swarm agent 09.
- If `vi` belongs to the core, this waits for the next core batch, with `sort`'s options and the full disk.
- Done when `vi +N FILE` opens FILE at line N, with a test.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
