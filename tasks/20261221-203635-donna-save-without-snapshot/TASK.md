# donna accepts a save it cannot make

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: donna,parked

Found by Codex (22 December 05:36, both current Donna zips): `serve --save /tmp/private.dolly-session` on
a custom app with no snapshot@0 is accepted; Donna advertises the socket and the session works, and
only at SIGINT does it report "the image has no snapshot@0", exit 125 and leave no save: the
session's work is lost. The unextended dolly-build init template lacks the host too; the
development desk adds snapshot@0 and saves.

Wanted (Codex's proposal, which it exercises privately): Session::saves() is known at boot, so an
explicit --save is refused before the socket is advertised or a command starts unless the session
saves; a test for both. For Donna's next zips; no change to the browser's round.

05:41: Codex's patch (save-early.patch, sha256 1aa77e40…) committed on fix/display-terminal as 2a166e4
(on ea023c7; src/main.rs, tests/cli.rs): run and serve refuse an explicit --save at boot (125) when
the session cannot save, before a selection, a command or a socket. Codex's evidence in the commit
(regression fails on ea023c7, 10x alone; cli tests 12/12 against sealed 21g; default saves and
restores). For Donna's next zips; closed once they are built with it.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
