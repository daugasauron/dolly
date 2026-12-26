# `tr '\n' '\0'` fails, so a list of lines can't be handed to `xargs -0`

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: commands,posix,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

- **What was to be done.** Run a file's lines as commands, four at once: `tr '\n' '\0' < list | xargs -0 -n 1 -P 4 sh -c`, the usual way.
- **Seen** (25 December, 15:53, image default, Chrome): `tr: cannot map to an empty set.`, and nothing goes to `xargs`. Natively it works;
  POSIX has `\0` as an octal value. The set seems to end at the NUL; tr's source has not been read.
- **Way round:** the list written with NULs from the start. Not asked for this round.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
