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

## State (2026-11-25, feature/timezone-runtime)

Step 1 done and verified: the runtime hands every image the zone, `host/timezone/` is gone,
`default` and the desktops install `tzdata` themselves. Next: the rules into `core`, so that
every image has them (below), which repins about half the catalog.

## How the zone reaches the kernel now

- `runtime@0`'s Worker side (`host/runtime/runtime.mjs`, `handOverTimeZone`) does what
  `timezone.mjs` did, at its own `start`, the kernel phase, before the image is restored: reads
  `Intl.DateTimeFormat().resolvedOptions().timeZone`, admits at most 64 bytes of
  `[A-Za-z0-9_+-]` components between slashes, writes the name at
  `dolly_timezone_name_address()` and calls `dolly_timezone_set(length)`. No option, no switch,
  no manifest field: every image gets it, as every image gets the clocks.
- The contract is the same, moved: `abi/dolly-timezone-0.wat` (from `host/timezone/`), listed in
  `runtime@0`'s `contracts`. The two kernel functions moved into `kernel/dolly.c`, beside the
  boot environment, with the bound from the generated `DOLLY_TIMEZONE_NAME_BYTES`.
- Why a contract file of its own rather than rows in `dolly-image-0.wat` or
  `dolly-supervisor-0.wat`: `dolly-image-0.wasm` is an image build input
  (`scripts/write-build-id.mjs`), so a row there changes every image's build ID; and Donna
  refuses an image directory whose `browser`, `supervisor`, `image` or `console` contract is
  not the one it was compiled against (`src/images.rs`, `kernel()`). As its own file, the
  contract changes neither, and a host that does not call it leaves no `TZ`.
- A build gets the zone too, as it gets the clock. No recipe step formats local time without
  its own `TZ` (searched: only `tzdata`'s checks, which set `TZ`).

## Measured

- Image inputs (`npm run build:runtime`): `sha256:55126e0d…` before and after the change, the
  same as `work/integrate-018`'s. The kernel is no image input; the seed did not change, so the
  zone itself rebuilds no image. The runtime ID changed (`5fb79552…` to `6f2f8ad1…`).
- `tzdata` (IANA 2026f, `zic -b slim`): 598 files, 346 KB of file data (292 KB without the
  hard links of `backward`); its package snapshot is 358,209 bytes, 95,594 encoded (what a
  browser downloads). For comparison: `core` 1,149,577 (445,213 encoded), `default`
  12,323,991 (5,263,805 encoded).
- Of the catalog's opened images, 57 have `date` (29 applications, 27 toolchains and
  `default`); every one of them has `core` (`/bin/slop`) and `posix`. The toolchains without
  `date` are build bases (`system-build`, `zig-build`, `go-build`, ...).

## Evidence, step 1 (2026-11-25, Chrome 156 headless and Playwright's Firefox)

- `test/timezone-browser.mjs`, browser zone `Asia/Kolkata`, the machine's `Asia/Tokyo`: in
  `default`, and in a shell on the files of `x11-desktop` and of `desktop` (an image built
  `FROM` each, whose ENTRY is a shell), `$TZ` is the browser's own answer and `date +%z` is
  `+0530`. Passed in both, 26 s each.
- The Donna test (`demos/donna/test/donna-browser.mjs`) passed in both (33 s, 34 s): Donna, as
  main's package built it (from the archive `6151ae7d…`), runs this tree's `default` with the
  new runtime, and needs nothing. The archive this tree stages is `7e4ff261…` (the recipe's
  pin): Donna's archive carries `dist/dolly-abi.json`, which holds every host module's
  manifest, so the round rebuilds the `donna` package (in the 9 GB build slot; a 6 GB one
  crashed its browser, as measured before).
- The core suite, each `test/*-browser.mjs` in its own browser slot, in both browsers: all 57
  passed. Not run: the four that need a display and the GPU (gpu-render, gpu-explicit,
  pointer, thread-workers) and the two that hold more than a slot's 6 GB (fs-growth,
  session-large-file).
- `node --test 'test/*.test.mjs'` (401), `'demos/**/*.test.mjs'` (76) and
  `'test/*.artifacts.mjs'` (22) pass.
- Rebuilt: `tzdata` (a comment), `default` (installs `tzdata`), `desktop`, `x11-desktop`
  (no `timezone@0`), `dolly-docs` and the 13 images built on it (the docs changed).
