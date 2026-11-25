# ClassiCube on the desktop takes the mouse from X: the owner can't get the pointer back to close it

- STATUS: OPEN
- PRIORITY: 255
- TAGS: bug,desktop,x11,classicube,owner,0.1.9

The owner (2026-11-26, about 07:20), on the desktop served on 9069 (`21500c1e2`): "Its a lot better,
nice! Still some issues though. And classicube is still completely broken, it takes over the mouse
from X so can't close the program after opening it etc."

The games test checked that the fullscreen chord works while ClassiCube holds the pointer, but not
that a person can get the pointer back and close the game.

## Done when

- The owner's steps in a browser test, in Chromium and Firefox: ClassiCube opened from its tile;
  the pointer back on the desktop by an obvious way, with no key the outer browser takes; the game
  closed from its window's close button or its own menu; the desktop usable afterwards.
- A game takes the pointer only when the player asks for it (a click in its window), as desktop
  games do in a window, and the way to release it is the game's own (its pause menu) or one the
  desktop shows. Read what ClassiCube's SDL path asks of X (a pointer grab, relative mouse mode)
  and what Xsdl does with it (the browser's pointer lock or not).
- The same checked for Seven Kingdoms, Xonotic, 0 A.D. and Lantern Drift, which also take the
  pointer.
