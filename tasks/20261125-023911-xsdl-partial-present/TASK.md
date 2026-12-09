# Xsdl presents a client's damage in pieces: a wheel notch in Ladybird on X takes 3 frames

- STATUS: CLOSED
- PRIORITY: 80
- TAGS: bug,x11,desktop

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

## Who would mark the frame (desktop agent, 2026-11-26, read from the sources)

- GTK 3 (3.24.52, `gdk/x11/gdkwindow-x11.c`) moves its extended counter (odd while a frame is
  drawn, even when it is done) on every frame. It waits for a `_NET_WM_FRAME_DRAWN` message
  after each frame only when `_NET_SUPPORTED` lists `_NET_WM_FRAME_DRAWN`
  (`gdk_x11_screen_supports_net_wm_hint`); then its frame clock is frozen until the message
  comes (`gdkdisplay-x11.c`).
- IceWM 4.1.0 names `_NET_WM_SYNC_REQUEST` and its counter but lists neither in
  `_NET_SUPPORTED` (commented out in `wmapp.cc`), and has no `_NET_WM_FRAME_DRAWN`.
- So the design: Xsdl reads each top-level's extended counter (the second XID of its
  `_NET_WM_SYNC_REQUEST_COUNTER`) when it copies damage. It holds the damage of a window whose
  counter is odd, up to a frame, and after copying a frame that ended sends that window
  `_NET_WM_FRAME_DRAWN` (the counter value, the time), as a compositor does. IceWM would list
  `_NET_WM_FRAME_DRAWN` in `_NET_SUPPORTED`: a one-line patch, since only the window manager
  sets that property. Without the message GTK would freeze, so both halves land together.
  A program that sets no counter (SDL, Xlib clients) is copied as now.

## Built: the frame's end on the extended counter (desktop agent, 2026-11-26)

- **Xsdl** (`demos/x11/xsdl/sdl.c`): its block handler walks the viewable top-levels that set
  `_NET_WM_SYNC_REQUEST_COUNTER`.
  - A window whose extended counter (the second) is odd is drawing a frame, so its damage
    (its `borderClip`) is held, up to `FRAME_HOLD` (250 ms) from when the counter became odd. The rest
    of the damage is copied as before.
  - Once the counter is even and the window has no damage left, Xsdl sends it
    `_NET_WM_FRAME_DRAWN`, with the counter's value and the server's time in microseconds.
  - The counter's XID is looked up as a resource of the type registered as "SyncCounter", so an
    XID of another kind is never read as a counter. That needs the X-Resource extension's
    registry, which the build has (`xres` is on by default).
- **IceWM** lists `_NET_WM_FRAME_DRAWN` in `_NET_SUPPORTED` (`icewm-dolly.patch`).
  - GTK 3 and GTK 4 then freeze their frame clocks after each frame until the message comes
    (`gdkwindow-x11.c`, `gdksurface-x11.c`), so both halves land together.
  - GTK makes the counter odd only when a frame damages the window, and even at its end, in
    the same request stream as the frame's drawing. So by the time Xsdl sees an even value, the
    whole frame has reached the server.
- **Xsdl's copy swaps red and blue itself.** The screen keeps the `0x00RRGGBB` visual, the
  one IceWM's image loaders write; Dolly's SDL window is red first.
  - A damaged box is copied by one shift-and-mask expression a pixel, where SDL's blit took each
    pixel apart by its channel masks.
  - That blit was a third of the server's time with Ladybird maximized: 0.46 s of 1.4 s in 8 s,
    in the Ladybird agent's profile.
  - Its gain is unmeasured: the frame rates below are capped near 54 by the page's frames.
  - x11-browser checks the colours: three xterms filled with X's red, green and blue are each
    shown exactly.
- **Measured** with:
  - `wheel-frames.mjs`: Ladybird maximized at a long page, the frames within 400 ms of each of
    three wheel notches.
  - The desktop's latency probes.
  - Its fullscreen test: Ladybird's moving page.

  The morning's numbers were taken at load 25 to 40, the afternoon's at load 5, so they compare
  only roughly.

  | | before (07:00) | frame boundary (13:35) | and the swap (13:47) |
  |---|---|---|---|
  | Chrome, frames a notch | 3, 1, 2 | 3, 3, 3 | 3, 3, 3 |
  | Firefox, frames a notch | 6, 4, 5 | 4, 1, 2 | 0, 0, 0 (notches lost: `20261126-071200-first-key`) |
  | Chrome, moving page maximized / fullscreen | 54 / 48.2 fps | 54 / 53.8 fps | 54.2 / 53.8 fps |
  | Firefox, moving page maximized / fullscreen | 52.6 / 50.8 fps | 52.8 / 53 fps | 51.6 / 50.4 fps |
  | Chrome, a key in Ghostty / Mousepad | 57 / 30 ms | 20 / 15 ms | 17 / 14 ms |
  | Firefox, a key in Ghostty / Mousepad | 30 / 14 ms | 24 / 17 ms | 21 / 18 ms |

- **Tests:** in Chromium and Firefox, x11-browser (twm, with the colours), desktop-browser and the
  desktop's fullscreen test pass, at 14:30 to 14:37.

## State, 5 December 2026

Done: the frame's end on the extended sync counter and Xsdl's own red-blue swap (`e1860cfa2`) are
in v0.1.9 and main; round 5 passed `desktop-browser.mjs` and `desktop-fullscreen-browser.mjs` in
Chromium and Firefox (`work/night-1201/build/round-seed5-demos.log`).
Left: the done-when's measure, a wheel notch in Ladybird on X as one frame in both browsers, with
Ghostty's and amy-gui's latencies no worse. It was 3 frames in Chrome on 26 November. Ladybird has
since moved to its Qt front end, whose xcb platform was not checked for the extended counter
GTK sets; the probe, `wheel-frames.mjs`, is the desktop agent's and not in git.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 5 December. A frame-count cost on X; not a focus.
