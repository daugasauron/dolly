# Dolly's shell can't put a list of commands behind: `( a; b ) &`

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: slop,shell,seed,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** Three of my programs start work beside themselves with `system("( amy install cc llvm; rm fetching ) > log 2>&1 &")`, as any sh takes it.
Slop, which is Dolly's `sh`, answers "only a program can run in the background; use slop -c '...' &" and runs none of it. A program that throws the shell's words away
notices nothing: every-byte's key c showed "running" for good, and strata and every-moment would have waited for a compiler nobody fetched.

**Measured** (24 December, in Dolly, image `system`): `(sh /tmp/make.sh) > /tmp/out 2>&1 &` by `system()`: refused with that line. `sh -c 'a; b' < /dev/null > log 2>&1 &`: runs, and the caller goes on at once
(also inside `test || { ...; sh -c '...' & }`, by `popen`). `sh FILE &` runs as well.

**What it would unlock.** Scripts and programs from elsewhere that put a subshell or `{ ...; }` behind. How many of the packages do is not counted.

**Ways to do it.** Slop could start itself with the list's text (what its message asks the writer to do), as long as the list needs no variable of the shell that isn't exported. It reaches the seed, so only in a round with other changes.
Until then: a line in the shell's document, for those who write `system()`.

**How to know it's done.** `x=1; ( sleep 1; echo $x > /tmp/a ) & echo at once; wait; cat /tmp/a` gives "at once" and 1.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
