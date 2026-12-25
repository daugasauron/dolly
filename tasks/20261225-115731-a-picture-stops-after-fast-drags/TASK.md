# After seven fast drags of the window Blender's picture keeps an old size and draws no new frame

- STATUS: OPEN
- PRIORITY: 210
- TAGS: page,display,gpu

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**Measured**, 25 December, Chrome on the card, the plain page of the bell's image (`bell-foundry`, Blender) as `serve-06-bell2` holds it, by agent 08: the window dragged seven
times fast and nudged once. The picture stayed at 832x558 and drew no new frame for more than a minute.

The bell's own page (`demos/bell`, `/play/`) nudges its box until the picture fits, and there twenty fast drags end at the right size (0.2 s on the bench, 2.2 s in the abbey).
So visitors of the bell don't meet the fault, but every other page of a program that draws with the card itself may.

It isn't the refused surface mended on `next/cher-speed` (that is in cher, tina and whitney). Not looked into: whether the program never hears of the last size, or hears it and
waits for a frame the page never asks for.

**How to know it's done.** Twenty fast drags on the plain page of Blender, a Mojo demo and an SDL game end at the last size with new frames, without a nudge; red before for one.
