# grep without -E takes `a\|b` as the letters, so an agent's filter quietly keeps what it should drop

- STATUS: CLOSED
- PRIORITY: 240
- TAGS: tools,agents,libc,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

- **What was to be done.** The jumping jack's scripted agent replaced a dance: `grep -v '^step\|^beat' puppet.txt > kept`, then the new
  lines. In Dolly nothing was dropped: the file held both dances, the old one first. No error, status 0. GNU's and busybox's grep and sed take
  `\|` in a plain pattern as "or", and agents write it so; POSIX leaves it undefined.
- **Measured** (24 December, image jumping-jack, toybox's grep at /bin/grep, Chrome): `printf 'a\nb\nc\n' | grep -v 'a\|b'` prints `a b c`;
  natively (GNU grep) it prints `c`. `printf 'a\nb\nc\n' | grep 'a\|b'` prints nothing with status 1; natively `a b`. With `-E 'a|b'` both agree.
  Again: `PROBE=1 SOFT=1 node demos/jumping-jack/test/jumping-jack-browser.mjs chromium` on branch swarm/jumping-jack prints it.
- **Where.** The pattern goes to libc's `regcomp` without REG_EXTENDED. Upstream musl's regcomp takes `\|` there; which of the two, Dolly's
  libc or toybox's own handling of the pattern, loses it was not looked for. sbase's grep and sed's `\|`, `\+`, `\?` were not tried.
- **What it would unlock.** Every agent's shell work: a filter that silently does nothing is worse than one that fails.
- **Ways to do it.** In libc's regcomp if it is missing there (the seed, all images); in toybox's package if it is lost there (its images only);
  at the least a line in the agents' instructions: "grep and sed: use -E for or".
- **How to know it's done.** The two commands above give what GNU grep gives, for grep and for `sed 's/a\|b/x/'`.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
