# SDL's window driver tells every program that the screen is 1280x800

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: sdl,display,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

For the next round that rebuilds SDL anyway (the coordinator, 25 December). Found by R5 by reading, after 01 and 08 saw a bare strip beside
Seven Kingdoms in cher; nothing tried.

**Where.** `demos/sdl2/SDL_dollyvideo.c`, `DollyWinVideoInit`: the display's one mode is a constant, 1280 x 800. The other driver of the file, which
draws straight to the page, reads the real size.

**Who is hit.** A program that chooses its size by the screen's. Seven Kingdoms (`src/OVGA.cpp`, `init_window_size`) asks for the usable bounds
and takes 1024x768, 800x600 or 640x480, the largest that fits. In a tile of about 1100x627 it takes 1024x768, and the last 140 rows are cut off.

**A second cause beside it.** The size cher asks for reaches only a window that can be resized (`DOLLY_INPUT_EVENT_SURFACE` in `DollyDispatch`).
That is right: SDL promises a fixed window its size. cher will scale such a window into its tile (01,
`tasks/20261225-114800-cher-scales-a-window-of-one-size` on `next/cher`), which mends the picture for every program. This need then only makes it
sharper, since the program picks a size nearer to the tile's.

**Open.** A program asks for the bounds before it has a window, and aretha@0 tells a size only to a window, by its RESIZE. So the driver has no
source for the size at that moment. cher writes the size of the next window to `/tmp/cher/state` (`next W H`), but that file is cher's own; SDL
should not read it. Either aretha's space tells the size, which is a contract change to be weighed first, or the driver opens a window of its own at the
start, waits for its RESIZE and closes it, which would flash up and cost time. Decide this before writing code.

**What it rebuilds:** sdl2 and everything on it: SDL2_image, _mixer, _ttf, sdl2-x11 (Xsdl), the ImGui images, Seven Kingdoms, 0 A.D., Xonotic, ClassiCube, the deep
hedger, cyndi, the desktop's GUI programs. An aretha@0 change rebuilds the kernel's part and tina's programs as well.

**Done when** in a tile smaller than 1024x768 `SDL_GetDisplayUsableBounds` gives the tile's size, and Seven Kingdoms starts at 800x600 there, in both browsers.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
