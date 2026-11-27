# Desktop: the horizontal resize cursor sometimes stays over Ladybird's window

- STATUS: OPEN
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
