# The desktop's page crashed (SIGILL) in a sandboxed Chrome with many programs open

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: bug,desktop,memory,chrome

Take 1 of the pi-desktop video (29 November, work/videos-2026-11-29/pi-desktop-live/takes/take1.*):
Chrome 156 with its sandbox on (`chromiumSandbox: true`, as a person's Chrome runs), on Xvfb :155
without a GPU, the desktop of feature/pi-desktop with Pi working it: 16 processes, among them two
Ghostty windows (827 and 512 MiB in use), Xsdl, PCManFM, IceWM, amy-gui, the System Monitor and
Pi. 343 s into the take the page showed "Aw, Snap!" with error code SIGILL. The tests run Chrome
without the sandbox (Playwright's `--no-sandbox`), and take 2 runs so.

Not known: the cause. One guess, unmeasured: the sandbox limits a renderer's data, and each
threaded program's memory takes its maximum as it starts (page/process-worker.mjs), which a
refused growth halves only at that start.

## Done when

The crash is reproduced in a sandboxed Chrome and its cause measured, then fixed or recorded as a
limit; or a desktop with as many programs runs in a sandboxed Chrome without it.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 29 November. Not reproduced.
