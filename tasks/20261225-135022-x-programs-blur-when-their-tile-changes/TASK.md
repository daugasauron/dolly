# An X program in cher is enlarged or shrunk as a picture, not told its new size (01, 25 December 2026)

- STATUS: CLOSED
- PRIORITY: 190
- TAGS: cher,x11,gtk,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What people meet.** Galculator, Geany, PCManFM, gpicview, Evince, mtPaint and donna open in the size of the tile they get. Enlarge
the tile, or let a second window halve it, and cher scales the same pixels: coarse letters, or tiny ones.

**Seen.** Blender in an X window of cher6, opened in a tile of 800 wide and then made the whole screen: the 800 pixels drawn twice
as large (`scratch-01/env/cher6/o-x/pc-14-xwhole.png`). The other programs open the same way (`/usr/share/cher/run x`), not tried one by one.

Everything below is read from the sources, nothing run.

**Does our X server know RandR? No.**
- The extension is in the X server's source, but it only shows itself once a screen has called `RRScreenInit` (`randr/randr.c`,
  `RRExtensionInit`). Our screen, `demos/x11/xsdl/sdl.c`, never does. Our logs of X programs say `extension "RANDR" missing`.
- Its window is made without `SDL_WINDOW_RESIZABLE`, so SDL's driver drops the size cher asks for, and cher scales the window instead.

**Would the programs follow?**
- GTK 3.24.52 (the Galculator, Geany and PCManFM kind): yes. A program lays itself out again when its window is given a new size, and it reads the
  screen's new size (for its menus) when the root window's size changes, with or without RandR.
- Blender and Godot read their window's size too; I have not read their code for this.
- Nobody gives the window its new size yet: `run fit` does it once at the start, and `x-focus` after that only brings new windows inside.

**The mend, all in `demos/x11`; nothing in the core.**
1. `sdl.c`: a resizable window; on a new size a new screen surface, `RRScreenInit` at the start and `RRScreenSizeNotify` on a
   change. Upstream's Xephyr does exactly this in the same kdrive (`hw/kdrive/ephyr/ephyr.c`, `ephyrRandRSetConfig`,
   `ephyrResizeScreen`), so the way is known. The size arrives on SDL's input thread and must be handed to the server's thread, as
   the pointer's capture is already. Several sizes waiting: only the last counts, or a dragged border makes a surface a step.
2. `x-focus.c`: when the root changes size, the program's main window gets the root's size, and dialogs stay inside.
   About 100 to 150 lines in all, my guess.

**What it rebuilds.** `xorg-server` and `xdotool` (which carries `x-focus`), then the images that hold them: `desktop`, `pi-desktop`,
`cher-phone`. cher fetches both as packages. No GTK program is rebuilt.

**To watch.**
- The desktop uses the same server: under solo its window would follow the page too, and IceWM must follow the root. Either that is wanted and
  tested, or resizing is an option of the command that only cher gives. I would begin with the option.
- A game that has asked X for a fixed size keeps it, and would stand in a corner of a larger screen instead of being scaled.
- GTK's scale (`GDK_SCALE`) stays the one of the start.
- Test: a GTK program in a tile, then whole, then halved, in both browsers: its window's size by xdotool, and a line one pixel wide that is still one pixel wide.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
