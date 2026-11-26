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

## The owner, 26 November 15:50 (on 9069, main at 2f2e563da, without db0411224)

"classicube is still broken.. I guess anything that captures the pointer is tricky to run in a
window, as soon as it captures the pointer everything just spins..."

The likely mechanism: SDL's relative mouse mode on X warps the pointer back to the window's centre,
while Xsdl keeps moving the server's pointer to wherever the page's pointer is. So after each warp
the next motion jumps back, a large delta every event, and the view spins. db0411224 (a game's grab
only from a click in its window to a click outside) lets the player leave and close the game, but
does not stop the spin. The direction: while a game holds its grab, Xsdl takes the page's pointer
lock (input@0 already does for page programs, on the click that starts the grab) and moves the
server's pointer by the browser's relative motion, so warps hold. It ends when the game ungrabs, or
when the browser ends the lock (its own Esc, which the browser announces when the lock starts). Done
when ClassiCube, Xonotic and 0 A.D. turn their view by the mouse's motion and stop when it stops, in
a window and fullscreen, in both browsers, and the desktop takes the pointer back afterwards.
