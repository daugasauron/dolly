# WebKit: a garbage collection waits for a lock that nobody gives back, and the page stands

- STATUS: OPEN
- PRIORITY: 150
- TAGS: page,webkit

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

(R1, 26 December 2026. Seen only in Playwright's WebKit on Linux, webkit-2359, WPE. Not seen or tried in Safari.
Carries on `08-webkit-start-stands-still.md`, fault 2.)

**What stands.** Each Worker of a page and its main thread have a heap of their own. In every one of these stops one Worker's
heap is marking and waits for a lock (frame ending e2414), and the seven helpers wait for it. In 9 of the 11 of this count one or two
more heaps are at the start of a collection: they want to halt the JIT's threads and wait for a lock too (632c7), and
the JIT's threads wait as well. In the other 2 the marking heap stands alone, so a second collection is usual but not needed.
Who holds the marker's lock is not known. If the main thread is among them, the whole page is silent: no sentence of ours can
appear and no clock of ours runs. If only Workers are, the page answers and "Try again" works.

**How it is told from a fault of ours.** `python3 r1-webkit-stacks/heaps.py STACKS.gdb` lists the heaps that collect.
One or more that wait for a lock (frames 914d4 891a6) are this stop. The other kind,
`r1-a-start-waits-for-an-answer-that-never-comes.md`, has no collection and no lock. gdb works only from outside the box.
The library's base differs in each process, so compare the last five hex digits of a frame.

**How often**: 6 of 225 openings with the WebGPU notice, 5 of 150 without it; 1 more late one with it has no stacks
(table in `r1-a-start-waits-for-an-answer-that-never-comes.md`). The page with the WebGPU notice and the page without it both stop this way.

**What sets it off: open.**
