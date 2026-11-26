# The desktop loses its first key chord now and then

- STATUS: OPEN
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
