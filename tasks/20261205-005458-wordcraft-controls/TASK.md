# GridCraft's own title bar on the desktop: honour a Craft app's request for no window frame

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: ui,craft

The owner, 5 December 2026: "In WordCraft I don't see plus minus x in top right, but I do in
gridcraft, why?" Then, told why: "If the title bars are different because the grid/word craft code
is different then it's fine.. I don't want to add downstream fixes, do what makes sense on that one,
might not need to do anything."

Why, read from the sources: GridCraft draws its own title bar with the window controls on Linux
and BSD (`apps/gridcraft/src/main.rs`: `window_controls` unless `GRIDCRAFT_SYSTEM_TITLEBAR`, then
`with_decorations(false)`). WordCraft has no such code and asks for the system's frame. On an app's
own page there is no window manager and the window fills the canvas, so WordCraft has no controls
there and GridCraft has its own: upstream's design, nothing to do.

What may need doing is on the desktop. Dolly's winit platform ignores `set_decorations`
(`demos/craft/platform/winit/window.rs`), and `demos/x11/x11-window/x11-window.c` sets no
`_MOTIF_WM_HINTS`, so IceWM should frame every Craft window: WordCraft gets IceWM's controls, as on
Linux, but GridCraft would show IceWM's title bar above its own. To check on a desktop screenshot
first; if so, the platform passes the app's request on (`_MOTIF_WM_HINTS` with no decorations),
as winit's own X11 backend does.

Done when the desktop shows WordCraft in IceWM's frame and GridCraft with its own title bar only,
or the screenshot shows nothing to fix and this closes with it.

## Closed, 9 December 2026

Nothing changed, as the owner allowed: "If the title bars are different because the grid/word craft
code is different then it's fine.. I don't want to add downstream fixes". GridCraft draws its own
title bar by upstream's code; WordCraft asks for the system's frame.
