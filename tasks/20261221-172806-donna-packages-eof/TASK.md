# donna publishes a package end before its hash check

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: donna,packages,parked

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

02:33: Codex's patch (sha256 335d9f1d…) committed on fix/display-terminal as ea023c7
(work/donna-terminal, on 7b8b7c9). Its evidence: the new test fails on the old loop, 10/10 on
the new; packages::tests 3/3, snapshot::tests 2/2 (cargo test --release, audio, gpu, wayland);
on sealed 21g the stock zip installed three mismatched descriptors (dolly-docs, jq, ripgrep), the
fixed build refused all three with EIO and installed them with good metadata. Not built here
tonight (the catalog rebuild holds the disk): Donna's next zip build runs these tests. Then closed.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
