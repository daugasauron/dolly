# One program with the page to itself opens in a third of the time

- STATUS: OPEN
- PRIORITY: 240
- TAGS: cher,performance,images,unlock

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** Nothing stopped: this is a finding to use. My paper toys were desks: cher, the agent, the toy. Somebody who only wants the toy waited over 20 s for the agent he cannot use without a key.

**Measured** (24 December, Chrome, real card, empty profile, a server on this machine, load about 45; one run each, so not a comparison of medians)

| image | MB in memory | first frame | a picture on the screen |
| --- | --- | --- | --- |
| jumping-jack, paper-village (desk with the agent) | 195 (weighed for paper-cinema's desk) | 21.7 s, 23.7 s | window 1.1 to 1.3 s later |
| paper-cinema-alone | 9.6 | 2.9 s | 7.6 s |
| paper-star-alone | not weighed | 8.1 s | 10.0 s |
| paper-village-alone | not weighed | 7.2 s | 10.3 s |

What the desk's 20 s consist of (download, unpacking, cher, the agent) is not split yet. Why two of the three alone were slower than the first isn't known.

**Where: how "alone" is made.** `demos/paper-cinema/Dollyfile-paper-cinema-alone` on `swarm/paper-alone`: core, posix, transfer, cher-build, bench and the program, nothing else. `ENTRY /bin/foreground /usr/bin/alone PROGRAM FILE`; `alone` (`demos/bench/Dollyfile-bench`) is four lines: `export DOLLY_WINDOWS=/dev/win`, make `/workspace`, start `solo &` (cher's window manager for a screen with one window), `exec` the program. It works for any program with one aretha window, and `solo` shows a card's own buffer (`surface HANDLE`) without a copy.

**What it would unlock.** A first address for every demo that is one program, the desk with the agent as the second.

**Ways to do it.** Take the recipe as it is. For Dolly itself: open the program first and bring the agent's packages afterwards (amy), so that the desk opens as fast.

**How to know it's done.** A desk whose program is on the screen as soon as the same program alone.
