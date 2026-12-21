# Donna: F11 toggles fullscreen

- STATUS: CLOSED
- PRIORITY: 600
- TAGS: donna,input,window,owner

## The owner (19 December 2026, 21:06)

"Create one task, F11 should work in donna for fullscreen."

## Where it stands (read from ~/dev/donna at 45ac8b1)

Donna already means F11 to be fullscreen: `src/desktop.rs`'s `chord` maps "F11" with no modifier to
`Chord::Fullscreen`, whose press calls `window.toggle_fullscreen()` (an error printed as "donna:
fullscreen failed"), and every backend has the toggle: `src/window/x11.rs` (EWMH
_NET_WM_STATE_FULLSCREEN), `wayland.rs`, `cocoa.rs` (as the green button), `win32.rs` and `gtk.rs`.
So F11 fails on the way: the key not reported as code "F11" by a backend (`src/window/keys.rs`), the
toggle failing there, or the system keeping F11 (macOS gives F11 to Show Desktop unless fn is held,
so AppKit never sees it).

## To do

- Reproduce on each platform Donna ships (Linux X11 and Wayland, macOS, Windows): F11's code as the
  backend reports it, and whether the toggle runs and succeeds.
- Fix where it breaks; where the system keeps F11 (macOS), also take the platform's own fullscreen
  key (macOS: Ctrl+Cmd+F), which the browser page's rule (no Dolly shortcut on F11) does not concern:
  Donna is the window itself.
- Done when F11 (and the platform's key) switches Donna's window into fullscreen and back on each
  platform, with a test where the backend allows one.

## The cause (21 December 2026, 15:05)

The reading above was of 45ac8b1, before Donna's 8e2ed9f (14 December, "amy installs from a packages
directory"), which moved fullscreen from F11 to Ctrl+Alt+Shift+F under the browser page's rule
(Escape, F11, Ctrl+Alt+Fn and Super stay the programs'), with a test that no chord takes F11. So in
every build since, the one the owner tried among them, F11 reached the program and fullscreen was
Ctrl+Alt+Shift+F (the zip's README said so). The owner's request of 19 December is for Donna, the
window itself, which the page's rule does not concern. Fix on Donna's fix/display-terminal: F11 alone
is fullscreen again, Ctrl+Alt+Shift+F as well (Dolly's desktop's chord); Escape, Super, the other
function keys and every chord with a function key stay the programs'; the test says so, and the
zip's README. The toggle itself (EWMH on X11, the Wayland, Cocoa, Win32 and GTK backends) was not
changed and worked when F11 last mapped to it; macOS's own key (Ctrl+Cmd+F) is still to add with a
macOS build.

15:00: Donna 4710905 on fix/display-terminal: F11 alone is fullscreen, Ctrl+Alt+Shift+F as well; its
chord test passes (fullscreen_is_f11_or_ctrl_alt_shift_f_and_no_chord_takes_escape_or_super) and
desktop.rs's other four. Both Linux zips rebuilt from it boot default, desktop and wine (Codex's
probe --smoke): work/donna-terminal/target/release-zip/. Left: the owner's try on the desktop (here
no window manager runs on the private X displays, so the EWMH toggle itself is not watched), and
macOS's Ctrl+Cmd+F with a macOS build (the platforms task).

## Closed (21 December 2026, 16:05)

Linux, the platform Donna ships: Codex checked both zips of 4710905 in nested GNOME, on X11 and on
native Wayland: F11 switches the window into fullscreen and back, Ctrl+Alt+Shift+F as well, and
Shift+F11 (a chord with a function key, the programs') does not. The chord test passes in Donna's
suite. macOS (Ctrl+Cmd+F beside F11, which the system keeps) and Windows wait for those builds,
which Donna's platforms task (~/dev/donna tasks/20261110-230236-platforms) carries; nothing of
them can be tried here.
