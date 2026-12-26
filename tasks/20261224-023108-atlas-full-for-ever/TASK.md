# A full glyph atlas never empties: a C program loses whole lines for good, a Mojo program ends

- STATUS: CLOSED
- PRIORITY: 180
- TAGS: audit,bug,whitney,terminal,parked

## State
Found by reading, 24 December 2026, at main f238e231c (code as 069e5a4c0; the same on round/0.1.12). Nothing is changed.

**Seen** for C, 24 December, natively on the PC, on the CPU, with the tree's own Mojo and C and a stand-in for the window's files (`work/swarm/audit/scratch-A5/show`: `sh build.sh [TREE]`, then `sh run.sh letters PIXELS FIRST COUNT`), 50 new Chinese letters a frame. **Not seen** with 2,000 letters at 23 pixels: they fit. The Mojo terminal's end was read, not run.

| Text's size | First line that fails | After it |
| --- | --- | --- |
| 23 | after 3,200 letters | any new letter -1, "Close" too |
| 32 | after 1,700 | the same |
| 46 (23 on a scale of 2) | after 900 | the same |
| 69 (23 on a scale of 3) | after 400 | the same | A relative of 20261224-021704's fault (two text sizes in one frame), not the same: that one empties the atlas too early, this one never.

## The finding
`demos/whitney/whitney/text.mojo`, `Atlas.glyph`: letters go into one mask of 1024 by 1024 (:88), and where none fits it raises "the glyph atlas is full" (:156). Only `size()` (:111), a change of the text's size, empties it.
Bold and italic take their own room. Latin text never gets there. On a phone's screen 400 different letters do: a few pages of Chinese or Japanese. An old letter is still drawn; a plain word whose letters had not come before is not.

- C: `whitney_text` (`demos/whitney/abi.mojo:219-228`) answers -1. The line with one new letter is not drawn, nor any later line with one. No C program found looks at the -1.
- Mojo: the error goes up through the program's drawing. `demos/mojo-terminal/terminal.mojo:311` (`screen.present()`) has no `try` round it, so the terminal ends, and with it the shell in it. adele and enya draw the same way.

**The same kind, by reading:** `whitney_image_rows` twice on one image with a blit between, in one frame: the rows are taken up at the draw, so both blits show the last content. `whitney.h:50-56` warns for release and resize, not for this.

## Ways to reconcile
Recommended: with 20261224-021704, whose atlas for several sizes has the same need: when it is full, start it anew at the next frame's beginning, and draw this frame's letters that do not fit as blanks rather than fail. Rebuilds whitney and what links it.
Or: a larger mask when full (it moves the end, and the mask is uploaded in whole rows).

## Done when
A program that draws 5,000 different letters over many frames shows each of them, and the terminal survives `cat` of such a text.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
