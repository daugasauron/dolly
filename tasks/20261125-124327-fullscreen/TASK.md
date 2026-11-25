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
- The exit: something no program uses, shown when fullscreen starts (a short note on the screen),
  for example holding Escape for a second, as browsers do. Chosen and measured by the agent; it
  must work while a game grabs the keyboard.

## Done when

- Ladybird, a game and an editor go fullscreen and back on the desktop, in Chromium and Firefox,
  in a browser test; the frame rate fullscreen and in a window is recorded.
