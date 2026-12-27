# After seven fast drags of the window Blender's picture keeps an old size and draws no new frame

- STATUS: CLOSED
- PRIORITY: 210
- TAGS: page,display,gpu,parked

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

### Found by R5, 25 December: the size reaches Blender, its drawing backend does not take it

Belongs to `06-a-picture-stops-after-fast-drags.md`. Twenty sizes in 0.3 s, eight times over, Chrome on the card (`scratch-r5/drags.mjs`, logs beside it).

| program | ended at the last size | what else was seen |
|---|---|---|
| Blender (bell image, 9396/bell/) | 5 of 8 (two runs before: 3 of 5 and 4 of 8) | wrong ones stayed wrong until the next resize |
| Mojo (gravity, 9391) | 8 of 8 | one took more than 0.5 s |
| SDL (ClassiCube in `default`, tree-fewer's images) | 8 of 8 | |

- **The page did its part.** In the wrong cases the ring was empty (every record read), none was dropped, and Blender went on presenting about 25 frames a second,
  at an old size: in one case the third of the twenty. A moved mouse and a click did not change that. So the report's "no new frame" was not seen here, only the old size.
- **The cause, read and not yet proven by a mend:** `WGPUContext::activate()` (`demos/blender/webgpu/wgpu_context.cc:153`) is the only place that takes the window's new
  size. Blender calls it when the drawing context changes: `wm_window_make_drawable` returns at once for the window that is drawable already. Whether a resize is followed
  so depends on something else switching the context in between.

**Wanted.** The backend takes the window's size at the start of each frame, as well as in `activate()`. That is Blender's recipe, not the page: it rebuilds the Blender images and
nothing of the core. Until then the bell's nudge is the right way round it for its own page.

**Done when** `drags.mjs` ends at the last size 20 times of 20 on Blender's plain page, in Chrome and in Firefox.

R5 writes the mend on `next/blender-size`, without a build; it goes with the next build of Blender.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
