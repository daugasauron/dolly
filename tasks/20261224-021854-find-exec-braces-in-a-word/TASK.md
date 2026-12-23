# `find -exec mv {} {}.bak \;` moves every file onto one file named `{}.bak`, and loses all but the last

- STATUS: OPEN
- PRIORITY: 260
- TAGS: audit,core,commands,bug,compatibility

## State
Found by reading, 24 December 2026, at main e65e5edec; not run. The round branch does not touch it.

## The finding
`immediate_execution` in `programs/commands/find.c` replaces an argument only when it is exactly `{}`.
Everything else is passed on as it stands. GNU, BSD, busybox and toybox replace `{}` inside a word too; POSIX
leaves that to the implementation, so a refusal would be allowed, but Dolly's neither replaces nor refuses.

- `find . -name '*.txt' -exec mv {} {}.bak \;`: the first `{}` is there, so the parser accepts the command.
  Each file is renamed to the literal `{}.bak`, each over the one before. All but the last are gone, with
  status 0 and no message. `-exec cp {} {}.orig \;` and `-exec sh -c 'cc -c {}' \; ` are the same kind of command,
  and agents write them every day.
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
`time` and the next command have it as well. About 25 lines in `find.c` and one in `run-program.h`. It is in
`Dollyfile-system-build` or `-tools`, so every image; it waits for the next core round.

Other: refuse a word that holds `{}` with something else around it. It loses no file and still breaks scripts.

## Done when
In a directory of three files the `mv` above leaves three `.bak` files, and
`find . -type f -print -exec cat {} \; | cat` prints each name before its contents.
