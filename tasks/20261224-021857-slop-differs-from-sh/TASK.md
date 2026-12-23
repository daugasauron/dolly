# Five places where Slop reads a valid POSIX script otherwise, without saying so

- STATUS: OPEN
- PRIORITY: 190
- TAGS: audit,slop,shell,compatibility,bug

## State
Found by reading `programs/slop.c` whole, 24 December 2026, at main e65e5edec; not run. The round branch does not
touch the file. `docs/slop.md` says of POSIX "used by a build or an agent: a gap is a defect" and "not yet
needed: fails explicitly". These neither work nor fail explicitly.

## The finding
1. **`echo x >| file` runs `file`.** The lexer has no `>|` (`operator_kind`, lines 2109-2151): `>` is a redirection and
   `|` a pipe. The first command fails with "redirection requires a path", and the pipeline then goes on to run the
   second stage: the target's name as a command. With `>| ./build.sh` that starts the script it should have
   replaced. `substitution_end` (line 869) does know `>|`, so inside `$(...)` the end is found and the same
   error follows. `<>` is not known either; it fails.
2. **`readonly NAME=$value` splits the value.** Only `export` and `local` are declarations whose assignment is not split
   (lines 4285-4288). `readonly DIR=$(pwd)` in `/tmp/my dir` sets `DIR=/tmp/my` and marks a second variable, `dir`,
   readonly: status 0, wrong value. `export DIR=$(pwd)` two lines above is right. POSIX.1-2024 treats both alike.
3. **`local NAME` empties the variable** (line 2966). In dash it keeps the outer value and in Bash it is unset. A function that
   says `local x` and tests `${x+set}` or relies on `set -u` sees something else in Slop than in both.
4. **The whole file is read as shell before its first line runs** (`run_script`, `execute_text`, 5294). A POSIX shell runs each
   command as it is complete. A self-extracting installer (`exit 0`, then an archive), or a script with one
   Bash line after an early `exit`, runs nothing in Slop. The message names the Bash construct, so the reader
   can tell; a binary tail gives an "unterminated quote".
5. **A builtin or function that never ends, before a pipe, never ends.** `while :; do echo y; done | head -1`: such a
   stage writes to a spool file, and `head` starts when it has finished (`run_pipeline`, comment at 5031). The
   comment in the source explains it; `docs/slop.md` and `help` do not say it. The spool grows until the filesystem is
   full. A function that prints progress into `| tee log` prints it all at the end.

Smaller, fails by name: `set -a` (`set -a; . ./.env; set +a`), `sh -s -- ARGS` (`curl ... | sh -s -- --yes`, how
installers are run) and `sh -l`. The first two are POSIX and agents type them. `$(...)` also keeps a NUL byte and
everything after it is then lost, where Bash drops the byte.

Within the file itself: here-documents are scanned twice in two ways (`heredoc_body_end` and `lex`), and IFS is split by two
functions (`separator_end` for `read`, `expand_word_arguments` for words), one asking `isspace` where the other asks for
space, tab and newline. `substitution_end` is a second reader of the shell's grammar, needed since `lex` works on whole
texts; point 4's remedy would let it go.

## Ways to reconcile
Recommended: 1, 2 and 3 now, in the next batch: `>|` is `>` in the lexer, `readonly` joins the list of declarations, `local
NAME` leaves the value as dash does (or unsets it as Bash does; choose one and say it). `set -a` and `-s` are a few lines
each. Point 5 goes into `docs/slop.md` and `help` in one sentence. All of it is Slop, so every image.

Point 4 is the larger one: lex and run one complete command at a time. It makes the reader slower to write and the shell
simpler afterwards. Its own task, if a script in use needs it.

## Done when
`echo a >| f` writes `f` and starts nothing; `readonly D=$(echo "a b")` gives `a b`; `local x` is as in the shell chosen;
and the documents say that a stage run by the shell finishes before the next begins.
