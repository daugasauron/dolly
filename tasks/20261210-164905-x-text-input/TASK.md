# X desktop: text beyond a US keyboard (é, emoji, CJK, an IME's) never reaches X clients; Xsdl reads only key scancodes

- STATUS: OPEN
- PRIORITY: 250
- TAGS: x11,desktop,input

## Seen (lane B, input-composition-lost, 11 December)

The X server (`demos/x11/xsdl/sdl.c`) reads only `SDL_KEYDOWN` scancodes and ignores
`SDL_TEXTINPUT`. X clients therefore get only the characters a US keyboard's keys make. é, emoji,
CJK and an IME's or the phone keyboard's composed text are dropped. This predates phone-controls (its
task says so); it is a gap, not that regression.

## Work

- Map each `SDL_TEXTINPUT` character that no key makes to a keysym, bound for the moment to a spare
  keycode, the way xdotool types any character. Keep the plain key path for keys.
- Test: an X client (xterm or Ghostty on X) receives "aB!é😀xx日本語 ✓" from the page in Chrome and
  Firefox, as sdl2-browser's input probe does.

## Impact

Changing Xsdl rebuilds xorg-server and every image that pins it: the desktop images, the personas and
the SDL/X stack. That is a demo rebuild, not a seed change. Batch it with the next round.
