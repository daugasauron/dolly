# A phone sometimes starts with its screen split in two halves of 200 pixels

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: bug,cher,phone,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** A sandbox opens its program beside the agent on a PC and as a tab of its own on a phone; `cherctl open --beside` promises both. On a phone it depends on chance: when the page tells cher the narrow screen while the program is starting, agent and program each get half of a phone's width, and the text no longer fits.

**Measured.** Chrome's phone mode (Pixel 7, 412 pixels wide): the bell foundry came up halved (picture `work/swarm/scratch-03/bells/build/bell-foundry-chromium-phone-struck.png` of 02:02), the composer whole, both by the same script. Two starts, one of each; how often is not counted. cher starts at 1200x800 and learns the phone's size later.

**Where.** `demos/cher/cherctl-main.c`: line 231 looks at the screen before the program starts and forgets `beside` on a narrow one; line 273 places the window halves apart when it comes, seconds later, without looking again. `demos/cher/desk.mojo` line 1367 makes every window whole when the screen turns narrow, but by then the program's window doesn't exist yet.

**What it would unlock.** "One link, phone and PC" for every sandbox made with cher, without each one checking after itself. The way round in `swarm/compose` (`desk` in `demos/bench/Dollyfile-bench`): look a second later, close the program and open it again.

**Ways to do it**
1. Line 273 asks the same as line 231 once more, with the state read then. A few lines; cher's package only.
2. The page tells cher the screen's true size before the first program starts, so that nothing starts at 1200x800. Saves every program its first drawing in the wrong size too.

**How to know it's done.** Twenty starts in phone mode, with the narrow size sent at any moment between cher's start and the program's first window: never two windows side by side.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
