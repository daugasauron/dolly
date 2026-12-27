# Slop reads some valid POSIX scripts otherwise, without saying so

- STATUS: CLOSED
- PRIORITY: 190
- TAGS: audit,slop,shell,compatibility,bug,parked

## State
Read whole and then run, 24 December 2026, at main e65e5edec: `slop.c` unchanged, compiled for this PC, beside dash and
`bash --posix`, in a closed sandbox. 210 small scripts by POSIX's chapters: **160 give the output and status of dash or of Bash**,
50 neither's; many of those 50 are refusals by name, as intended. The lists are `cases-sh.txt` and `cases-bash.txt` in
`work/swarm/audit/scratch-A3/native`, the results `out-sh.txt` and `out-bash.txt`. Points 1 and 6 were run in Dolly as well and are the same there
(`dolly-run.log`: `echo new >| ./prog` prints RAN, status 0, and `prog` is unchanged; `cd link; cd ..` ends in `/tmp/run/real`). The round branch does not
touch the file. What quotes do inside `${x:-...}` is a file of its own, A3-slop-quotes-in-default. `docs/slop.md` says of POSIX "used by a build or an agent: a gap is a defect" and "not yet
needed: fails explicitly". These neither work nor fail explicitly.

## The finding
1. **`echo x >| file` runs `file`.** The lexer has no `>|` (`operator_kind`, lines 2109-2151): `>` is a redirection and
   `|` a pipe. The first command fails with "redirection requires a path", and the pipeline then goes on to run the
   second stage: the target's name as a command. With `>| ./build.sh` that starts the script it should have
   replaced. Run: `echo new >| ./prog` ran `prog` and left it as it was. `substitution_end` (line 869) does know `>|`, so inside `$(...)` the end is found and the same
   error follows. `<>` is not known either; it fails.
2. **`readonly NAME=$value` splits the value.** Only `export` and `local` are declarations whose assignment is not split
   (lines 4285-4288). `readonly DIR=$(pwd)` in `/tmp/my dir` sets `DIR=/tmp/my` and marks a second variable, `dir`,
   readonly: status 0, wrong value. `export DIR=$(pwd)` two lines above is right. POSIX.1-2024 treats both alike.
3. **`local NAME` empties the variable** (line 2966). In dash it keeps the outer value and in Bash it is unset. A function that
   says `local x` and tests `${x+set}` or relies on `set -u` sees something else in Slop than in both.
4. **The whole file is read as shell before its first line runs** (`run_script`, `execute_text`, 5294). A POSIX shell runs each
   command as it is complete. Only what the lexer refuses does this (`[[`, `<<<`, `<(`, `((`, an open quote); a wrong `)` or `done` is met
   when it is reached. A self-extracting installer (`exit 0`, then an archive), or a script with one
   Bash line after an early `exit`, runs nothing in Slop. The message names the Bash construct, so the reader
   can tell; a binary tail gives an "unterminated quote".
5. **A builtin or function that never ends, before a pipe, never ends.** `while :; do echo y; done | head -1`: such a
   stage writes to a spool file, and `head` starts when it has finished (`run_pipeline`, comment at 5031). The
   comment in the source explains it; `docs/slop.md` and `help` do not say it. The spool grows until the filesystem is
   full. A function that prints progress into `| tee log` prints it all at the end.
6. **`cd` forgets the name it came by.** After `cd link; cd ..` POSIX is where the link stands; Slop is in the parent of the link's
   target, and `$PWD` and `pwd` give the target's name (`cd` sets `PWD` from `getcwd`, lines 3354-3365). Status 0. A script that
   goes into a linked folder and back continues in another place.
7. **`hash NAME` says that every program is missing.** `hash git 2>/dev/null || echo "install git"` is an installer's usual test; Slop has no
   `hash`, and the `2>/dev/null` hides "command not found". 20261006-121403-configure-survey found 8 uses in 7 upstream files and
   left it open; 20261101-074424-audit-slop later called it unneeded.
8. **Brace expansion is not refused.** `docs/slop.md` says it is, "by name". `mkdir -p d/{a,b}` makes one folder named `{a,b}` and
   `for i in {1..3}` runs once, both with status 0. So does dash; the document is wrong, and a message would help the agents that write it.

POSIX.1-2024 took in things Slop refuses as Bash's or does not know: `;&` in `case`, `read -d ''` (with `find -print0`), and `<` and `>`
in `test`. Slop refuses each by name but `;&`, which prints the first branch and then fails.

Smaller, fails by name: `set -a` (`set -a; . ./.env; set +a`), `sh -s -- ARGS` (`curl ... | sh -s -- --yes`, how
installers are run) and `sh -l`. The first two are POSIX and agents type them. `$(...)` also keeps a NUL byte and
everything after it is then lost, where Bash drops the byte.

Within the file itself: here-documents are scanned twice in two ways (`heredoc_body_end` and `lex`), and IFS is split by two
functions (`separator_end` for `read`, `expand_word_arguments` for words), one asking `isspace` where the other asks for
space, tab and newline. `substitution_end` is a second reader of the shell's grammar, needed since `lex` works on whole
texts; point 4's remedy would let it go.

## Who meets it today
Searched, 24 December 2026: 387 recipes, their scripts and patches, for each of the 50 differences and for comments that name Slop.

- **Our own recipes and scripts step around one of the 50**: `&` after anything but a single program. Three places wrap the loop in `slop -c '...' &`
  (`demos/desktop/Dollyfile-desktop:993,1214`, `demos/rclone/Dollyfile-rclone:30`), and the Pi skill teaches it.
- None of them holds a `>|`, `readonly`, `hash`, `set -a`, `cd ..` or a brace expansion. So no recipe breaks when they are mended, and none shows that they are wrong: the
  recipes were written against Slop.
- Who meets the rest is upstream's scripts (`hash`: 8 uses in 7 files, 20261006-121403) and agents and people at the prompt. The Pi skill warns of three: a loop
  before a pipe ends first, `pipefail`, `&`. It says nothing of the silent ones.
- What the recipes do step around often is not in Slop: `tar` refuses a symbolic link (six staging scripts take links out: `ghostty-gtk` two, Lean, OpenEXR, both NetSurfs;
  task commands-disagree), `sed` has no `-i` (five recipes write a copy and move it), `cp` has no `-L` (SpiderMonkey copies with Python). Eighteen give a
  `configure` by hand for a reason that is gone (A4-configure-answers-by-hand).

So the order is by harm, not by use: first those that do the wrong thing with status 0 (`>|`, `readonly`, `cd ..`), then `hash`, then `&` after a loop, which is the one we pay for.
Before all of them, links in `tar`.

## Ways to reconcile
Recommended: 1, 2, 3 and 7 now, in the next batch: `>|` is `>` in the lexer, `readonly` joins the list of declarations, `hash NAME` is
`command -v NAME` without output, 6 keeps `PWD` by POSIX's own steps (about 30 lines, and `cd -P` for today's way), `local
NAME` leaves the value as dash does (or unsets it as Bash does; choose one and say it). `set -a` and `-s` are a few lines
each. Point 5 goes into `docs/slop.md` and `help` in one sentence. All of it is Slop, so every image.

Point 4 is the larger one: lex and run one complete command at a time. It makes the reader slower to write and the shell
simpler afterwards. Its own task, if a script in use needs it.

## Done when
`echo a >| f` writes `f` and starts nothing; `readonly D=$(echo "a b")` gives `a b`; `local x` is as in the shell chosen;
and the documents say that a stage run by the shell finishes before the next begins.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
