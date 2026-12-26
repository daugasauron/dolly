# Every window driver has its own key table and its own idea of a wheel notch, so one notch is 1, 2.5 or 3.8 steps

- STATUS: CLOSED
- PRIORITY: 160
- TAGS: audit,input,ports,display,parked

## State
Found by reading, 24 December 2026, at main e9130c6ac (the code is 069e5a4c0's). Not run. Nothing is changed.

## The finding
input@0 gives a key by the browser's name and a wheel by the browser's unit (`host/input/input.h:24-36`). It
says neither which key code that is on a PC nor how much a wheel's notch is, so each driver decided again.

**The wheel.** Steps a program sees for one notch of Chrome's 100 pixels, for one line, and for one page:

| Driver | 100 px | line | page |
| --- | --- | --- | --- |
| SDL (`demos/sdl2/SDL_dollyvideo.c:188-197`), Godot (`demos/godot/platform/display_server_dolly.cpp:329`), Blender (`demos/blender/ghost/GHOST_SystemDolly.cc:554`), Slopyard (`demos/slopyard/src/main.c:476`) | 3.85 | 1 | 30 |
| ImGui on whitney (`demos/whitney/imgui/imgui_impl_whitney.cpp:153`) | 2.5 | 1 | 10 |
| raylib (`demos/slopyard/Dollyfile-raylib:206-212`) | 1 | 1 | 3 |
| GTK 3 and 4 (`demos/gtk/gdk-dolly/gdkevents-dolly.c:544`, `gdk4-dolly/gdkevents-dolly.c:426`), Qt (`demos/qt/qpa-dolly/qdollyinput.cpp:268`) | 1 | 1/3 | 10 |
| Wine (`demos/wine/dlls/winedolly.drv/dolly.c:356`) | 1 | 1/3 | 3 |

SDL, Godot, Blender, GTK, Qt and Wine all have the same notion of a step: one notch. So under SDL a notch in
Chrome passes about four weapons or zoom steps, and the same ImGui program scrolls half again as far on SDL as on
whitney. The 26 pixels are a terminal row, right for the terminal and copied from it into SDL, and from SDL
("as Dolly's SDL port counts") into the others. Qt's comment has the right rule: a notch is 100 pixels or 3 lines.

**The keys.** Ten tables from the browser's `code` to a toolkit's or a PC's code: Blender (`GHOST_SystemDolly.cc:330`),
GTK 3 and 4 (`gdkkeys-dolly.c:58`, the same 106 rows twice), Ladybird (`demos/ladybird/ui/Keys.cpp:32`),
the Mojo terminal (`demos/mojo-terminal/keys.mojo:21,60`), SDL (`SDL_dollyvideo.c:178`), raylib
(`Dollyfile-raylib:112`), ImGui (`imgui_impl_whitney.cpp:43`), Wine (`keyboard.c:43`), x11-window
(`x11-window.c:51`). Most must end in a toolkit's own names, so this repeats less than it seems; the two GTK
files are a plain copy.

**The interrupt key.** A program that takes the page wants Ctrl+C as a key. The same lines that clear ISIG and
put it back are in winit (`demos/craft/platform/winit/window.rs:34`), Godot (`:629`), GTK 3 and 4
(`gdkdisplay-dolly.c:41`), Qt (`qdollyintegration.cpp:43`), tina (`processes.mojo:91`), Xsdl (`sdl.c:960`)
and cyndi (`cyndi-io.c:56`). SDL, raylib, Blender and Wine lack them: on the page Ctrl+C there interrupts the program.
For a game that is a way out; for Blender and Wine, where it is Copy, it looks like a loss. That part is a guess until tried.

Not known: what Firefox sends for a notch here. `host/input/input.mjs:737` reads `deltaY` before `deltaMode`,
on which Firefox's unit may depend. Measure it before the numbers are fixed.

## Ways to reconcile
1. Recommended: SDL, Godot, Blender and ImGui-on-whitney take Qt's rule (100 pixels or 3 lines are a step), each a
   few lines in a demo; whether a page is 3 or 10 matters to nobody. Write the rule once, in `docs/display.md`
   under Input. Rebuilds: `sdl2` and what links it, Godot, Blender and the whitney ImGui programs; nothing of the
   core. Batch it with the next SDL change. Slopyard's zoom and ClassiCube's hotbar are tuned to today's
   numbers: look at them once.
2. GTK 3's and 4's key tables become one file that both recipes read.
3. Blender and Wine clear ISIG as the others do, if a try shows that Ctrl+C ends them.
4. Not recommended now: a notch count or PC key code in input@0's record. It would end the tables, but changes the
   record that every program is built against.

## Done when
One notch is one step in SDL, Godot, Blender and ImGui on whitney, in Chrome and Firefox, and the document says so.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
