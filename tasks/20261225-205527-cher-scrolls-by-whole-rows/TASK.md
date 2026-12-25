# cher's terminal scrolls by whole rows, and a finger's fling stops dead

- STATUS: OPEN
- PRIORITY: 100
- TAGS: cher,smooth

## State

Being built by agent 01 on a branch on next/cher-later since 25 December, 20:55; nothing measured yet.

## The finding

Found by reading the code on 25 December (agent 01), not measured yet. The terminal adds up small wheel deltas exactly, but draws only at whole rows,
so a touchpad or a finger sees jumps of one row however fast the frames come. In the finger code read so far nothing runs on after the finger lifts.
The owner on 25 December: "Things should be smooth and feel native, the smallest lags are problematib".

Wanted: the terminal's scrollback and whitney's scrolled views move by pixels, follow a finger or touchpad 1:1, and run out after a fling; a touch stops
them. Programs that take the wheel themselves keep getting whole rows. Agent 01 builds it on a branch on next/cher-later.

Done when: demos/cher/test/feel-measure.mjs, extended to scrolling, shows before and after in Chrome and Firefox with no frame later than one screen
interval on a quiet PC, and native tests cover the offset, the fling and the edges.
