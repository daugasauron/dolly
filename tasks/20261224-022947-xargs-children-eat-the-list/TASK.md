# A program started by `xargs` can read the rest of the list, and most of the items are then skipped with no error

- STATUS: OPEN
- PRIORITY: 230
- TAGS: audit,core,commands,bug,compatibility

## State
Proven by running, 24 December 2026, at main e65e5edec: `xargs.c` unchanged, compiled for this PC, beside GNU's, in a closed sandbox
(`work/swarm/audit/scratch-A3/native/follow.sh`), and in Dolly itself (`work/swarm/audit/scratch-A3/dolly-run.mjs`, result `dolly-run.log`): **283 of 20,000**, status and messages as if all were done.

## The finding
`seq 1 20000 | xargs -n1 sh -c 'cat >/dev/null; echo $0'` handles **283 of the 20,000 items** in Dolly (1,041 with the PC's larger buffer) and all of them with GNU's `xargs`.
Nothing is printed about the others.

`start_program` in `programs/commands/run-program.h` hands the child every descriptor, standard input among them, and
`programs/commands/xargs.c` puts nothing in its place. The child then reads from the pipe that holds the list. GNU opens `/dev/null` for
its children. POSIX leaves the result open when a child reads standard input, so the script is at fault by the letter, but scripts are
written against GNU's.

It shows only when the list is longer than `xargs` has read ahead: 1 KB with musl's buffer (4 KB with glibc's). A test with three names passes, a folder with
some dozens of long paths does not. Programs that read their input when they are not told otherwise are common after `xargs`:
`sh -c` with a reader inside, `ssh`, `ffmpeg`, `python3 -`, `cat` or `grep` whose file argument came out empty.

## Ways to reconcile
Recommended: `xargs` keeps its list on another descriptor (close-on-exec) and puts `/dev/null` on 0 before it starts anything. Three
lines in `xargs.c`. It is in `Dollyfile-system-tools`, so nearly every image; it goes with the next core round, beside
A3-find-exec-braces-in-a-word.

`find -exec` leaves its input to the child in GNU as well, so there nothing changes.

## Done when
The line above prints 20,000 lines in Dolly.

## Done on round/core, 25 December 2026

`xargs` reads its list from a descriptor of its own and its children get /dev/null, as GNU's. Compared with GNU's natively, with the lines of the
task before it; the case is in `test/cases/shell.json`.
