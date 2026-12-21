# donna accepts a save it cannot make

- STATUS: OPEN
- PRIORITY: 100
- TAGS: donna

Found by Codex (22 December 05:36, both current Donna zips): `serve --save /tmp/private.dolly-session` on
a custom app with no snapshot@0 is accepted; Donna advertises the socket and the session works, and
only at SIGINT does it report "the image has no snapshot@0", exit 125 and leave no save: the
session's work is lost. The unextended dolly-build init template lacks the host too; the
development desk adds snapshot@0 and saves.

Wanted (Codex's proposal, which it exercises privately): Session::saves() is known at boot, so an
explicit --save is refused before the socket is advertised or a command starts unless the session
saves; a test for both. For Donna's next zips; no change to the browser's round.
