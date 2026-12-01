# The desktop loses its first key chord now and then

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: bug,desktop,input,0.1.9

Seen by the desktop agent (2026-11-26, `feature/ladybird-desktop`). On a freshly loaded desktop
(taskbar and clock drawn), the first key chord a test sends sometimes does nothing. Later chords work.
The owner would hit it the same way: open the page, press Ctrl+Alt+Enter, and nothing opens.

## What was lost

Each run loads the desktop image, waits for the taskbar and its clock in the accent, then sends its
first chord (Playwright's keyboard, no press on the page before it):

| test | first chord | lost | worked |
|---|---|---|---|
| desktop-gpu-window-browser.mjs | Ctrl+Alt+Enter (Ghostty) | Chrome 06:51, 07:00; Firefox 06:54 | Chrome 06:27, 07:02; Firefox 06:29 |
| desktop-zero-ad-browser.mjs | Ctrl+Alt+P (amy-gui) | Firefox 07:09, 10:24 (after a press) | Chrome 06:49, 07:04; Firefox 06:53 |
| desktop-xonotic-browser.mjs | Ctrl+Alt+P | none | Chrome 06:08, 07:09; Firefox 06:22 |
| the probe (xonotic-probe.mjs) | Ctrl+Alt+Enter | Firefox 05:36; Chrome 06:01 | many |

- Waiting longer does not bring it: the runs that lost it waited 120 s, while Ghostty opens 1.6 s
  after the chord when it is not lost.
- Later chords in the same run work.
- Firefox's latency run lost a later chord too: Ctrl+Alt+M (IceWM's menu) after a drag on the
  wallpaper gave no frame.
- The page takes a key only while its target is the body or inside Dolly's element
  (host/input/input.mjs); a press on the canvas focuses Dolly's keyboard element. So a focus
  outside that element after "ready" would drop keys this way. Not confirmed.
- gpu-desktop.mjs presses the wallpaper before a test's first chord (db0411224). That does not fix
  it: in Firefox at 10:24 the 0 A.D. test's Ctrl+Alt+P, after the press, was lost again. In the
  other runs since (0 A.D. and Xonotic in Chrome, Xonotic in Firefox, the games test in both), the
  first chord worked.

## Done when

The first chord after the desktop is drawn opens its program in every run of the desktop tests
in Chrome and Firefox, without a press on the page first, or the cause is recorded and the
page says what it needs.

## Wheel notches lost in Firefox (desktop agent, 2026-11-26)

The wheel probe got no frame at all after any of its three notches in two of its four Firefox
runs. It works like this:
- Ladybird runs maximized on the desktop, at a long page.
- For each notch it records every frame the page presents within 400 ms.

| run | Firefox | Chrome, the same hour |
|---|---|---|
| 07:00, before the Xsdl frame boundary | 0, 0, 0 | 3, 1, 2 |
| 07:14, the same again | 6, 4, 5 | |
| 13:39, the frame boundary | 4, 1, 2 | 3, 3, 3 |
| 13:51, the frame boundary and Xsdl's red and blue swap | 0, 0, 0 | 3, 3, 3 |

- Ladybird moved its page in Firefox's other runs, and in every Chrome run. So the wheel events
  did not reach Ladybird those two times, or Ladybird drew nothing for them.
- That fits the chords lost above, where a key or a pointer move on the page did nothing.
- **The probe:** `work/ladybird-desktop/build/ladybird-desktop-evidence/bin/wheel-frames.mjs`
  (not in git; run it from that tree): `DOLLY_BROWSER=firefox xvfb-run -a node
  build/ladybird-desktop-evidence/bin/wheel-frames.mjs`.
  - It prints `x firefox notch N: [...]`, the frames after each notch, each with the box of the
    pixels that changed.
  - An empty list is a lost notch.
- **Its logs:** `build/ladybird-desktop-evidence/logs/xsdl-{before,after,swizzle}-wheel-firefox.log`.

## Fixed (desktop agent, 2026-11-26, fix/xsdl-pointer-lock)

The core-fixes agent found the cause. The first key of a session switched the server's keyboard to
SDL's, XKB announced a new keyboard, and IceWM ungrabbed and grabbed its keys again, so a chord in
between found no grab. The Firefox wheel probe's lost notches were the same: its Ctrl+Alt+B never
opened Ladybird.

Xsdl now gives the server's keyboard SDL's, with its keymap, before any client's request is read.

With the core-fixes agent's `first-key.mjs`, 30 loads of two chords each lost none, in Firefox and
in Chromium (16:05 to 16:21). x11-browser passes in both.

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9): in the release's fixes.
