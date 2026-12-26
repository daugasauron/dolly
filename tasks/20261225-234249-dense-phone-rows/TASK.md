# Who keeps within 2304 rows on a phone of 390 x 844 at density 3

- STATUS: CLOSED
- PRIORITY: 190
- TAGS: phone,display,sdl,craft,hedger,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

The page's resize event names 1170 x 2532 pixels; display@0 (and gpu@0 before R1's `9e7b72785`) takes at most 2304 rows. The bound itself: `05r-display-pixel-count.md`.
Played in Chrome: only cyndi. All others by reading in tree-04v, 25 December, 23:42; nothing repaired but cyndi.

| Program | Keeps within? |
| --- | --- |
| cyndi | No, until tonight: only a cursor at density 3, the old image (9319) as well; at density 1 it draws. Mended on `swarm/cyndi-look`, not yet played. |
| dominoes, onedrawing (and biscuit), footstep, glasslight, doesitfly, grown, anygear, singingplate | Yes: width and height brought down by one factor, the shape kept. |
| tina's programs (cher and what stands on it) | Yes: `fit` in `demos/tina/tina/leases.mojo`, tested there. |
| Any resizable SDL window straight on the page (deep-hedger's `dh-gui`; amy's window if started so) | No: `demos/sdl2/SDL_dollyvideo.c` takes the event's size, as with cyndi. One factor there would mend them all; it rebuilds SDL's dependents. |
| SDL programs of a fixed size (no `SDL_WINDOW_RESIZABLE`) | Not touched: they keep their own size. |
| amy's window in the desktop or in cher | Not touched: its size is the window manager's. |
| WordCraft, GridCraft, DeckCraft, PhotoCraft (`demos/craft/platform/winit/event_loop.rs`, line 251) | No: the event's size goes on uncut to the gpu surface. Whether they stick depends on R1's change in their image: play one. |
| Qt and GTK 3 and 4 straight on the page | Draw: a refused size leaves them at the one they started with, 1170 x 2304, shown stretched by a tenth. |
| Godot | Starts at 1170 x 2304, and its frames are cut at 2304 rows; a refused resize leaves the size as it was. |
| Blender | Cuts the height alone (`GHOST_SystemDolly.cc`, line 632): stretched by a tenth. |
| Slopyard | Not touched: a fixed size. |

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
