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

## Tried: hold the copy while a client is still sending (desktop agent, 2026-11-25 night; reverted)

- **The change:** Xsdl's block handler waited before copying damage, up to one frame (16 ms) from
  the damage's start, while any client had part of a request read or bytes waiting in its socket
  (a new `ClientsSendingRequests()` in `os/io.c`).
- **Measured** with `wheel-frames.mjs` (Ladybird, GTK front end, maximized on the desktop; frames
  within 400 ms of a notch, the box each changed). An image build and the desktop test ran
  beside it, so its times are slower than the morning's:
  - Chromium: three notches, 2, 4 and 3 frames. The first came at 82 to 96 ms, then bands of 123
    to 287 rows about 28 to 57 ms apart.
  - Firefox: 3 to 5 frames, the first at 81 to 114 ms.
  - The morning's run without the change, quieter: notch 1 in 2 frames (55 and 80 ms), notches 2
    and 3 in one frame with an empty one after it.
- **Why it did not help:** the bands arrive tens of milliseconds apart, and the socket is empty
  between them. A full window is 1590x880x4 bytes (5.6 MB) in PutImage requests of at most
  256 KB, and the client writes them as fast as the kernel's socket takes them. So "no request
  pending" comes long before the image is whole, and a longer hold would cut a continuous
  sender (the moving page's 48 frames a second) to the hold's rate.
- **What would work:** the client's own frame boundary. GTK and Qt set
  `_NET_WM_SYNC_REQUEST_COUNTER` and, with the extended protocol, mark a frame's start and end
  on it, as compositors wait for. Xsdl (or the window manager, which owns that protocol) would
  present a window's damage when its counter says the frame is done. The other way is a cheaper
  transfer: MIT-SHM is impossible between private Wasm memories.
