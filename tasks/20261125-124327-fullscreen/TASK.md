# Applications in a window or truly fullscreen on the desktop, with an obvious exit that collides with nothing

- STATUS: OPEN
- PRIORITY: 235
- TAGS: feature,desktop,x11,display,owner,0.1.9

The owner (2026-11-25): applications on the desktop run "both in a window and in fullscreen (where
they take over the screen)"; "ideally true fullscreen (steal the whole framebuffer or something?)
with some friendly shortcut to exit full screen mode that is obvious and doesn't collide with other
stuff. Only do this if you think it makes sense." Goal: `20261125-124327-release-goal`.

## Direction (integrator)

- Fullscreen is the X window covering the whole Dolly screen, IceWM's bar included, entered from the
  title bar, a key or the program's own request (_NET_WM_STATE_FULLSCREEN), and left the same ways.
- True fullscreen: while one window covers the screen, the X server presents that window's damage
  straight to display@0, with no composing of what lies under it. Measured against a maximized
  window.
- The exit: something no program, no browser and no operating system uses, shown when
  fullscreen starts (a short note on the screen). Not Escape: the outer browser takes it (it
  leaves the tab's fullscreen and pointer lock; the owner, 2026-11-25). Not F11, nor Ctrl+Alt+F1
  to F12 (Linux switches consoles), nor the Super key (the system's menus). Check each candidate
  against Chrome's, Firefox's, GNOME's, Windows' and macOS's shortcuts and the desktop's own.
  One way for the pointer too, such as a bar that slides in at the top edge after a moment. It
  must work while a game grabs the keyboard and the pointer.

## Done when

- Ladybird, a game and an editor go fullscreen and back on the desktop, in Chromium and Firefox,
  in a browser test; the frame rate fullscreen and in a window is recorded.

## The owner, 26 November 07:50: GPU games are slower fullscreen

Measured on the desktop agent's branch: Xonotic 14.4 fps in a 1024x768 window, 11.2 fullscreen
(1600x900); 0 A.D. 27.3 and 20.7 (Chrome). The owner: "How can they be slowed on full screen? Must be
something wrong?" Fullscreen is today a larger X window, and a gpu@0 program's frame on X is read
back and put through the X server (`20261125-125759-gl-on-x`), which costs in proportion to its
pixels. True fullscreen for a gpu@0 program (integrator, in 0.1.9): while its window covers the
screen, the host shows the program's own frames on the page with no read-back and no X transfer,
and switches back when the window leaves fullscreen. The exit chord and the top-edge bar keep
working over it. Measured in a window and fullscreen, in both browsers, for Xonotic, 0 A.D. and
Lantern Drift.
