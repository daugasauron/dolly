# Donna's first screen: a choice of the command line, the X11 desktop and Wine

- STATUS: CLOSED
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

## Progress (27 November)

- Donna `ae500e0` (its main): `donna run` without IMAGE boots `default` and opens its window on a popup
  (donna_html, the window's own, `Owner::Choice` in `src/desktop.rs`) with Command line, X11 desktop
  and Wine; another choice ends the window and Donna execs itself with that image added
  (`run_chosen`, `src/main.rs`; a child where there is no exec). One mechanism for every front end,
  since the popup is drawn by Donna's desktop, not by GTK.
- Natively under Xvfb (:153): the popup over the default session's terminal; X11 desktop clicked
  (XTEST); the same process went on as `donna run ... desktop`, the window titled "Dolly desktop",
  IceWM's taskbar and icons in it after about 45 s.
- Dolly (branch fix/desktop-owner-1127 `57d85d7e1`): Donna's pin moves to `ae500e0`, its desktop
  entry runs `donna run`. Builds in the next full round; the tile in Chromium and Firefox still to
  try, and Wine natively.

## Measured (27 November, 15:00)

- Natively under Xvfb: the first screen, then X11 desktop (IceWM's taskbar and icons) and Wine (its
  desktop with Start) each by a click.
- In Dolly's desktop (round 019g4's catalog on 9069, Donna `ae500e0`), Chromium: from Ghostty,
  `donna run` then Tab and Enter (X11 desktop) opened "Dolly desktop" with the nested IceWM's taskbar
  within 8 minutes (Donna interprets there); `donna run wine` showed Wine's desktop within 10.
  `desktop-donna-browser` (the tile, the first screen, Enter for the command line, the nested prompt)
  passes in Chromium and Firefox with Donna `f4f9249` (work/capture).

## Closed (27 November)

On main since round 019g4's merge (`cfbe6bb70`, Donna `ae500e0`, its desktop entry `donna run`):
natively the first screen's X11 desktop and Wine each start by a click; in Dolly's desktop on 9069,
in Firefox, `donna run` then Tab and Enter showed the nested IceWM's taskbar within 8 minutes, and
Tab, Tab and Enter Wine's desktop with its Start button within 8; in Chromium the X11 desktop the
same way; the tile's command line passes `desktop-donna-browser` in both browsers.
