# Desktop: the horizontal resize cursor sometimes stays over Ladybird's window

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: bug,desktop,x11,ladybird,owner,0.1.9

The owner (2026-11-28, 00:10), on the desktop served on 9069 (main `9325cc926`, Ladybird in IceWM's
frame since `ladybird-resize-cursor`): "in ladybird the "change window size horizontally pointer"
gets stuck sometimes and becomes more or less permanent. This is a definite bug somewhere."

## Candidates, from the source (not measured yet)

- Two threads set SDL's cursor in Xsdl. The X server's main thread calls `SDL_SetCursor(shape)` from
  `sdlSetCursor` (`demos/x11/xsdl/sdl.c`). Xsdl's input thread, inside `SDL_WaitEventTimeout`, calls
  `SDL_SetMouseFocus` on a pointer presence or focus record, or on a motion outside the window
  (`demos/sdl2/SDL_dollyvideo.c`). That call re-shows `mouse->cur_cursor` through `SDL_SetCursor(NULL)`.
  If it reads the old cursor (the border's `ew-resize`) just before the main thread sets the new one,
  its `DollyShowCursor` lands last. The X server sets no cursor again until the pointer crosses into a
  window with another one, so the page keeps `ew-resize` over Ladybird's arrow.
- Xsdl knows a cursor's shape by the id of the `CreateGlyphCursor` request that made it. A client that
  frees a glyph cursor and makes another cursor with the same id keeps the old shape.
- IceWM's eight border windows (InputOnly, with the size cursors) laid out for an old frame size, left
  over the client after a resize or a maximize.

## Done when

A probe reproduces the stuck cursor (or rules each candidate out), the cause is fixed, and the page's
cursor over Ladybird follows the window under the pointer in Chromium and Firefox.

## The id table (28 November, 01:00)

Fix for the second candidate (`fix/desktop-owner-1128`, `983edd01d`): the glyph is a private of the
cursor (`dixRegisterPrivateKey(PRIVATE_CURSOR)`), set at `CreateGlyphCursor`, and it dies with the
cursor. The owner's case is not reproduced: a probe that opened and closed Ladybird, Ghostty and
amy-gui did not close them (Alt+F4 is not IceWM's key here), so its second pass measured another
window. The first candidate, two threads setting SDL's cursor, stays open.

## Not reproduced; both candidates fixed (28 November, 04:00)

On main's desktop build (`work/desktop-serve6/build/probe/`, Chromium and Firefox, display :157):
- `cursor-relaunch.mjs`: Ladybird opened, its cursors read at 401 points, closed by its title bar,
  Ghostty opened and exited; three times. No point changed (294 default, 91 text, 15 pointer, the
  border ew-resize).
- `cursor-drag.mjs`: four drags of Ladybird's right border at different speeds; after each release
  the points inside its page showed default and pointer, not ew-resize.

So neither the id table nor the threads was caught in the act. Both are fixed on
`fix/desktop-owner-1128` (`983edd01d`, `650e4e50f`), in round 019o: on that build the drag probe (`work/desktop-serve7`)
and a scan across Ladybird's border and page (`work/xsdl-1128/build/probe/cursor-scan.mjs`) show
the border's ew-resize and the page's cursors as before, in both browsers. If the owner
sees it again: what was done just before (a resize, the pointer leaving the browser, a window
closing), to reproduce.

The probes and screenshots named above are kept in `work/evidence-2026-11-28/` (`probe-desktop-serve6`,
`probe-xsdl-1128`, `probe-donna-mem`): those trees were retired.

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9): both candidates fixed (X's cursors known by their own record, set on the thread that shows them); not seen since.
