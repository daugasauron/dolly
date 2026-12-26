# GPicView, PCManFM and mtPaint call X directly, so they need a change before GTK can lose its X11 backend

- STATUS: CLOSED
- PRIORITY: 140
- TAGS: audit,gtk,x11,cher,parked

## State
Found by reading, 24 December 2026, in the sources round/0.1.12 (edf841846) builds from. Not built, not run. Nothing is changed.
Belongs to 20261224-020035, whose table lists them as moved by the tile alone (`run gtk`) and not yet seen.

## The finding
GTK 3's `dolly` backend shows these windows without an X server, but the programs' own code asks the X server too:

| program | where | what follows |
|---|---|---|
| GPicView 0.3.1 | `src/working-area.c:51-75`, called when a picture is fitted to the window (`src/main-win.c:453`), with no check | it takes an X display out of a display that is none, and calls Xlib with it. Likely a crash when a picture opens (a guess) |
| PCManFM 1.4.0 | `src/pcmanfm.c:226` at every start; `src/desktop.c` in 12 places, for the desktop's background and icons only | the start reads a wrong number, probably without harm (a guess); the desktop mode cannot work |
| mtPaint | `src/mygtk.c:6111-6114` (the screen's DPI), `:1600` (moving the pointer), `:2660-2672`, under `#ifdef GDK_WINDOWING_X11` | wrong while GTK has both backends; right by itself once GTK is built without X |

Built against a GTK without X, GPicView and PCManFM do not compile (`gdk/gdkx.h`).
Evince and Geany are fine: they ask first (`GDK_IS_X11_DISPLAY`). Galculator and NetSurf name nothing of X.

## Ways to reconcile
1. Recommended: GPicView asks GDK for the monitor's work area, which GTK 3 has, in place of the 90 lines of Xlib. PCManFM is built without its desktop mode. mtPaint needs no patch, only the GTK without X.
   Rebuilds these three packages. No core.
2. Drop GPicView: PhotoCraft and Ladybird show pictures too. A choice of the catalog.

## Done when
Each of the three opens a file in a cher window in a browser test, with no X server, and builds against a GTK 3 without its X11 backend.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
