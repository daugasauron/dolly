# The donna image builds from Donna's live checkout, not its pinned commit

- STATUS: OPEN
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
