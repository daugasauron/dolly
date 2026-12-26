# Ending a build by the process number its lock gives leaves the build running, and the next one starts beside it

- STATUS: CLOSED
- PRIORITY: 90
- TAGS: audit,build,builder,parked

## State
The lock proven by running `scripts/image-build-lock.mjs` alone with a child process, 24 December 2026; what two builds then do to each other is read. The same on round/0.1.12.

## The finding
A second build in a checkout is refused with "another image build holds this checkout: process 1234 (...)". Who wants the first to stop ends process 1234. That is
`build-image.mjs`; the work is done by its child, `build-system-snapshot.mjs`, and that one's children with Chrome. They get no signal and go on. The lock looks only whether 1234 lives, so the next
build takes it and starts beside the old one. In the trial the third caller got the lock while the first one's child still ran.

Both then use builder 0: one port, and one profile folder, `.cache/snapshot-browser-profile-0`, which `runSnapshotBuild` empties first (`rm -rf`) while the old Chrome works in it. The outcome is a
build that fails for no reason of its own, not a wrong image: each writes to a file with its own process number, and checks it before the rename.

Ctrl-C and `systemctl stop` end all of them and are fine.

**What a build stopped halfway leaves is otherwise in good order** (read): an image is written beside its place and renamed after its check; a stop between the
two renames shows as a wrong checksum and the image is built again; fetched and prepared sources are renamed into place whole. After a hard stop, a
`dist/.dolly-NAME-system.snapshot.PID.tmp` of up to some GB can stay behind. No script removes it, but none was found today.

## Ways to reconcile
Recommended: `build-image.mjs` passes SIGTERM on to its child and waits, and `build-system-snapshot.mjs` does so to its builders; or it starts them in a process group and ends the group. A few lines
of script, no image. When it takes the lock, the build can also remove the `.tmp` files in `dist/`, since then nobody else writes there.

## Done when
After `kill` of the process the message names, no `build-snapshot-browser.mjs` of that checkout runs.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
