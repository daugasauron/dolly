# `trash`: two small mends for the next version (R3's reading of bd1c8f844, 26 December) **Done 26 December: mended in f27f42b9b (next/pi-gpui-project).**

- STATUS: CLOSED
- PRIORITY: 90
- TAGS: demos,trash,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

`demos/tools/Dollyfile-trash`. Neither moves or deletes a file that wasn't asked for: `trash` gives `mv` one name at a
time, so a name that begins with a dash leaves `mv` (`programs/commands/mv.c`) one operand short, and it ends with
status 2 before it renames anything. Programs hand over full paths, where a dash is never first.

1. A bare name that begins with a dash is refused ("unsupported option"), and for `--help` mv prints its usage and
   `trash` says it went well though the file stays. Mend: `basename -- "$path"` twice, `mv -- "$path" "$to"`.
2. The recipe's check has `! test -e "/tmp/a b"`, which proves nothing under `-e`. Mend: `test ! -e "/tmp/a b"`; and a
   file `-f` in the check.

A change rebuilds trash, pi-gpui, workspace-session, workspace.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
