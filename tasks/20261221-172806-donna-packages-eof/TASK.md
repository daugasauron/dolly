# donna publishes a package end before its hash check

- STATUS: OPEN
- PRIORITY: 100
- TAGS: donna,packages

Found by Codex (22 December 02:28), the native counterpart of the browser's packages@0 bug fixed for
0.1.11 in 6e5a75d89 (stream C's 0e54bb7a5): in Donna at 7b8b7c9 (work/donna-terminal,
fix/display-terminal; stock Wayland zip 58cc0156…), src/packages.rs:174-176 publishes the package's
end after read_exact(size), and src/snapshot.rs:309-315 checks the image's merged hash only on the
next read returning 0. A valid 224,274-byte docs snapshot and pack with a deliberately wrong whole-
image digest installed as a success, on a private package endpoint; broken compressed bytes and a
stale recipe pin fail as they should.

Wanted (Codex's suggestion): read one byte more before publishing the last chunk, require Ok(0)
(the end, so the hash was checked), else EIO; a regression test with the wrong whole-image digest.
Codex trials it on a disposable Donna copy; it then goes on fix/display-terminal for Donna's next
zips. It touches local Donna zips only, not the site's 0.1.11 round.
