# Donna's first screen: a choice of the command line, the X11 desktop and Wine

- STATUS: OPEN
- PRIORITY: 240
- TAGS: feature,donna,owner,0.1.9

The owner (2026-11-27, about 08:10): "when I start donna (both native and in dolly) the first screen
should be able to choose between command line, x11 desktop and wine."

Today Donna starts an image named on its command line (`donna run IMAGE`, `src/main.rs`), and the
desktop's tile runs `donna run default`. The direction: `donna` (or `donna run` without an image) opens
its window on a first screen with three choices, the command line (`default`), the X11 desktop
(`desktop`) and Wine (`wine`), each then restored as `run` restores an image; the same natively and
inside Dolly (the tile runs `donna`). Donna's window front ends: GTK (`src/window/gtk.rs`), X11,
Cocoa and Win32.

## Done when

Natively (Linux) and in Dolly's desktop from Donna's tile, in Chromium and Firefox for the latter:
Donna opens on the three choices, and each starts its image (a shell prompt, the X desktop's taskbar,
Wine's desktop).
