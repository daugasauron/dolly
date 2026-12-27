# Eighteen recipes say Slop cannot run configure and keep its answers by hand; it has run since 5 December

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: audit,build,cleanup,docs,parked

## State
Found by reading, 24 December 2026, at main 069e5a4c0 (the same on round/0.1.12). Not run. Nothing is changed.

## The finding
Task 20261201-093700-pkg-04 (closed) made upstream's `configure` run inside Dolly: FFmpeg, ImageMagick, OCaml, libffi, Python, zsh, Emacs (two) and make do so, with the `gnu-config` package naming the machine.
Other recipes still give the old reason:
- `Dollyfile-less:26`, `Dollyfile-mandoc:6`; `demos/tmux/Dollyfile-libevent:22`; `demos/zero-ad/Dollyfile-icu:7`, `Dollyfile-libsodium:6`;
- `demos/tools/Dollyfile-{bc:6,flex:7,gperf:7,jq:20,sqlite:6,unzip:6,xz:24,yacc:5,zip:5}` and `demos/tools/README.md:6`, which states it as the rule for all tools;
- `demos/gtk-apps/Dollyfile-{galculator:12,gpicview:13,mtpaint:13,pcmanfm:12}`.
(X11's four are left out, since X11 goes.)

What it costs: each keeps a `config.h` or a list of `HAVE_` (xz 63 lines, pkgconf 26, yacc 20, jq 19, libsodium 23 flags) and a makefile of upstream's object list. They are a copy of what libc could do on the day of writing. When libc gains a
function no build notices; when upstream adds a file the build breaks or, worse, a new `HAVE_` stays off in silence. A reader, and an agent told to port something, learns a rule that is false.

## Ways to reconcile
1. Recommended: correct the sentence in all of them now (comments only, but a recipe's text is its pin, so the packages rebuild: do it with the next round). Turn a recipe to `./configure` when its upstream version is next raised, first those with the longest
   lists: xz, jq, libsodium, pkgconf. Keep by-hand where it is shorter and says why (sqlite's three files, less).
2. Convert all in one batch: eighteen builds to compare for no gain today.

Not a gain everywhere: `configure` took 24 s for zsh in Chromium (pkg-04), more than some of these builds. The seed's own steps, before `sed` and `awk` exist, must stay as they are.

## Done when
`git grep -E "not run .*configure|Slop cannot run" -- demos 'Dollyfile*'` finds only X11's, and xz and jq hold no `config.h` of their own.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
