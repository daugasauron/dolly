# PhotoCraft on the desktop: no IceWM title bar, and its border does not resize it

- STATUS: OPEN
- PRIORITY: 150
- TAGS: bug,desktop,x11,photocraft

Moved from `20261127-080352-desktop-owner-1127` (the owner, 2026-11-27: Voxel Flyover's and
PhotoCraft's windows too large at startup to resize). On main since round 019h (`9325cc926`, served on
9069) PhotoCraft opens within the screen, at 80,25 to 1521,876, but IceWM draws no title bar on it
(its own UI's bar is at the top), only its 1-pixel border, and a drag of its right border (x 1521) in
Chromium leaves it as it was and takes its focus away (`work/desktop-serve6/build/probe/window-fit.mjs`,
`build/desktop-evidence/chromium-fit-photocraft-resized.png`). PhotoCraft's window comes from
x11-window (`demos/photocraft/platform/winit/window.rs`), which sets no Motif hints, so something
gives this window other frame decorations than Voxel Flyover's (whose border resizes it in Chromium):
its WM_NORMAL_HINTS after PhotoCraft's own resizes, a maximized state, or IceWM's options.

Also seen: in Firefox, a drag at the canvas's last column (Voxel Flyover's right border at x 1599)
does nothing, where Chromium's resizes it.

## Done when

PhotoCraft's window on the desktop has the frame every window has, and a drag of its border resizes
it, in Chromium and Firefox.

## IceWM's view of it (27 November, 18:37)

`icesh -focus getGeometry motif netState extents frame` on PhotoCraft's window (main's catalog on
9069, `build/probe/photocraft-frame.mjs` in work/desktop-serve6): the client is 1440x851 at +81+25,
its state only FOCUSED (not maximized), no Motif hints, frame extents left 1, right 1, top 23 (the
22-pixel title and the border), bottom 1. So IceWM does give it a title bar, which lies at y 2-24,
under the taskbar: the client's top, not the frame's, is at the work area's top. Voxel Flyover's frame
(1920x1080 asked) starts at y 24 with its title shown. To find: where PhotoCraft's position comes
from (x11-window centres the asked size in `_NET_WORKAREA`; PhotoCraft may resize after mapping), and
whether IceWM's map-time limit (`wmmgr.cc`, posY from the frame's top plus its border, then
`setNormalGeometryInner`) puts a limited window's client where its frame should be.
Not the old x11-window: PhotoCraft's `/usr/bin/photocraft` in main's catalog holds `_NET_WORKAREA`
and `_DOLLY_POINTER_CAPTURE`, as Godot's does. IceWM's map-time limit keeps a frame where it was
(`updateDerivedSize` puts it at the normal y less the border), so it does not move it either. Next:
the sizes and positions PhotoCraft's window asks for from its open on (it may resize after mapping),
against Voxel Flyover's, with the requests the server receives.

## Cause and fix (28 November, 04:30)

IceWM's `getNewPos` (src/wmframe.cc) moves a window whose client asks to grow past the screen's
bottom until the client's top, not its title bar's, is at the work area's top; our limit of a
client's resize to the work area (`configureClient`) came after that move. PhotoCraft maps, then asks
for a height larger than the screen (`x11_window_resize`): it was moved to y 25 and then shrunk, its
title bar at 2 under the taskbar, its frame's borders where IceWM's resize windows did not take a drag.

Fix (`fix/desktop-owner-1128`, `f2ee8464d`, demos/desktop/icewm-dolly.patch): the limit is applied to
the requested size in `getNewPos`, before the move, which then has nothing to move. Measured
(`work/icewm-1128/build/probe/photocraft-frame2.mjs`, display :155): PhotoCraft's client at
1440x851+81+48, its title bar below the taskbar, and a drag of its right border 100 pixels left
narrows the window, in Chromium and Firefox. Not in round 019o; for the next round.
