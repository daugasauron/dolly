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

26 December, 16:28, agent 10, Pi GPUI on the image before the href mend, beside the big build (load 35 to 51), 240 wheel steps, two plays a
browser: Chrome 224 to 252 pictures, GPUI's own frame 14 ms in the middle; Firefox 152 to 232 (about 80 % over all), 18 to 20 ms. The
smallest window gives 239 or 240 in both, so the way to the screen keeps up and the loss lies in GPUI's own frame. Next: split that frame
in both browsers and find what is made anew although only the scroll position changed; the final numbers on the quiet PC.

26 December, 16:58, agent 10: the split of Pi GPUI's frame is alike in both browsers. A long answer is one message, and GPUI's list leaves
out whole messages only, so all its paragraphs (150 in the test) are laid out, shaped and painted in every frame, in sight or not. Mend
in trial on swarm/pi-gpui-scroll, only demos/pi-gpui: an answer remembers where its blocks lie and builds those in sight. Goes into the
release if measured and green by 19:45, else into the next version.
