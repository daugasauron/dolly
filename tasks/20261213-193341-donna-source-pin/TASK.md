# The donna image builds from Donna's live checkout, not its pinned commit

- STATUS: CLOSED
- PRIORITY: 380
- TAGS: bug,build,reproducible,donna,0.1.11

## Finding (13 December 2026, round 11n's first seed)

demos/donna/prepare-sources.sh runs `${DONNA_CHECKOUT:-~/dev/donna}/dolly/build.py source`, which
archives that checkout's working tree (ROOT): its files and Cargo.lock as they are. The pin
demos/donna/source-pins.sh (DOLLY_DONNA_COMMIT=43e738a…) is not what is built. On 13 December
Donna's main moved (catch-up, the X11 and Wayland zips, 552a10f) and the checkout sat on another
branch; its new Cargo.lock made `cargo update -p libc --precise 0.2.186` fail, and round 11n's seed
stage failed at 19:30 (build/round/seed-11n-first.log in work/night-1201). The round ran again with
DONNA_CHECKOUT pointing at a worktree of the pinned commit (work/donna-43e738a).

## Next

1. prepare-sources builds the pinned commit: a clean export of DOLLY_DONNA_COMMIT (git archive or a
   worktree made from it), never the live tree, so a round's donna image depends only on the pin.
2. Then bump the pin to Donna's main (0.1.11 contracts, 552a10f or later) in a batch, with
   build.py's libc pin step working on that Cargo.lock (Donna's Wayland build added libc as a direct
   dependency), the donna image's tests passing.

## Done when

A round builds donna from the pinned commit whatever ~/dev/donna holds, and Dolly's donna image is
on Donna's current main.

## Done (lane A, 14 December 2026; fix/donna-source-pin)

Evidence: `work/evidence-2026-12-15/donna-pin/`.

- The pin has its URL now, `DOLLY_DONNA_URL`, the repository `DONNA_CHECKOUT` (default ~/dev/donna),
  and `scripts/fetch-pinned-checkout.sh donna` fetches `DOLLY_DONNA_COMMIT` into
  `.cache/donna-COMMIT`, verified, for demos/donna/prepare-sources.sh and the desktop's Donna icon.
  With ~/dev/donna on another branch (tasks/platforms-zips), 43e738a fetched clean made 3d89466e,
  the archive the recipe pinned (`pin-43e738a.log`).
- The pin is Donna's fix/amy-packages, 17d9587 (552a10f plus the amy and libc fixes). build.py's
  `cargo update -p libc --precise 0.2.186` failed on 552a10f's Cargo.lock because its Wayland
  backend asked libc 0.2.191; Donna asks 0.2.186 now. The archive is ae5d6ca4 (`pin-17d9587.log`);
  Donna's dolly/ (build.py, the icon) is unchanged, so only the donna package rebuilds
  (`scripts/core-impact.sh`: its images). A --no-ff merge of fix/amy-packages into Donna's main
  has the same tree: re-pinning the merge commit leaves the archive's SHA-256 as it is.
- Built in lane A's slim tree on round 11n's images: donna 46.4 MB, 504 s, peak 7.9 GB
  (`build-donna.log`). Its tests passed in both browsers: amy-browser, and desktop-donna on :151
  (the nested prompt 14 s after the press in Chromium, 16 s in Firefox) (`tests.log`).

## Closed (17 December 2026)

fix/donna-source-pin is in main, and the pinned commit 17d9587 is in Donna's main (git merge-base --is-ancestor): a round builds donna from the pin whatever ~/dev/donna holds, on Donna's main.

## Closed (26 December 2026)

Its work is in v0.1.11 (the merge is in that tag's history).
