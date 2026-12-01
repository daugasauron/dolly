# The desktop's Donna, Xonotic and 0 A.D. tests read what the page shows

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: test,desktop,gpu,0.1.9

Their first runs on a round's catalog (round 019g's, rerun on :148 on 27 November 08:00-08:45, with
the tests that open a GPU window moved to the GPU stage): `desktop-xonotic-browser` stopped at
"match-window: it did not end" and `desktop-zero-ad-browser` at "0 A.D. did not go fullscreen", in
both browsers, while their screenshots show Xonotic's match and 0 A.D.'s battle drawing in their
windows; `desktop-donna-browser` stopped at "Donna's window never opened" while its screenshot shows
Donna's window at the nested shell's prompt. The causes:

- Xonotic's and 0 A.D.'s stages judge fullscreen by the X server's frame (`#display`, the taskbar's
  pixels and the changed ones), which true fullscreen (SHOW) no longer draws: the page shows gpu@0's
  own frames in its box over it.
- Donna's looks for the focused window's frame in IceWM's accent; Donna's GTK 4 window draws its own
  title bar (client-side decorations).

Until fixed they run on demand (`demos/run-browser-tests.mjs`, fix/desktop-owner-1127 `6ca4b70f7`).

## Done when

The three read what the page shows (the shown gpu@0 box composed over `#display`, or the page's own
screenshot), find Donna's window by its own title bar, pass in Chromium and Firefox on :148, and are
back in the GPU stage.

## Progress (27 November, 10:40)

- `gpu-desktop.mjs`'s snapshot is a screenshot of the display's canvas (fix/desktop-owner-1127
  `6f37e2c38`), which shows gpu@0's box in true fullscreen. Chromium on :155 with the images of
  integrate/0.1.9e `ef4b3042d` (before round 019g4): Xonotic passes (window 29 fps, fullscreen 52.9
  fps at 1600x900), 0 A.D. passes (27.5 and 53.2 fps).
- Firefox draws a WebGPU canvas black here, in a page screenshot and drawn into a 2D canvas alike: a
  canvas cleared to orange, from the main thread or a worker's OffscreenCanvas, reads 0 0 0 (the
  installed Firefox 153 on Xvfb). So in Firefox the fullscreen stages are judged by the box shown
  and gpu@0's frame count (`seesGpuBox`, `cb275a859`); what a Firefox on a real display shows of
  gpu@0's box is unmeasured.
- Donna: f4f9249 leaves its GTK window's frame to IceWM, and its test passes Donna's first screen
  with Enter; to run once Donna is rebuilt.

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9): the Donna, Xonotic and 0 A.D. desktop tests read the page and passed in the round's GPU stage.
