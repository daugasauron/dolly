# 59 of a sandbox's first 198 MB are four faces of one font

- STATUS: OPEN
- PRIORITY: 190
- TAGS: whitney,phone,unlock

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** A composed sandbox starts from cher with Pi's window. Before anybody picks a tool that is 198 MB in memory and 58 MB to download. A phone pays it for every sandbox, the smallest too.

**Measured** (built packages of edf841846, `node work/swarm/scratch-03/needs-count.mjs`)

| Part of the start | MB in memory |
| --- | --- |
| pi | 70.1 |
| whitney-fonts | 58.9 |
| pi-gpui | 26.6 |
| ripgrep and fd | 12.3 |
| everything else, 26 packages | 29.9 |

The fonts are Iosevka Term Nerd Font Mono in Regular, Bold, Italic and BoldItalic, 14.4 to 15.0 MB each: every letter and every icon, four times. The page's own terminal ships the same family as one WOFF2 file, cut down.

**Where.** `demos/whitney/Dollyfile-whitney-fonts`, installed by `demos/pi-gpui/Dollyfile-pi-gpui` line 20.

**What it would unlock.** A start that is up to 45 MB lighter in memory for everything drawn by whitney.

**Ways to do it**
1. Icons once: the Nerd Font's symbols in one file of their own, the four faces only with letters, and whitney falls back from one to the other. How much this saves I haven't measured; the plain Iosevka faces are to be weighed first.
2. Italic and BoldItalic as a package of their own (30 MB, a certain saving); a terminal without them slants Regular or stays upright. Rebuilds whitney's users, not the seed.

**How to know it's done.** `whitney-fonts` under 30 MB, and a page of Pi with bold, italics and icons looks the same beside today's picture.
