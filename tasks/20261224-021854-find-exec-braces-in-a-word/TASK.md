# `find -exec mv {} {}.bak \;` moves every file onto one file named `{}.bak`, and loses all but the last

- STATUS: OPEN
- PRIORITY: 260
- TAGS: audit,core,commands,bug,compatibility

## State
Proven by running, 24 December 2026, at main e65e5edec: `find.c` unchanged, compiled for this PC, beside GNU's find, in a
closed sandbox (`work/swarm/audit/scratch-A3/native/proof.sh`). The `mv` and a `cp`
were run in Dolly too, with the same loss and status 0 (`work/swarm/audit/scratch-A3/dolly-run.mjs`, result `dolly-run.log`). The round branch does not touch it.

| In a folder of `1.txt`, `2.txt`, `3.txt` | Dolly's | GNU's |
|---|---|---|
| `find . -name '*.txt' -exec mv {} {}.bak \;` | one file, `{}.bak`, holding the third; status 0 | three `.bak` files |
| `find . -type f -print -exec cat {} \; \| cat` | contents first, names last | each name, then its contents |
| `-exec sh -c 'echo x {}' \;`, `-exec echo hello \;` | refused, 2 | run |

**The `toybox` package of `swarm/tool-toybox`, which is to replace this `find`, loses the files in the same way** (run as agent 10
built it: one `{}.bak` left, status 0), and hands `sh -c` a literal `{}`. Its order of output is right. Merging it does not mend this.

## The finding
`immediate_execution` in `programs/commands/find.c` replaces an argument only when it is exactly `{}`.
Everything else is passed on as it stands. GNU and busybox replace `{}` inside a word too (both run here); POSIX
leaves that to the implementation, so a refusal would be allowed, but Dolly's neither replaces nor refuses.

- `find . -name '*.txt' -exec mv {} {}.bak \;`: the first `{}` is there, so the parser accepts the command.
  Each file is renamed to the literal `{}.bak`, each over the one before. All but the last are gone, with
  status 0 and no message. `-exec cp {} {}.orig \;` is accepted and wrong in the same way.
- `find . -exec sh -c 'wc -l {}' \;` has no argument that is `{}` and is refused with "-exec requires '{}'", as
  is `find d -maxdepth 0 -exec echo hello \;`. POSIX asks for `{}` only with `+`.
- `+` anywhere ends the command, where POSIX says only a `+` right after `{}` does: `-exec expr {} + 1 \;`
  is refused or misread.

A second fault in the same function: it starts the program without flushing standard output
(`run_program` in `run-program.h` does not flush either, and the only flushes in `find.c` are on lines 774 and
788, outside it). With the output in a file or a pipe, `find . -name '*.c' -print -exec wc -l {} \;` prints all
the counts first and the names at the end, so names and counts no longer belong together.

No recipe in the tree uses a `{}` inside a word, so the ports hide it.

## Ways to reconcile
Recommended: replace every `{}` in every argument for `;`, ask for one only with `+`, take `+` as the end only
after `{}`, and `fflush(stdout)` before a program starts. The flush belongs in `start_program`, so `xargs -t`,
`time` and the next command have it as well. About 25 lines in `find.c` and one in `run-program.h`. Both files are built
by `Dollyfile-system-tools`, so nearly every image; it waits for the next core round.

If `toybox` takes over `find`, the same few lines go into its patch, and this file's `find.c` leaves.

Other: refuse a word that holds `{}` with something else around it. It loses no file and still breaks scripts.

## Done when
In a directory of three files the `mv` above leaves three `.bak` files, and
`find . -type f -print -exec cat {} \; | cat` prints each name before its contents.

## Done on round/core, 25 December 2026

`find` replaces `{}` inside a word too. 41 lines of `find` and `xargs` give what GNU's give, natively; the case is in `test/cases/shell.json`.
