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
