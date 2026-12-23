# A program started by `xargs` can read the rest of the list, and most of the items are then skipped with no error

- STATUS: OPEN
- PRIORITY: 230
- TAGS: audit,core,commands,bug,compatibility

## State
Proven by running, 24 December 2026, at main e65e5edec: `xargs.c` unchanged, compiled for this PC, beside GNU's, in a closed sandbox
(`work/swarm/audit/scratch-A3/native/follow.sh`). Not run in Dolly, where the size of a read may give another count.

## The finding
`seq 1 20000 | xargs -n1 sh -c 'cat >/dev/null; echo $0'` handles **1,041 of the 20,000 items** in Dolly's `xargs` and all of them in GNU's.
Nothing is printed about the others.

`start_program` in `programs/commands/run-program.h` hands the child every descriptor, standard input among them, and
`programs/commands/xargs.c` puts nothing in its place. The child then reads from the pipe that holds the list. GNU opens `/dev/null` for
its children. POSIX leaves the result open when a child reads standard input, so the script is at fault by the letter, but scripts are
written against GNU's.

It shows only when the list is longer than `xargs` has read ahead: 4 KB here with glibc, 1 KB with musl's buffer, so probably sooner in
Dolly. A test with three names passes, a folder with some hundred files does not. Programs that read their input when they are not told otherwise are common after `xargs`:
`sh -c` with a reader inside, `ssh`, `ffmpeg`, `python3 -`, `cat` or `grep` whose file argument came out empty.

## Ways to reconcile
Recommended: `xargs` keeps its list on another descriptor (close-on-exec) and puts `/dev/null` on 0 before it starts anything. Three
lines in `xargs.c`. It is in `Dollyfile-system-tools`, so nearly every image; it goes with the next core round, beside
A3-find-exec-braces-in-a-word.

`find -exec` leaves its input to the child in GNU as well, so there nothing changes.

## Done when
The line above prints 20,000 lines in Dolly.
