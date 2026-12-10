# X desktop: text beyond a US keyboard (é, emoji, CJK, an IME's) never reaches X clients; Xsdl reads only key scancodes

- STATUS: OPEN
- PRIORITY: 250
- TAGS: x11,desktop,input

## State (11 December 2026, 04:07)

Lane B, branch fix/x-text-input (work/laneb-x). The change and its test are written, not yet built:
the build waits for round 11c (work/night-1201) to end. Next: a slim tree with xorg-server and
desktop, a targeted build, then the new test and the desktop/X input tests 10 of 10 alone per
browser.

## Change (demos/x11/xsdl/sdl.c)

- A key goes as its keycode, as before, when its text in the page is one printable ASCII character
  without AltGr, when Ctrl, Alt or the logo key is held, or when it is no character's key (Enter,
  arrows, F-keys). Its other text goes as text, and the key not at all (é on KeyE, AltGr's @ on a
  German page). A character's key with no text (a dead key, a key pressed while an input method
  composes) goes not at all: X typed its US character before. SDL_TEXTINPUT on its own (TEXT
  records, a key without a code such as 😀) goes as text.
- Text: each character's keysym (Latin-1's own, else 0x1000000 + its code point) is bound to a
  spare keycode, pressed and let go, as xdotool types. Spare keys: no symbols, no modifier, above
  every keycode of SDL's keys (135), so that XKeysymToKeycode of a US key's keysym still finds the
  key (Xlib searches column 0 over all keycodes first: a lower spare bound to `space` would take
  IceWM's grabs). About 20 in the evdev keymap (149 to 255). The input thread picks the key with
  the keysym already, or the least recently used; the server binds it on SDL's keyboard and the
  core keyboard as it reads the press (an mieq handler for ET_KeyPress), [sym, sym], so Shift
  leaves it alone.
- Clients read a binding lazily (Xlib and GDK fetch the server's keymap as it is when they next
  look a key up), so a spare key gets no new keysym within 250 ms of its last use: a text with more
  new characters than spare keys waits for each twenty (the test's 47 kana).

## Found

- The page forwards keys pressed while an input method composes (Enter that commits, arrows and
  Space choosing a candidate, Backspace) to a program holding the lease as keys; SDL's backend
  drops only their text. Xsdl cannot see the COMPOSING flag: it now drops a character's key without
  text, but Enter, arrows and Backspace while composing still reach X (and SDL programs) as keys.
  Page-side or SDL-side, not this task.

## Seen (lane B, input-composition-lost, 11 December)

The X server (`demos/x11/xsdl/sdl.c`) reads only `SDL_KEYDOWN` scancodes and ignores
`SDL_TEXTINPUT`. X clients therefore get only the characters a US keyboard's keys make. é, emoji,
CJK and an IME's or the phone keyboard's composed text are dropped. This predates phone-controls (its
task says so); it is a gap, not that regression.

## Work

- Map each `SDL_TEXTINPUT` character that no key makes to a keysym, bound for the moment to a spare
  keycode, the way xdotool types any character. Keep the plain key path for keys.
- Test: an X client (xterm or Ghostty on X) receives "aB!é😀xx日本語 ✓" from the page in Chrome and
  Firefox, as sdl2-browser's input probe does: demos/desktop/test/desktop-text-browser.mjs, Ghostty's
  command line, plus the iroha (47 new kana at once).

## Impact

Changing Xsdl rebuilds xorg-server and every image that pins it: the desktop images, the personas and
the SDL/X stack. That is a demo rebuild, not a seed change. Batch it with the next round.
