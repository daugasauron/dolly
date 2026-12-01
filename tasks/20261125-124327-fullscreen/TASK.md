# Applications in a window or truly fullscreen on the desktop, with an obvious exit that collides with nothing

- STATUS: CLOSED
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

## Work (`feature/ladybird-desktop`, the desktop agent, 2026-11-25 night)

- **The chord: Ctrl+Alt+Shift+F**, to enter and to leave (IceWM's `KeyWinFullscreen`), beside the
  desktop's Ctrl+Alt+F (maximize).
  - Checked against each list: Chrome and Firefox bind nothing on it. Neither do GNOME (its
    Ctrl+Alt+Shift chords are R, screen recording, and the arrows), Windows (Ctrl+Shift+Esc, Win
    combinations) or macOS (Cmd).
  - The page's own Ctrl+Shift+F excludes Alt (`page/page-chords.mjs`), so the chord reaches X.
  - Escape and F11 stay the outer browser's.
- **`fullscreen-bar`** (`demos/desktop/fullscreen-bar.c`, a package the desktop installs and
  starts):
  - While the active window has `_NET_WM_STATE_FULLSCREEN`, a note under the top edge says for
    4 s: "Fullscreen. Ctrl+Alt+Shift+F or the top edge of the screen leaves it."
  - The pointer at the top edge (read 5 times a second) brings a bar, "Leave fullscreen
    (Ctrl+Alt+Shift+F)"; its press sends the EWMH `_NET_WM_STATE` remove message, as a pager does.
  - Override-redirect windows, raised again when the window manager restacks.
  - A window at the edge was tried first; it sat under the fullscreen window whenever IceWM raised
    that one.
- **Test:** `demos/desktop/test/desktop-fullscreen-browser.mjs`, passing in Chromium (53 s) and
  Firefox (63 s). Ladybird, at a page whose box moves without end:
  - the chord covers the screen and the note shows and goes;
  - the top edge brings the bar, whose press leaves;
  - the chord works both ways.
  - Then Mousepad from the taskbar, both ways.
- **Frame rate**, Ladybird's moving page, presents per second over 5 s:

  | | maximized | fullscreen |
  |---|---|---|
  | Chromium | 48 | 47 |
  | Firefox | 46.4 | 44.8 |

  No gain, as expected: X composes nothing, so the fullscreen window's pixels are the screen's.
  Xsdl copies the damage from its screen surface to the SDL window's surface, and that copy is the
  same in both. Presenting a fullscreen window's damage without it is open (below).
- **Ladybird on Qt (xcb), 26 November** (f7369734a's packages, `build/ladybird-evidence/bin/fullscreen-cost.mjs`
  on port/ladybird: presents a second over 8 s, at least 7 s after the chord, and each second after it):

  | | maximized | fullscreen | maximized again |
  |---|---|---|---|
  | Chromium | 34.9 | 33.0 | 31.9 |
  | Firefox | 32.0 | 29.1 | 28.9 |

  Each second after entering fullscreen: Chromium 46, then 30 to 36; Firefox 22 to 34, as after
  leaving it (22 to 35). Fullscreen costs nothing measurable. The test's own reading the same day
  (Chromium 31.2 and 25.6, Firefox 22.2 and 12.6) came with three other browser sessions running
  beside it: its 5 s after the note are what the machine left it, not the fullscreen window.
- **Open:**
  - **A game holding the pointer: done** (2026-11-25, `desktop-games-browser.mjs`). ClassiCube on X,
    after a click in its world takes the pointer: Ctrl+Alt+Shift+F enters and leaves fullscreen
    in Chromium and Firefox. It grabs the pointer, not the keyboard, so IceWM's key grab works.
  - **A game that grabs the keyboard and the pointer.** IceWM's passive key grab does not fire
    while a client holds an active grab, and the bar's press would go to the grabbing client. The
    way: Xsdl itself, on Ctrl+Alt+Shift+F, deactivates the grabs (what Xorg's XKB "break grabs"
    action does), then delivers the key, which IceWM's grab then takes. It waits for a game on X:
    ClassiCube or Seven Kingdoms, after the SDL work.
  - **The copy from Xsdl's screen surface to the window surface** for a fullscreen window.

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

## 0 A.D.'s window after fullscreen (desktop agent, 2026-11-26)

Back from Ctrl+Alt+Shift+F, 0 A.D.'s window stayed the screen's size, its title bar above the
screen. The cause:
- 0 A.D. answers each resize event by asking for the same size (CVideoMode::ResizeWindow sets
  the size and position again).
- IceWM took that request from a fullscreen window as the size to leave fullscreen at.

IceWM now ignores a fullscreen client's request for the size it already has
(icewm-dolly.patch, wmframe.cc).

## True fullscreen for gpu@0 programs (desktop agent, 2026-11-26)

The owner asked why the games are slower fullscreen ("Must be something wrong?"). They are slower
because the read-back and the X transfer grow with the 1600x900 pixels (`20261125-125759-gl-on-x`).
The integrator moved true fullscreen into 0.1.9 and approved this design:

- **gpu@0's `SHOW`** (op 9, `u32 shown,reserved`; docs/gpu.md, the boundary row) puts an
  offscreen surface's frames on the page, over the display and in its box, with no read-back and
  no XPutImage.
  - It is refused for a scope that isn't offscreen.
  - It ends with `SHOW` 0, the scope's close and the process's exit, so a crashed game never
    leaves a frozen canvas over the desktop.
  - A shown frame counts in `stats.frames` and is paced as a kept one is.
- **Who switches:** libdolly-gpu asks the program's window before each read-back
  (`dolly_gpu_window_covers`). SDL's x11 driver answers from X, at most every 100 ms: its window
  spans the root, and its top-level window is the topmost one shown.
  - The exit chord is IceWM's key, so it works while the game is shown.
  - The top-edge bar and any other window opened over the game make the answer false, so the
    game's frames go back to its X window under them.
- **Waiting for the next round:** Godot reads its frames back through a buffer of its own, and
  PhotoCraft through its own Rust, so each needs its own `SHOW`. Lantern Drift's fullscreen
  number waits for that.
- **Xonotic's, 0 A.D.'s and Lantern Drift's numbers** come from the seed round's catalog, which
  rebuilds every gpu@0 package for the ABI digest.

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9): Ctrl+Alt+Shift+F, a gpu@0 program's frames shown by the page, the bar at the top edge; the desktop's fullscreen test passed in the round's suites, both browsers.
