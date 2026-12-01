# The time zone in the runtime, as the clock is: no timezone@0 module

- STATUS: CLOSED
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

Done in the branch: the runtime hands every image the zone, `host/timezone/` is gone, and
`core` installs `tzdata`. Verified in Chromium and Firefox at each step (below). Left for the
integration round: `core`'s new pin repins 150 of the 299 recipes, so the catalog rebuilds,
`donna` among them (the 9 GB build slot); then `test/timezone-browser.mjs` (its desktops) and the
Donna test run on the rebuilt catalog. This tree's catalog is narrowed to `default`, `system`
and what they are built from.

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

## Where the rules go: `core` (decided 2026-11-25)

`core` installs `tzdata` (an `INSTALL` row in `Dollyfile-core`), and `default` and the
desktops drop their own rows. Why `core` and not `system`:
- `default`, both desktops and every application made of packages are not built `FROM system`:
  with the rules in `system`, each would need its own row, and an image that forgets one (the
  coming Ladybird image, say) shows UTC under the browser's `TZ`.
- Every opened image with `date` has `core` (57 of them, measured from the catalog's
  manifests), and `core`'s own `ls -l`, `stat` and `touch` call `localtime`
  (`programs/commands/`): the rules belong with the shell, not with one toolchain.
- `posix` (which has `date`) reaches the same images, but `core` is what every image has.
- What has no `core`, the build toolchains (`system-build`, `zig-build`, ...), keeps no rules
  and shows UTC.

The cost is the catalog: `core`'s pin changes the pins of 150 recipes (everything `FROM system` or
installing `core`: LLVM, Rust, Godot, Blender, the desktops, `donna`), so every image people open
rebuilds once, in the round. Size, per image with `core`: `default` 12,323,991 to 12,593,939
bytes (+270 KB), encoded (what a browser downloads) 5,263,805 to 5,338,112 (+74 KB); `system`
153,562,224 to 153,832,172, encoded 43,109,078 to 43,177,263 (+68 KB). `core` itself holds no
zone file (a package keeps only what it declares): 1,149,577 to 1,230,802 bytes, its record of
the row and the recipes of `tzdata`'s chain.

## Donna

Nothing to do for it to keep working (measured, step 1 below). Handing over the operating
system's zone is `20261124-121706-donna-timezone`'s, rewritten for the runtime's contract: a few
lines on Linux and macOS, but Windows has no IANA name without CLDR's table, the change is in
Donna's own repository, and the `donna` package then rebuilds in the 9 GB slot.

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

## Evidence, step 2: the rules in `core` (2026-11-25)

- Built `core`, `default` and `system` (55 s). A scratch check (`build/tz-evidence/`, not
  committed), browser zone `Asia/Kolkata`, in Chromium and Firefox: in `default` and in an image
  `FROM system` with a shell as ENTRY, `$TZ` is the browser's answer, `date +%z` is `+0530`,
  `/etc/dolly/installed` names `tzdata` and `/usr/share/zoneinfo/Asia/Kolkata` is there.
- `test/timezone-browser.mjs` needs the desktops, which this tree does not rebuild (their
  closures are 20 and 45 images, LLVM among them): the round's.
- Source suites pass (401, 76; `commands.test.mjs`'s sleep timing failed once on a loaded
  machine and passed alone).
- The seed did not change in either step: image inputs `sha256:55126e0d…`, and `dist/dolly.data`
  is byte for byte `work/integrate-018`'s, so two checkouts of one commit print the same inputs.

## Done (2026-11-26)

On main since round 019f's merge (`2f2e563da`): no `host/timezone/` and no recipe naming
`timezone@0`; `docs/browser-boundary.md`'s `runtime@0` row names the zone and what the guest learns;
round 019f's suites passed `test/timezone-browser.mjs` and `demos/donna/test/donna-browser.mjs` in
Chromium and Firefox. Donna's own hand-over is task `donna-timezone`, pinned for the seed round.

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9): the page hands every image the browser's time zone.
