# Donna: F11 toggles fullscreen

- STATUS: OPEN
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
