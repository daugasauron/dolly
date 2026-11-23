# An SDL X client traps at the first key the X server sees: XRefreshKeyboardMapping declared void

- STATUS: OPEN
- PRIORITY: 180
- TAGS: bug,sdl2,x11,0.1.9

## State (2026-11-24)

Fixed on `feature/x11-rice` at `494956b2a` (SDL's shared patch). Not in round 019b, which took the
branch at `4a8c8dbc6`. Close when main carries the fix and the desktop test passes in Chromium and
Firefox.

## Reproduction

On the desktop image from `4a8c8dbc6`: open Packages (amy-gui) from the taskbar before pressing
any key, then type. amy-gui ends with "function signature mismatch".

The first key makes the X server send its clients a keyboard-mapping event, which SDL answers with
`XRefreshKeyboardMapping`. SDL declares it (and `XSetWMHints`) as returning nothing; Xlib returns
`int`, and Wasm's indirect call traps on the mismatch. The desktop test hid it, because a key was
always pressed before amy-gui started.

## Done when

Main's SDL patch declares both as Xlib does, and a test starts an SDL X client before the first
key of the session and types into it.
