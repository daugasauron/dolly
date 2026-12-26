# A program that draws all the time makes the letters typed beside it slow

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: gpu,latency,input,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

Seen in the 3D window manager (`swarm/wm-3d`, demos/shakira), Chrome, 2560x1440, on this PC's card, 24 December. 30 single
keys into a terminal window, from the key's event to its letter in the browser's own picture (screencast). One run a row
unless it says otherwise, load average 36 to 52 from other builds, so the machine was never quiet.

| beside the terminal | build | median | nine of ten | worst | seen |
| --- | --- | --- | --- | --- | --- |
| nothing, no room (terminal alone) | - | 16-17 ms | 21 | 97 | 30 |
| nothing, in the room | shown-9 / shown-10 | 18 / 21 ms | - / 28 | 26 / 29 | 30 / 30 |
| a web page standing still | shown-9 / shown-10 | 17 / 19 ms | 27 / 26 | 28 / 28 | 30 / 30 |
| the paper king, moving | shown-9 | 167 ms | 284 | 309 | 30 |
| the city, moving | shown-9 / shown-10 | 192 / 94 ms | 237 / 152 | 299 / 393 | 30 / 30 |
| ClassiCube | shown-9 | 230 ms | 440 | 2257 | 29 |
| all four | shown-9, three runs | 258, 295, 240 ms | 343, 416, 399 | 434, 465, 445 | 30, 29, 25 |
| all four | shown-10, two runs | 71, 49 ms | 125, 242 | 284, 436 | 30, 30 |

shown-10 has one change that bears on this: for 1.2 s after a key the windows behind cause a new picture four times a second
at most. So the window manager's own part is mended as far as it goes; a second or so of drawing neighbours is still felt.

Doubts:

- One run a row at a changing load; two runs of one build differ by 71 and 49 ms. Rows closer than that say nothing.
- shown-9's city row: the terminal had come up narrow and part of the city lay in the area searched for the cursor.
- "All four" can be quicker than the city alone (49, 71 against 94): not explained, perhaps only the spread.
- The screencast costs time itself, the same in each row.

Where the time goes is not known. The card was 21 to 37 % busy at the median, sampled twice a second over whole runs, their
start included: it is not full on average, but that does not show short queues. Not tried: a neighbour held at 10 pictures a
second (the kernel has no SIGSTOP to hold it from outside).

Where to look next: stamps on one key at five places (page, ring read by the manager, record read by the terminal, the
terminal's present, the manager's present on the page). Then it is seen whether the letter waits in the manager's loop, for
the GPU worker's queue (`queueFull` in `host/gpu/worker.mjs`: three frames on their way), or for a processor.

Repeat: `scratch-01/room/near.sh TREE "NAME=TITLE"` in `heavy`; look at `shots/after-NAME.png` for who stood there.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
