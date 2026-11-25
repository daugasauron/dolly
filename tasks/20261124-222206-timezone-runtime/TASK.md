# The time zone in the runtime, as the clock is: no timezone@0 module

- STATUS: OPEN
- PRIORITY: 150
- TAGS: core,runtime,owner,0.1.9

The owner (2026-11-25): "Btw.. I kind of regret the timezone module. The normal clock is baked into the
runtime right? I want to do the same for time zone."

`timezone@0` (`host/timezone/`, closed task `20261123-132255-timezone`) gives an image that declares it
the browser's zone name as `TZ`; the clocks are `runtime@0`'s (`env.dolly_clock_realtime`,
`env.dolly_clock_monotonic`). The zone moves into `runtime@0` the same way: the runtime Worker
hands the kernel the browser's zone name before the image is restored, for every image. The
`timezone@0` module goes. The rules stay the image's own (`tzdata`), so they belong where every
image has them. Measure the size, and decide between the `system` image and another place.
`20261124-121706-donna-timezone` changes with it: Donna's runtime may give the operating system's
zone, and no image declares anything.

## Done when

- No `host/timezone/`, and no recipe names `timezone@0`.
- In Chromium and Firefox, with the browser's zone unlike the machine's, `date` in `default` and in
  the desktops shows the browser's local time (`test/timezone-browser.mjs`).
- The browser-API allowlist names the zone in `runtime@0`'s row, and `docs/browser-boundary.md`
  says what the guest learns.
- The Donna test passes.
