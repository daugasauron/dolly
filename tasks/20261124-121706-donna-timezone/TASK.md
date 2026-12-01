# Donna hands over no time zone: its sessions show UTC

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: donna,runtime,0.1.9

`timezone@0` (`host/timezone/`, feature/timezone) first gave an image that declared it the
browser's zone as `TZ`, and round 019c's Donna test failed when `default` declared it: Donna (the
native host, ~/dev/donna) refuses an image that needs a module it lacks, and `donna run default`
is what the test does inside the X11 desktop.

Since `20261124-222206-timezone-runtime` (feature/timezone-runtime) there is no such module: the
runtime host hands every image the zone, as it gives the clocks, through kernel exports of their
own contract, `abi/dolly-timezone-0.wat` (write the name at `dolly_timezone_name_address()`,
then call `dolly_timezone_set(length)`, before the image is restored). No image declares
anything, so Donna runs every image as before; it calls neither export, and its sessions have no
`TZ`: UTC.

## What Donna would do

Its Worker-side equivalent, where it starts the kernel (`src/images.rs`, before the restore):
the operating system's zone by IANA name, admitted as the page admits the browser's (at most 64
bytes of `[A-Za-z0-9_+-]` components between slashes), else nothing. On Linux and macOS: `TZ`
when it names a zone, else the target of the `/etc/localtime` link after `zoneinfo/`; on Dolly
(Donna as a package) `TZ`, which the page's runtime set. Windows names its zones its own way
(`GetDynamicTimeZoneInformation`) and needs CLDR's table to reach an IANA name, so there it hands
over nothing, or takes a crate that carries the table.

Not done in the timezone-runtime task: it is a change of Donna's repository, and the `donna`
package then rebuilds (the 9 GB build slot), which that task's tree does not use.

## Done when

Donna hands over the operating system's zone on Linux and macOS (and on Dolly), and in its
session there `date +%z` is the zone's offset; the Donna test passes in Chromium and Firefox.

## State (2026-11-25, night)

Donna hands over the system's zone: `~/dev/donna` `4948778`, at the kernel's boot (`src/kernel.rs`,
`hand_over_time_zone`), before any restore, as the page's runtime does: `TZ` when it names a zone,
else the zone `/etc/localtime` links to, admitted by the page's rule (at most 64 bytes of letters,
digits, `_`, `+` and `-` between slashes); Windows hands over nothing. Measured natively on Linux
against this tree's catalog (`donna run`): with no `TZ` the session's `TZ` is `Asia/Tokyo` (this
machine's link), with `TZ=Europe/Paris` it is `Europe/Paris`, and `TZ=../etc/passwd` is not handed
over. A program compiled in `system-build` formats `%z` as `+0900` under `TZ=JST-9`; that image has
no `tzdata`, so an IANA name there reads as UTC, as in the browser. Donna's new test
`the_system_time_zone_is_the_sessions_tz` passes. `demos/donna/source-pins.sh` pins `4948778`.

Left: the `donna` package built from that commit (it needs the 9 GB slot; its sources staged with
`DOLLY_BUILD_IMAGES=donna`, then `update-recipe-pins.mjs --sources` for the archive's pin, which this
tree did not do: the staging of donna's closure took 12 GB of disk at the floor) and
`demos/donna/test/donna-browser.mjs`, whose session now types `date +%z` with the browser's zone set
to Asia/Kolkata (Chromium names it Asia/Calcutta, which `tzdata`'s backward links keep) and expects
`+0530`, in Chromium and Firefox: the integration round builds the package and runs it. macOS is not
measured.

## Built and tested (27 November)

Round 019g4 (`integrate/0.1.9e` `03961e8f2`) built the `donna` package from Donna `ae500e0`, which
holds `4948778`; `demos/donna/test/donna-browser.mjs` passed in Chromium and Firefox, its nested
session's `date +%z` printing `+0530` under the browser's Asia/Kolkata. Left: macOS, not measured
(no Mac here); its path is Linux's (`TZ`, else `/etc/localtime`'s link after `zoneinfo/`).

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9): Donna hands its sessions the system's time zone; `demos/donna/test/donna-browser.mjs` passed in the round.
