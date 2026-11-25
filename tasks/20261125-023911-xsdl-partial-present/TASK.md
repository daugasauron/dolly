# Xsdl presents a client's damage in pieces: a wheel notch in Ladybird on X takes 3 frames

- STATUS: OPEN
- PRIORITY: 80
- TAGS: bug,x11,desktop,0.1.9

Measured by the Ladybird desktop agent (2026-11-25, `feature/ladybird-desktop` `7436dba5b`):
- On the X desktop a wheel notch in Ladybird takes 3 frames, about 62 ms to settle, where
  straight on the page it takes 1 frame (32 to 48 ms).
- The cause is not GTK's or Ladybird's scroll animation, and not `-dumbSched` (still 2 to 3 bands
  without it).
- The window's pixels reach Xsdl in pieces, and Xsdl presents what has arrived each time it waits
  for more.
- No desktop setting removes it.

## Done when

Xsdl presents a client's damage once that client's socket holds no further request, so a wheel
notch in Ladybird on X is one frame. Measured with the desktop's latency probes in Chromium and
Firefox, with Ghostty's and amy-gui's numbers no worse.
