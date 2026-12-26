# Dolly's own commands differ from each other, and from what scripts expect, in small ways

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: audit,commands,compatibility,agent-experience,small,parked

## State
Read whole and then run, 24 December 2026, at main e65e5edec: 52 groups of calls, each command compiled for this PC beside GNU's
(`work/swarm/audit/scratch-A3/native/cases-cmd.txt`, results in `out-cmd.txt`). 15 groups are the same, and nearly every other difference is a
refusal by name. Not run in Dolly. `swarm/tool-toybox` replaces `cat cp diff du find ls mv nproc patch tar` with fuller ones and so answers
part of this; `env install realpath sleep stat timeout touch xargs` are in no branch. `find -exec` and `xargs`' input have files of their own.
 The round branch does not
touch them. The tasks for grep's count, sort's options and vi's `+line` are open already and left out.

## The finding
Commands that do another thing than the usual one, quietly:
- **`patch`** without `-p` strips one directory, as `-p1`; GNU takes the last part of the name. No fuzz, so a hunk that GNU
  applies fuzzily fails (one moved by some lines applies).
- **`ls --group-directories-first`** is accepted and does nothing.
- **`diff -rq A B`** says that the two directories differ and not which files.

Commands that refuse the usual form, by name:
- **`sleep 5s`, `sleep 1m`, `sleep infinity`** are refused, while `timeout 5s` works. Each has its own parser of a duration
  (`sleep.c:parse_seconds`, `timeout.c:23`), and the comment in `sleep.c` says it reads what GNU and busybox do. They take suffixes.
- **`cp -a`** and `-n`, `-u`, `-t`; **`mv`** takes only `-f`, not `-n`, `-v` or `-t`. `cp -a` is what agents type to copy a tree.
- **`realpath NEW`** fails when the last part does not exist yet; that is what GNU's `-e` asks for, and Dolly offers `-e` as well,
  so there it is an option without effect. No `-m`, no `--relative-to`.
- **`xargs -0r`** is refused though its usage line prints `[-0rtx]`; `-P0`, `-d,` and `--no-run-if-empty` too.
- **`timeout -s KILL 5`**, `-k 5 60` and `--preserve-status` are refused with 125, which a script reads as `timeout`'s own failure.
- **`cp /dev/null FILE`**, an old way to empty a file, and `cp /dev/stdin FILE`: "unsupported file type".
- **`touch -d @100`**, `touch -d yesterday`, `stat --printf`, `stat -f`, `stat -c %U`, `env -S`, `env -C`, `rm --recursive --force`, `mkdir -v`.
- **`tar`** extracts regular files and directories. A symbolic link in the archive stops it (`tar.c:303`, `ENOTSUP`). `docs/slop.md`
  says that it only extracts, not this. Upstream archives are therefore cleaned outside Dolly first:
  `demos/ghostty-gtk/prepare-ghostty.sh:53`, `prepare-mesa.sh:30`, `demos/wine/prepare-netsurf.sh:68` and
  `demos/gtk-apps/prepare-netsurf-gtk.sh:23` delete or follow links for it. The filesystem has links, so the extractor
  can make them; `scripts/build-source-tar.mjs:59` then needs a rule for them too.

A usage error ends with 2 in all of them but `timeout` (125, as GNU's) and the toolchain (64). GNU's `env` gives 125 where Dolly's gives 2.

The same helper is written several times, though `path.h` and `run-program.h` exist for this: making parent directories five times
(`mkdir.c`, `install.c`, `tar.c`, `programs/dollyfile.c`, `programs/bootstrap.c`; the one in `tar.c` fails if another process made
the directory in between), writing all bytes five times, a path's last part three times (`path.h`, `install.c`, `find.c`), and a
growing list of strings five times. `cc.c` and `cxx.c` carry one banner twice.

`docs/slop.md`'s table of Dolly's own commands leaves out `chmod`, `clear`, `foreground`, `help`, `man`, `prlimit`, `diff`, `patch` and
`tar`, which its sources show.

## Ways to reconcile
Recommended: decide first about the `toybox` package; a command it takes over is not mended here but leaves `programs/commands/`.
For the rest one batch for the next core round, in this order: links in `tar`, durations in one function of a shared
header, `cp -a` (as `-R` keeping times and links: there are no permission bits), `realpath`, `ls`' option done or refused, `patch`
as GNU. The helpers move to `path.h` as each file is opened, not as a task of their own. `patch` is built by
`Dollyfile-git`, the others by `system-build` or `system-tools`, so nearly every image; none is worth a round alone.

## Done when
The commands above behave as named, a test holds each, and the four staging scripts keep their links.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
