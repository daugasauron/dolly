# Two packages that hold the same file overwrite each other in silence, and a file in place of a folder removes the folder

- STATUS: CLOSED
- PRIORITY: 110
- TAGS: audit,dollyfile,packages,build,parked

## State
Overwriting proven in Dolly, 24 December 2026 (`work/swarm/audit/scratch-A3/dolly-run.mjs`); the folder case only read. The code is the same on round/0.1.12. Nothing is changed.

## The finding
`INSTALL toybox` on an image with `posix`: `/bin/grep` goes from 128,878 bytes to 243,382, the build prints nothing about it, and afterwards both
`/etc/dolly/files/posix` and `/etc/dolly/files/toybox` claim the file. The later row wins. `docs/dollyfile.md` and `docs/packages.md` do not say this.

It is used on purpose: `tar` over core's, `toybox` over `posix`, the workspace's keys over cher's. By list, 43 groups of the catalog's packages share files, 31 of them only licences. In images
as they are built, four pairs meet outside the licences, and in two the bytes differ (`/etc/fonts/fonts.conf` in `desktop`, `cher/keys` in `workspace`); in both the later one is the
right one. **So no image is wrong today.** What is missing is a word when it was not meant.

Two effects are less clear:
- `dolly_fs_restore` (`kernel/fs-record.h`) first removes whatever stands at a path (`dolly_fs_remove_tree`). If one package has a folder `/usr/share/x` and the next a file or link of
  that name, the whole folder goes, with the first package's files in it. (Read, not run: no two packages of the catalog do it.)
- `amy remove toybox` leaves the shared file, since another record lists it. That is the right care, but what stays is toybox's `grep`, not the image's. (Read.)

## Ways to reconcile
Recommended: say it. After an `INSTALL`, one line with the number of files that replaced another package's with different bytes, and the first of them; and one sentence in
`docs/dollyfile.md`: "a later row's file replaces an earlier one's". Refuse the case where a folder with files would go. The engine has the records of the earlier packages in
`/etc/dolly/files`.

Others: a row that allows it (`REPLACES`), and an error without it, as Debian has. More rules, for a fault nobody has had yet.

It is the engine, so it waits for a core round. The sentence does not.

## Done when
A build that installs `toybox` over `posix` says which files changed hands, and the document gives the rule.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
