# cher: a window that keeps its size is scaled into its tile

- STATUS: OPEN
- PRIORITY: 90
- TAGS: cher,sdl

Seven Kingdoms, opened alone in cher3 in a page of 1100x684, drew 1024 pixels wide in a window of 1100: a bare strip at the right, and
some 140 of its 768 lines cut off below, "Quit" among them. Its window can't be resized, so SDL's dolly driver doesn't
hand it cher's size; it chose 1024x768 because that driver calls every screen 1280x800 (R5, from the sources, not run).

Written on next/cher, not built (25 December): a window that keeps another size than its tile is shown as large as the tile holds it,
proportions kept, in the middle (`Desk.picture`, the one place for the factor); pointer and fingers go through it, and beside the
picture a press goes nowhere. First, as before, it gets the room its neighbour can spare, since a picture in its own size reads
better. Up to 32 CSS pixels less than the tile is a size rounded to letters, and left. The wheel had the window's place taken off how far it turned; it no longer has.
`demos/cher/test/cher-tiles.mojo` holds 1024x768 in 948x626 and presses its corners. The driver's screen size is R5's, with SDL's next build.

Done when Seven Kingdoms' whole menu is seen in a tile, on a PC and on the emulated phone, and a press on "Credits" opens the credits.

donna's black strip is another thing: its X window came after `fit` (`/usr/share/cher/run`) had given up, most likely. `fit` now
counts its 20 seconds from the first window. Not run yet.
