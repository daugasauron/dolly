# cher: a window that keeps its size is scaled into its tile

- STATUS: OPEN
- PRIORITY: 90
- TAGS: cher,sdl

Seven Kingdoms, opened alone in cher3 in a page of 1100x684, drew 1024 pixels wide in a window of 1100: a bare strip at the right, and
probably some 140 of its 768 lines cut off below (read from one picture). Its window can't be resized, so SDL's dolly driver doesn't
hand it cher's size; it chose 1024x768 because that driver calls every screen 1280x800 (R5, from the sources, not run).

For the next version, not the round:
- cher draws a window whose picture keeps another size than its tile scaled into the tile, its proportions kept, in the middle, and
  turns the places of pointer and fingers back by the same factor (`forward` in `demos/cher/desk.mojo`).
- One factor for both, computed in one place, so that a press is never beside what is seen.
- The driver's screen size is R5's, with SDL's next build.

Done when Seven Kingdoms' whole menu is seen in a tile, on a PC and on the emulated phone, and a press on "Credits" opens the credits.

donna's black strip is another thing: its X window came after `fit` (`/usr/share/cher/run`) had given up, most likely. `fit` now
counts its 20 seconds from the first window. Not run yet.
