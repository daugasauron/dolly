# X desktop: a window's resize border is too narrow to hit

- STATUS: CLOSED
- PRIORITY: 260
- TAGS: x11,desktop,input,0.1.11

The owner, 9 December: "I have to aim too much to hit the 'resize window' arrows in X11, make
the hitbox bigger."

## Done when

- The zone where the pointer becomes a resize arrow and a drag resizes the window is wide enough to
  hit without aiming, on every edge and corner, in both browsers; measured in a test (the pointer a
  few pixels outside the old zone still resizes).
- Clicks inside the window and on its title bar act as before.

## Closed, 9 December 2026

The zone is IceWM's frame border: `layoutResizeIndicators` (src/decorate.cc) lays input-only
windows with the resize cursors over the frame's edges, BorderSizeX and Y deep, and 12 by 12 at its
corners (CornerSizeX and Y) under the title bar and the client; a press in one starts the resize
(`handleBeginDrag`, src/movesize.cc). The desktop's theme had a border of one pixel.

Measured with `build/probe/resize-zone.mjs` in work/x11-resize (Ghostty's window, Chromium, the X
screen 1:1 in a 1600x900 page, the page's cursor at each pixel across each edge and corner):

| | edges | corners | a drag 3 pixels in |
| --- | --- | --- | --- |
| before (v0.1.10's image) | 1 pixel (the top 2, its second over the title bar) | a 1-pixel L, arms of 12 | Ghostty's, no resize |
| after (`715d0d780`) | 6 pixels | 6 pixels deep, arms of 12 | resizes |

At the page's scale s (CSS pixels a frame pixel: 1 at 1600x900, 0.8 at 1280x800) the zone is 6s
CSS pixels. The change is the theme's (demos/desktop/Dollyfile-desktop): BorderSizeX and Y 6, and the
frame's pieces (`frame[AI]*.xpm`) draw the outer pixel in the border's colour and the other five in
the title's ground, still one-pixel lines, flat and square. A maximized window, which IceWM does not
let a drag resize, has no border (HideBordersMaximized), and amy-gui's frame opens at +755+115, its
contents at 761,143 as before.

Test: demos/desktop/test/desktop-window-browser.mjs (`3c23b9452`): the pointer across each edge and
corner of Ghostty's window (the desktop's a pixel outside, the arrow on all 6 pixels, then Ghostty's
or its title bar's), drags 3 pixels in from the four edges and two corners, a drag from Ghostty's
first column (no resize) and one of its title bar (it moves). 10 of 10 alone in Chromium and 10 of
10 in Firefox (work/x11-resize/build/probe/x11r-runs-3c23b9452/window/).

Not done: the personas' copies of the look (demos/personas/office and classroom) keep the one-pixel
border. Their window layouts are fitted to it (the classroom's tutor at x 1046 beside Ladybird's
1040-pixel client) and they build from npm's packages, which this tree does not have.
