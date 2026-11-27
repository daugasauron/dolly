# Desktop: two games at once, the pointer captured by one window and the keys going to another

- STATUS: OPEN
- PRIORITY: 165
- TAGS: bug,desktop,x11,games,owner,0.1.9

The owner (2026-11-28, 00:15), on the desktop served on 9069 (main `9325cc926`): "when I start
multiple games at the same time, the one thats in "focus" is buggy, like one window receives mouse
capture but the keyboard goes to another."

The pointer capture is per window: Xsdl grabs for an SDL game (`_DOLLY_POINTER_CAPTURE`), and
x11-window grabs for Godot's games. The keys go to X's input focus, which IceWM moves on a click.
Not yet reproduced. To find out:
- which pair of games (SDL and SDL, SDL and Godot, Godot and Godot);
- whether the capture follows the clicked window (Xsdl's deferred grab, x11-window's own grab);
- whether IceWM's focus follows a click while another window holds the grab.

## Done when

Two games started together each take the pointer and the keys when clicked, and give both back at
Escape, in Chromium and Firefox (a desktop test with two games).
