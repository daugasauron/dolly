# WebKit: a garbage collection waits for a lock that nobody gives back, and the page stands

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: page,webkit,parked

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
WebKit's bug 330031, mended there on 4 November 2026 (9754a2a9efae); by the source it came with ad57b514bb0d, 28 May. All 14
stops with a stack wait for this lock (place 2ae2414 in the library). The other heaps wait for the JIT threads the first one has halted.
A plain page without Dolly (`r1-webkit-stacks/reader.mjs`) stands the same way; its stack (`held-1.2100191.gdb`) has the
frames of late5 and late6, and only the standing Worker waits for the lock.
By the source Safari's branches 7624.2.5 to 7625.2.8 and webkitglib/2.54 have the fault, 7626.1.17 has not; which iOS that is, is not checked.

**Mend on our side:** 716d0358f (`next/reader-release`): the page's four calls are gone, nobody read those streams again.

**Counts.** Plain page, turns of 20 s: with the call it stood in 10 of 15, without it in 0 of 14 (`r1-webkit-stacks/reader-count.log`; stopped early for room).
R4's loop in WebKit, 25 rounds each, ended 03:58: without the mend 5 stops, 4 with this stack (rounds 11, 15, 16, 24), round 5 not shown; with it 2 stops
(rounds 13 and 17), both of the other kind (`r1-a-start-waits-for-an-answer-that-never-comes.md`). 5 against 2 is too few to call it better over all kinds.
World's real start (`r1-webkit-stacks/world.mjs`, `world.log`, 04:05 to 04:21): with the mend 42 of 42 ready; without it 36 of 40, 4 stood. The last two (04:18:20,
04:19:59) are this kind by their stacks (`world-3.*.gdb`). The first two (04:13:40, 04:15:20) have no stack; that they are this kind is concluded: the page
did not answer either, and in this stop the main thread stands too. A weakness of this count: the arms took turns strictly, so the mend always had the even starts,
and all four stops were starts 5 and 11 of a browser. The stacks tell the kind, the count alone does not tell the mend's effect.

**The browser's own pipes** (`pipeThrough`) release their reader through the same function, under the same lock. By the source they cannot stand
there: a collection visits a reader only from its JavaScript object, and a pipe's reader has none. Measured is little: 0 of 3 turns of 15 s.

**Decided 26 December, about 04:17:** the mend goes in (coordinator); R4 joined it (round/last-page). The front page's test then passed whole
in Chrome, Firefox and WebKit (R4's report). **Done when** it is in main.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
