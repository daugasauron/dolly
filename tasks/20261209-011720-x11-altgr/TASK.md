# On the X desktop, AltGr+W on a Windows layout may close a window

- STATUS: CLOSED
- PRIORITY: 90
- TAGS: input,x11,0.1.11

Moved from `20261204-211448-craft-close-chord-altgr`, closed on 9 December 2026 for the page.
Browsers on Windows send AltGr as Ctrl+Alt, with a ControlLeft keydown before it. On the page,
`host/input/input.mjs` reports AltGraph (64) and leaves out Ctrl and Alt, so AltGr+W types and does
not close a craft app. On the X desktop the page's records reach the X server, and
`demos/x11/x11-window/x11-window.c` builds a window's modifiers from X state, where that earlier
ControlLeft still holds Control: AltGr+W there probably closes a window, as IceWM's Ctrl+Alt+W
does. Not measured.

Done when AltGr+W types on the X desktop with a Windows layout's events (Ctrl and Alt with
AltGraph), in a test, and Ctrl+Alt+W still closes a window.

## Closed, 9 December 2026

Reproduced on v0.1.10's desktop image in Chromium (`build/probe/altgr.mjs` in work/x11-resize):
AltGr+W sent to the page as a browser on Windows sends it (a ControlLeft keydown with Ctrl, then
AltRight's and W's with Ctrl, Alt and AltGraph) closed Ghostty's window. The X server keeps which
keys are held from the records' keys, not their modifiers: Control from the ControlLeft keydown, and
the right Alt as the US keymap's Alt_R (Mod1), so IceWM saw its Ctrl+Alt+W.

Fixed in `3c23b9452`:
- host/input/input.mjs: as AltGr's keydown comes (AltGraph with Ctrl and Alt), a held ControlLeft
  is let go (a release record), and the ControlLeft keydowns that come with AltGr (its repeats) are
  not sent.
- demos/sdl2/SDL_dollyvideo.c: a record whose key is AltGraph is SDL's AltGr (SDL_SCANCODE_MODE),
  not the right Alt; an SDL program on the page sees KMOD_MODE for it.
- demos/x11/xsdl/sdl.c: SDL's AltGr is X's `<LVL3>` (keycode 92), ISO_Level3_Shift.

AltGr+W types w in Ghostty: the X server's keymap is US, which has nothing on W's third level.
Another layout's AltGr characters would need X's keymap to follow the browser's, which it does not.
Ctrl+Alt+W still closes the window. The SDL change repins its dependents (Xonotic, 0 A.D.,
ClassiCube, Seven Kingdoms, fingers, deep hedger, cyndi), which rebuild in the next round.

Tests (`3c23b9452`), each 10 of 10 alone in Chromium and 10 of 10 in Firefox
(work/x11-resize/build/probe/x11r-runs-3c23b9452/): test/input-keys-browser.mjs, the records of
Windows' AltGr+W (ControlLeft pressed and let go, AltRight, W; the repeat not sent), and
demos/desktop/test/desktop-window-browser.mjs, "echo ", AltGr+W and "w > /tmp/altgr" in Ghostty
on the desktop: the window stays, the file holds ww, and Ctrl+Alt+W closes the window.
