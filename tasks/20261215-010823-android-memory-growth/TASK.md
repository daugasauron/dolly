# Android Chrome: a program's first large allocation fails (ENOMEM) where the same program alone succeeds

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: bug,browser,memory,mobile

## State (15 December 2026)

Found by lane B while trying the window system's phone shell on an emulated phone
(`tasks/20261210-112750-window-system`). Reproduced; the cause is not found.

## Seen

Setup:
- The touch lab's AVD (`work/touch-lab/avd/phone`), run read-only: Android 17, 4 GB, KVM, Chrome
  145, no WebGPU adapter.
- The default image from lane B's tree, `nena enable gpu touch http`.
- The binaries from a desktop session.
- Scripts: `work/evidence-2026-12-15/phone-emulator/` (`start.sh`, `serve.mjs`,
  `build-binaries.mjs`, `checks4.mjs`, `input.mjs`).

Results:
- Under `phone-shell` (demos/windows on `feature/window-system`), a window's first frame
  allocation of 8.5 MB (1079×1974×4, `window.c`'s `realloc`) fails with ENOMEM ("window: Out of
  memory"), with one tab and one app. It happened in every run: four, with the shell keeping a copy
  of each window and without one.
- The same binary run alone from the shell, `timeout 5 /tmp/window one f2d45c 1079 1974 /tmp/x.log`,
  allocates it. Through `sh -c '…'` it failed once in one try.
- A lone process (`build/exp/memtest.c` in lane B's tree) allocated and wrote 9 MB six times, then
  1.5 GB in 64 MB steps, from the shell and through `sh -c`.
- `/proc/memory` then: the kernel 130 MB, four processes of 16.8 MB each.
- In desktop Chrome's Pixel 7 emulation the same window, under the same shell, resizes to
  1081×2200 (9.5 MB) every time (`demos/windows/test/phone-shell-browser.mjs`).
- `page/process-worker.mjs`: an unthreaded program's memory grows as it asks, and a grow the
  browser refuses is malloc's ENOMEM. Chrome's sandbox commits a renderer "under 32 GiB of grown
  memories in all" on the desktop; Android's limit is not known here.

## Work

1. Log, in the process Worker, every `memory.grow` the browser refuses on the phone: its size, the
   process's memory then, every other memory's at that moment.
2. Find Android Chrome's limit (grown or reserved bytes across a renderer's Wasm memories, or
   address space) and why the second process's grow meets it when a lone one does not.
3. Fix it where it lies, or report the limit to the program as it is now.

## Done when

- Two full-screen apps run under the phone shell on the emulated phone.
- Or the limit is measured and recorded, with what Dolly does about it.

## Closed (18 December 2026, 18:59)

Not done: phones are not a focus beyond cher's sketch (tasks/20261218-073207-cher-phone-sketch).
