# A session's clock is UTC: no time zone reaches it (owner: a new host module)

- STATUS: CLOSED
- PRIORITY: 110
- TAGS: page,host-modules,0.1.9

The X11 desktop's clock shows UTC (seen 2026-11-21, feature/x11-rice). The kernel sets every
process's environment itself (`kernel/dolly.c`: PATH, HOME, LANG, TERM; "The browser supplies none
of it"), and no image has a zone database.

## The owner's decision (2026-11-24)

Asked 2026-11-22 between a `tzdata` package with `TZ` set by hand (a) and the page handing the
kernel the browser's zone name (b), the owner answered "This is a new host module?" (2026-11-23)
and then "I already answered this, time zone is a new host module" (2026-11-24).

So: a versioned host module, in its own directory with its `module.json` like the others, that
an image declares to receive the browser's time zone; a `tzdata` package for the rules; no zone
reaches an image that does not declare the module. The authority it adds (the browser's zone
name, readable by the guest) goes into `docs/browser-boundary.md`.

## Done when

With the module declared, `date` in a session and the X11 desktop's clock show the browser's
local time in Chromium and Firefox; without it, UTC as now. The capability allowlist tests
name the module.

## State (2026-11-24, feature/timezone)

Built and passing in Chromium and Firefox; left: the merge, a round for the images pinned on
`dolly-docs`, and npm's new names (`dolly-host-timezone`, which an embedder of `default` now
installs beside its other host modules, and `dolly-package-tzdata` if it is to be listed).

### The module as built: `timezone@0` (`host/timezone/`)

- No import, no page side, no client, no header, no process operation. Its Worker side
  (`timezone.mjs`) reads `Intl.DateTimeFormat().resolvedOptions().timeZone` once, at the
  `kernel` phase (before the image is restored), admits it only as at most 64 bytes of
  `[A-Za-z0-9_+-]` components between slashes, writes it at `dolly_timezone_name_address()`
  and calls `dolly_timezone_set(length)` (`dolly-timezone-0.wat`: these two kernel exports and
  the bound). The kernel checks the same bytes and does `setenv("TZ", name)` in its own
  environment, which every root process starts from.
- **The kernel sets `TZ`; no program asks the module.** Why: `date`, IceWM's clock, xclock,
  Python and every other upstream program already read `TZ` through libc's `localtime`; a call
  a program makes would need a client, a header and a patch or wrapper per program, against
  "unchanged upstream source". With `TZ` the interface programs see is POSIX's own.
- An image's own environment (`/etc/dolly/environment`, loaded after) replaces it, and a
  session can `export TZ=...` as anywhere.
- `fixed`: enabling it later with `nena` would change only the kernel's environment, which no
  running shell inherits again.
- A build has only the build's modules, so no zone reaches a recipe's steps.
- Measured: the process libc is musl's own `__tz.c` (standalone Emscripten), which honours a
  POSIX `TZ` (`TZ=JST-9 date`) and reads TZif files from `/usr/share/zoneinfo`; without the
  file it shows UTC. A Worker sees the context's zone as the page does (Playwright
  `timezoneId`, both browsers), so the module needs no page side. Chrome answers
  `Asia/Calcutta` where Firefox answers `Asia/Kolkata`: the package keeps `backward`.

### The rules: `tzdata` (`Dollyfile-tzdata`)

IANA's tzcode and tzdata 2026f (`DOLLY_TZDB_*`; `DOLLY_TZDATA_*` is the Python wheel's in
`demos/python`). The recipe compiles `zic.c` with `cc` (it needs `-DHAVE_MEMPCPY=1`: upstream's
test knows the BSDs and Linux by name) and runs `zic -b slim` over the Makefile's `TDATA` files,
then checks four dates. 632 paths, a 358 KB package; `default` grows from 12.32 to 12.59 MB.

### Which images declare it

`default`, and the two X desktops, `desktop` and `x11-desktop` (two rows each, a commit of its
own for the integrator to carry to their owner's branch).

### Evidence

- `test/timezone-browser.mjs` (Chromium and Firefox, browser zone `Asia/Kolkata`, the machine's
  is `Asia/Tokyo`): in `default`, `$TZ` is the page's own answer and `date +%z` is `+0530`; in an
  image with `tzdata` and without the module, no `TZ`, `+0000`, and `TZ=Asia/Kolkata date +%z`
  is still `+0530`.
- `test/browser-apis.test.mjs` names the time zone as a browser API, in `timezone`'s row alone.
- The desktops' clocks, read from screenshots (2026-11-24, UTC 23:31, the machine 08:31 JST,
  the browser's zone `Asia/Kolkata`): IceWM's taskbar in `desktop` shows `Tue 24 Nov 05:01`
  (Chromium) and `05:02` (Firefox), xclock in `x11-desktop` 5:01 in both. No test of theirs
  asserts it: their clocks are pixels, and libc's `localtime` under them is what the core test proves.
- Also passing in both browsers with the module in `default`: host-modules, nena, shell-env,
  embedding, boundary, session-save. `default-browser.mjs` fails in this tree only because its
  catalog is narrowed to the core images (`amy-index.txt` lacks python).

## Closed (2026-11-25)

Round 019d passed on `integrate/0.1.9` `9f9653aec` (`scripts/round.sh verdict` in `work/integrate-018`: seed, images, the compiler's fixed point, lint, the suites in Chromium and Firefox with every demo, and the GPU stage), merged into main at `f905fd570`, tag `checkpoint-2026-11-25`. `timezone@0`, `tzdata` and `test/timezone-browser.mjs` are in main and passed in both browsers. `default` declaring the module waits for Donna: `20261124-121706-donna-timezone`.
