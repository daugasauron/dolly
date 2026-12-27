# Closing an X program's window loses unsaved work without a question

- STATUS: OPEN
- PRIORITY: 260
- TAGS: cher,x11

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

Priority: high. Found reading, 25 December, by 01; in cher8's last build if it starts after it.

What happens: Mousepad with typed text, then cher's × or leader q. The window is gone, the text too, no question.
The same for every program in an X window: Geany, Mousepad, Emacs, GIMP-like ones, Godot since it is a window.

Why, from the source:
- cher sends `CLOSE` to the window (`demos/cher/desk.mojo`, `close_focused`). SDL gives the X server
  `SDL_WINDOWEVENT_CLOSE`, and `demos/x11/xsdl/sdl.c` answered it with `GiveUp(SIGTERM)`: the server ends, its
  clients lose their connection. SDL also ends its events by itself at the last window's close (its hint
  `SDL_HINT_QUIT_ON_LAST_WINDOW_CLOSE`), so leaving out `GiveUp` alone would have left a server without keys.
- `WM_PROTOCOLS` is an ordinary property: our X server passes it, and a ClientMessage, whole. Nobody sends
  `WM_DELETE_WINDOW`, since cher's X server has no window manager; under IceWM in the desktop, IceWM's own × does.
- The programs are ready: GTK 3 sets `WM_DELETE_WINDOW` on its top-levels, and `demos/x11/x11-window/x11-window.c`
  (Godot, Blender, the Craft programs) sets it and makes it its close event.

The mend, on `next/cher` (about 80 lines in `sdl.c`; the whole X server built natively on this PC with
Xorg's own source, nine cases with a GTK program passed; not run in Dolly yet):
- A close asks the window with the keyboard, or else the topmost, if it takes `WM_DELETE_WINDOW`.
- The server ends as before for a program that does not take it, and at a second close if the window asked is still
  there and nothing was pressed since: the program hangs, or its question is passed over. Two closes within a second
  are one, so a double click on × does not pass over the question. After Cancel, the next close asks again.
- A program with two windows loses the one in front, no longer both.
- The test (`x-dialog-browser.mjs`): text typed, close, question, Escape, the text still there and saved; then text,
  close, close again, ended.

Still open after it:
- A whole desktop in one window (`desktop`, `pi-desktop`): its × ends the server with all in it, as today. Its
  windows' frames are IceWM's and take no such message.
- A terminal with an editor in it: cher's close hangs the shell up. Not looked into.

What rebuilds: `xorg-server` alone for cher, which fetches it as a package; in a round also what installs it: desktop,
cher-phone, office, classroom. No core.
The same files as the RandR mend (`01-x-programs-blur-when-their-tile-changes.md`), so both in one build.
