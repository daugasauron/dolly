# Ladybird on the desktop: no resize arrow at its window's edges

- STATUS: CLOSED
- PRIORITY: 160
- TAGS: bug,desktop,x11,ladybird,owner,0.1.9

The owner (2026-11-27, 07:45), on the desktop served on 9069 (round 019g3's catalog): "One "bug" in
ladybird in the desktop is that the "resize arrow" doesn't appear when I have the mouse close to the
edge. Resizing works, it's just weird that the mouse doesn't change as expected."

Measured (`work/desktop-serve4/build/probe/cursor-probe.mjs`, Chromium, the page's canvas cursor
read pixel by pixel across a window's right and bottom edge): Ghostty's window shows `ew-resize` at
its right border (x 800) and `ns-resize` at its bottom border (y 647); Ladybird's window, restored
from maximized with Alt+F5 to 0-799 by 0-599, shows the default arrow everywhere across both edges
(its links show `pointer` and its text `text`, so Qt's own cursors reach the page). So IceWM's
border cursors work and Xsdl maps them; Ladybird's frame gets none. To look at: the Motif hints Qt
sets (IceWM draws no resize border without MWM_FUNC_RESIZE), IceWM's frame and border for a Qt
window, and how the owner resizes it (the border, Alt with a drag, or Qt's own edge).

## Done when

The resize arrows show at Ladybird's window edges on the desktop as at Ghostty's, measured by the
probe in Chromium and Firefox.

## What IceWM does (its 4.1.0 source)

The border's cursors are eight InputOnly windows on the frame (`YFrameWindow::createPointerWindows`,
each with its size cursor), made by `layoutResizeIndicators` only while the frame `hasBorders()` and
`isResizable()` (the frame's functions hold `ffResize`, from the client's Motif hints and size
hints), and destroyed otherwise. So for Ladybird's frame one of those is false, or the windows are
made and then lie under something. Next: Ladybird's `_MOTIF_WM_HINTS` and `WM_NORMAL_HINTS` beside
Ghostty's (`xprop` or `icesh` in the desktop's session), and whether a restore lays the frame out again.

## Cause and fix (27 November, 09:50)

Ladybird's Qt window is frameless: it draws its own title bar and window controls
(`uses_client_side_decorations`, `UI/Qt/BrowserWindow.cpp`), so IceWM's frame has no border
(`hasBorders()` false) and no border cursor windows. Ladybird's own edge (6 pixels inside its window,
a Qt override cursor and `startSystemResize`) showed no cursor either: the probe across its right and
bottom edges at 160,60 1280x780 (round tree's desktop, Chromium) found only the page's text cursor.
Fix on fix/desktop-owner-1127 `4a753192e`: the desktop's Ladybird settings set
`ui.window.use_server_side_decorations`, so IceWM frames it as it frames Ghostty; the desktop test's
address bar and page box move under IceWM's 22 pixel title bar. To verify: the probe at its frame's
border in Chromium and Firefox, and the desktop test.

## Closed (27 November)

On main with round 019g4's merge (`cfbe6bb70`): the desktop's Ladybird settings give its frame to
IceWM (`4a753192e`). The probe across its window's right and bottom edges at 160,60 shows `ew-resize`
on its right border and `ns-resize` on its bottom one, in Chromium (x 1440, y 862) and Firefox (x 1441,
y 863), as at Ghostty's; the desktop test passes in both browsers.
