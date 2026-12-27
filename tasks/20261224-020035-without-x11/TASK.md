# X11 out of Dolly: what still takes it, and the order to take it out

- STATUS: CLOSED
- PRIORITY: 180
- TAGS: x11,cher,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**The plan, program by program,** with corrections to what stands below (Wine never reaches X11; Ladybird on whitney still waits for Qt while it is built), is in `plan.md` beside this task.

**What was to be done, and what stopped it.** The owner wants X11 deprecated in favour of cher (windows as files in `/dev/win`).
Most programs that name X use it only to open a window, and Dolly's own drivers already open one on cher. What is left is link lines,
Blender's window, Qt, the X desktop itself, and one hole in the window contract: windows cannot say how they belong together.
Proof that it goes: Godot's Lantern Drift in a cher window in Dolly, no X in its image
(`scratch-07/shots/godot-cher-2.png`; branch `swarm/without-x`, last commit 3960d5f3d; nothing on main is changed).

**Measured.**

- Packages outside `demos/x11` that name or install a package of X, counted from the recipes: 28 on main, 21 after Godot, zenity and
  the four Craft programs moved, 10 after the SDL cut. Again: `python3 -I work/swarm/scratch-07/x-inventory.py TREE`.
- Lantern Drift in a cher window, 1600x1000, Chrome, RTX 5070, busy PC: 809 frames in 25 s, 32 a second. The same run straight on the
  page was not made, so the window's cost is unknown.
- Emacs without X (pure GTK on cher) against Emacs in an X server: starts in 0.8 to 0.95 s against 1.15 to 1.2; page down 15 ms against
  23; letters 15 to 19 ms against 16; a copy reaches Dolly's clipboard, today it does not; C-g ends a shell command in 0.2 s, today not within 60 s.
- Built and run in Dolly without X: Godot, Mousepad, Evince, Emacs. Built, not run: zenity. Everything else below: recipes only, pinned
  and linted, **never built**.

### The 21, and what takes X from each

| Packages | What of X they use | What takes it out | How far |
|---|---|---|---|
| `sdl2-x11`, `cimgui`, `amy-gui`, `cyndi`, `system-monitor`, `imgui-x11`, `gpu-window`, `xonotic-build`, `rts-build`, `zero-ad-deps` (10) | SDL's X11 driver, by link line; ClassiCube too, whose build alone needs it | **the SDL cut**: link `sdl2`, whose driver (`demos/sdl2/SDL_dollyvideo.c:448`) opens `/dev/win` windows; `sdl2-x11` and `imgui-x11` then have no user | recipes, commit 1320ea91b |
| `cher-phone` | an X server, xterm and xeyes for one demonstration tile, and `gpu-window` | drop the tile | recipe, same commit |
| `gtk-build`, `libepoxy` | GTK 3 and 4 are built with their X11 backend beside Dolly's | build Dolly's alone; first `icewm`, `libxft` and `dmenu`, which build there, go with the X desktop | not begun |
| `blender-deps`, `blender` | GHOST's X11 window (`demos/x11/x11-window`) beside its window on the page | GHOST's Dolly window (`demos/blender/ghost`) opens `/dev/win`, as Godot's driver does | not begun; the largest piece |
| `qtbase` | the xcb plugin; libxkbcommon | Ladybird on whitney needs no Qt; or Qt's Dolly plugin alone. libxkbcommon is a keymap library and may stay | not begun |
| `desktop`, `office`, `classroom`, `fullscreen-bar`, `pi-desktop` | they are the X desktop | the workspace on cher (`swarm/x11-personas-on-cher`, not built), once the owner has seen it | the owner's word |

Not among the 21, since they name no X package but start an X server as a tile: Mousepad, Evince, Geany, NetSurf, GPicView, Galculator, PCManFM
(`swarm/x11-gtk3-on-cher`), Emacs (`swarm/x11-emacs-pgtk`), mtPaint and Donna. All but Donna have a tile without a server on `swarm/without-x`.

### The order

1. SDL and `cher-phone`: 28 to 10 with Godot and Craft. Only link lines; one build each, 0 A.D. and Xonotic the long ones.
2. GTK 3 programs and Emacs: done and tested for Mousepad, Evince and Emacs.
3. Blender's window.
4. The X desktop, `gtk-build`, `libepoxy`, then `demos/x11` (4,531 lines in git) goes.

1 and 4 belong in one release: after 1 the SDL programs, Godot and Craft no longer open as windows on the X desktop.

### Where: what cher and whitney still lack

- **A window cannot name its parent, nor be a menu.** `host/aretha/aretha.h` has title, size, damage, fill, cursor and surface; nothing
  says "this is a dialog of that window" or "a menu at this place". So a toolkit draws dialogs, menus and tooltips inside its main
  window and is a small window manager itself: `demos/gtk/gdk-dolly/gdkwindow-dolly.c:485` onward, layers, titles, moving, 1,355 lines
  in that file. The menus end at the window's edge, and cher does not know of a second document's window.
- **GTK 4 has no `/dev/win`**: `demos/gtk/gdk4-dolly` draws on the page only (`grep -r dev/win demos/gtk/gdk4-dolly` finds nothing). Donna and Ghostty wait for it.
- **The clipboard carries text alone, 256 KiB**: no picture from PhotoCraft to WordCraft. X carried them between programs of one server.
- **Nothing tells a program where text is typed**, so an input method or a phone's keyboard cannot be placed or raised by it. Read from
  the header, not measured.

**What it would unlock.** Every graphical program on one window system, on a phone too: an X window is a whole X screen scaled into a
tile. No X server to start for each program, about 3 MB less to fetch for the first (from pack sizes), 4,500 lines and 19 packages fewer.

**Ways to do it.** The SDL cut, GTK and Blender need no change of contract and none of the seed; each rebuilds its own images. Naming a
parent takes one more `ctl` line ("parent ID X Y"), stored for the manager as `cursor` is: it changes aretha@0, so the kernel and every
image. Weigh it against leaving dialogs inside their window, which works today and costs a phone nothing.

**How to know it's done.** `x-inventory.py` prints 0 packages; no file of `demos/*/Dollyfile-*` names `demos/x11`; each program of the
table has a passing browser test under cher in Chrome and Firefox, at a PC's and a phone's size.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
