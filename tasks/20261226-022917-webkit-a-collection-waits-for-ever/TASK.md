# WebKit: a garbage collection waits for a lock that nobody gives back, and the page stands

- STATUS: OPEN
- PRIORITY: 150
- TAGS: page,webkit

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

(R1, 26 December 2026. Seen only in Playwright's WebKit on Linux, webkit-2359, WPE; Safari has the same fault by its source, not tried.
Carries on `08-webkit-start-stands-still.md`, fault 2.)

**What stands.** Each Worker of a page and its main thread have a heap of their own. In every one of these stops one Worker's
heap is marking and waits for a lock (frame ending e2414), and the seven helpers wait for it. In 9 of the 11 of this count one or two
more heaps are at the start of a collection: they want to halt the JIT's threads and wait for a lock too (632c7), and
the JIT's threads wait as well. In the other 2 the marking heap stands alone, so a second collection is usual but not needed.
If the main thread is among them, the whole page is silent: no sentence of ours can
appear and no clock of ours runs. If only Workers are, the page answers and "Try again" works.

**How it is told from a fault of ours.** `python3 r1-webkit-stacks/heaps.py STACKS.gdb` lists the heaps that collect.
One or more that wait for a lock (frames 914d4 891a6) are this stop. The other kind,
`r1-a-start-waits-for-an-answer-that-never-comes.md`, has no collection and no lock. gdb works only from outside the box.
The library's base differs in each process, so compare the last five hex digits of a frame.

**How often**: 6 of 225 openings with the WebGPU notice, 5 of 150 without it; 1 more late one with it has no stacks
(table in `r1-a-start-waits-for-an-answer-that-never-comes.md`). The page with the WebGPU notice and the page without it both stop this way.

**What sets it off: found, 26 December 03:30.** `releaseLock()` of a stream's reader. It held the reader's lock (`m_streamLock`) while
it ran JavaScript; a collection falling into it visits the same reader on the same thread and waits for that lock: for itself.
WebKit's bug 330031, mended there on 4 November 2026 (9754a2a9efae); by the source it came with ad57b514bb0d, 28 May. All 12
stops wait for this lock (place 2ae2414 in the library). The other heaps wait for the JIT threads the first one has halted.
A plain page without Dolly (`r1-webkit-stacks/reader.mjs`) stands the same way; its stack (`held-1.2100191.gdb`) has the
frames of late5 and late6, and only the standing Worker waits for the lock.
By the source Safari's branches 7624.2.5 to 7625.2.8 and webkitglib/2.54 have the fault, 7626.1.17 has not; which iOS that is, is not checked.

**Mend on our side:** 716d0358f (`next/reader-release`): the page's four calls are gone, nobody read those streams again.

**Counts.** Plain page, turns of 20 s: with the call it stood in 10 of 15, without it in 0 of 14 (`r1-webkit-stacks/reader-count.log`; stopped early for room).
R4's loop in WebKit, 25 rounds each, ended 03:58: without the mend 5 stops, 4 with this stack (rounds 11, 15, 16, 24), round 5 not shown; with it 2 stops
(rounds 13 and 17), both of the other kind (`r1-a-start-waits-for-an-answer-that-never-comes.md`). 5 against 2 is too few to call it better over all kinds.

**The browser's own pipes** (`pipeThrough`) release their reader through the same function, under the same lock. By the source they cannot stand
there: a collection visits a reader only from its JavaScript object, and a pipe's reader has none. Measured is little: 0 of 3 turns of 15 s.

**Done when** the coordinator has decided on the mend: held since 03:54, until `world.mjs` tells whether the other kind stops in both arms.
