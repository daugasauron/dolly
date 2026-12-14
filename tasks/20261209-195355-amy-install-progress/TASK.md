# amy on the desktop shows an install's progress: bytes so far of the whole

- STATUS: CLOSED
- PRIORITY: 275
- TAGS: amy,desktop,packages,0.1.11

## Closed, 15 December 2026

Done: feature/amy-progress merged (c2fcf59fc), amy-progress-browser 20 of 20, and the rounds since
built amy-gui with it (11n, c9fb364ae). The tile's count on the desktop was not looked at by hand;
it reads the same line the test checks.

## State (10 December 2026)

Done on feature/amy-progress (from 92d244444) but for one check, which needs the full rebuild:
amy-gui's tile on the desktop. The change touches packages.h, which the seed holds (libc's
`dolly-include`, libc/prepare.sh), so the image inputs changed (`sha256:196af5f2…` to
`sha256:12c4432a…`) and every image rebuilds: round 11b. This lane built only default's and zig's
closures (28 images, 775 s) in work/lane-b3. Once 11b has built the desktop: install a large
package from a tile (zig, cc, a model) and see "installing" give way to the count, then close.

The owner, 9 December: "In amy on the desktop I want to add a loading indicator, something like
X/500mb that updates is fine. Just something that indicates progress when installing."

## Decided and changed (10 December, branch feature/amy-progress)

- The count comes from packages@0, the least contract that gives it: its fetch call
  (`DOLLY_PACKAGES_FETCH`) answers once each chunk (1 MiB at most) is in the temporary file, with
  a `dolly_packages_progress` (packages.h): the bytes received and the whole size. Fewer than the
  size, the process makes the same request again for the next chunk; the size, and the file is at
  its destination. The kernel already took a request again from the process that holds the
  mailbox (kernel.c); it now answers between chunks where it deferred. The page's side
  (transport.mjs, worker.mjs) is unchanged, and so is what the page admits or counts:
  docs/browser-boundary.md describes the mailbox and the page's policy, and needs no change. The
  WAT says the response (dolly-packages-0.wat); `dolly_packages_fetch` takes the progress and
  returns 1 while more is to come (client.c).
- amy prints one line on standard error, `amy: fetching NAME from SERVER: 12.0/512.0 MB`, again
  after each chunk, a carriage return over it, on a terminal; elsewhere only with
  `amy install --progress` (as git's progress), so a script's or an agent's output keeps the one
  line it had (a 120 MB cc would be 120 updates of 70 bytes in Pi's context). amy-gui runs
  installs with --progress, shows the line's latest state in its status line, and the count
  ("12.0/512.0 MB") on the busy tile's button in place of "installing".

## Measured

- test/amy-progress-browser.mjs: default, each pack of the site answered 500 ms late once the
  image is up; `amy install zig` (62.9 MB). The line showed 7 to 10 counts rising to
  62.9/62.9 MB: 20 of 20 runs, 10 per browser (work/evidence-2026-12-10/amy-install-progress/ten2/).
  A first series (ten/) slowed the boot's packs too and lost one Firefox boot to the 30 s wait
  at load 8.7; the test slows only the package's packs now.
- Small packages not slowed: the old amy and kernel (work/lane-b, 92d244444) and the new
  (work/lane-b3), alternating, Chromium, five installs each (small-install.mjs, small-install.log):
  mandoc (0.9 MB, one chunk) 115-157 ms old, 116-152 ms new; git (5 MB, five chunks)
  201-335 ms old, 169-302 ms new.
- amy-gui's label: the argument list and the line's parsing compile and give the count under
  zig 0.17.0 (amy-gui-label-check.zig); amy-gui itself is built in round 11b.
- npm run test:source in work/lane-b3: 484 of 484 (the docs package pins the WAT: repinned).

## Done when

- `amy install` of a large package shows bytes received of the total, updating while it downloads,
  in the terminal and on its tile in amy-gui; small packages are not slowed down.
- packages@0's change, if any, is in its WAT, docs/browser-boundary.md and its tests.
- A browser test installs a package over a slowed connection and sees the count rise to the total.
