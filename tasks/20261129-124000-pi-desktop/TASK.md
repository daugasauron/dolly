# Pi controls the desktop through the X server (pi-desktop), with a demo video

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: 0.1.9,pi,desktop,x11,video

The owner, 29 November: an extension to Pi, a separate amy package for the desktop, that uses the X
server to control the environment: install and start Pi and the extension, and Pi controls the whole
desktop. A new demo video of it with OpenRouter, doing something that shows off the setup.

## Done

- feature/pi-desktop (472f27168, d7c7514b7), merged into fix/memory-report (cc931e937) for round 019v:
  xdotool 3.20211022.1 with libXtst 1.2.5 (demos/x11/Dollyfile-xdotool), and the pi-desktop package
  (demos/pi/Dollyfile-pi-desktop): x11-shot, a screenshot of the X server as a PNG, and Pi's
  extension desktop.js with the tools desktop_screenshot and desktop (move, click, drag, type, key,
  scroll, wait). Only the newest screenshots go to the model.
- demos/pi/test/pi-desktop-browser.mjs: a scripted model opens the System Monitor through the tool
  and gets the screen as a PNG; passed in Chromium and Firefox on feature/pi-desktop.
- The video: work/videos-2026-11-29/pi-desktop-live/pi-desktop.mp4 (2:00) with its README:
  openai/gpt-6.1-sol on OpenRouter, 20 requests; System Monitor, mtPaint painting, Mousepad poem,
  Ladybird.

## Left

- Round 019v passes with it; the video goes beside the release's videos.
- Anthropic's models through OpenRouter fail in the browser: OpenRouter's CORS refuses the
  anthropic-version header that Pi's anthropic-messages API sends.

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9): pi-desktop in amy's tiles, its test passed in rounds 019y and 019z2; the videos are in `work/videos-2026-11-29/pi-desktop-live/`.
