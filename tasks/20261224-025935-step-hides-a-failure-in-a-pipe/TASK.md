# A step whose pipe fails in the middle counts as done, and the empty file it wrote goes into the image

- STATUS: CLOSED
- PRIORITY: 130
- TAGS: audit,dollyfile,build,slop,recipes,parked

## State
Proven in Dolly, 24 December 2026 (`work/swarm/audit/scratch-A3/dolly-run.mjs`, result `dolly-run.log`). The engine is the same on round/0.1.12. Nothing is changed.

## The finding
`SLOP printf 'b\na\n' | sed 's/(/x' | sort > /etc/list`: `sed` fails and says so, `sort` sorts nothing and ends well, the step counts as done, and the image is built with an empty
`/etc/list`. A misspelt program before the last `|` is the same. A misspelt last one stops the build (127), as does every failure without a pipe.

A step is `slop -e -c` (`run_slop`), and a pipe's status is its last program's. Every shell does this. `docs/dollyfile.md` does not say it, and a recipe's author reads a
build that ends with "complete".

**How far the catalog is exposed.** 386 recipes have 240 pipes in steps. About 180 unpack an archive (`gzip`, `xz` into `tar`), and there `tar` notices: with one part of an archive
missing (`cat a b c | gzip -dc | tar -xf -`) it stops with 1 (run on the PC). Most others are checks that end in `grep -q` or `cmp`, which fail on empty input. What is left:
- `demos/gtk-apps/Dollyfile-geany:46`, `sed ... | sort -u > src/signallist.i`: an empty list would compile;
- `demos/emacs/Dollyfile-emacs:87` and `Dollyfile-emacs-gtk:68,69`, `find | sed | xargs`: nothing is packed;
- scripts that a step starts with `slop FILE`: the `-e` of the step does not reach into them. `Dollyfile-x11-locale:28` runs `sed` and `cat` without `-e` (X11 is leaving).

## Ways to reconcile
Recommended: one sentence in `docs/dollyfile.md` and in Studio's skill (`demos/studio/skills/dollyfiles/SKILL.md`): "a pipe's status is its last command's; begin with `set -o pipefail;` where
an earlier one may fail, and a script file with `set -e`", and `set -o pipefail;` in the four rows named, when they are next touched.

Other: `slop -e -o pipefail -c` for every step. It is safer and one word in the engine, but it stops steps that are right: `yes | head -n 3`, and any `program | grep -q`, whose first
program ends by the closed pipe. The 240 pipes would have to be tried, in a round.

## Done when
The sentence stands in both documents and the four rows fail when their first program does.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
