# The desktop's Donna, Xonotic and 0 A.D. tests read what the page shows

- STATUS: OPEN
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
