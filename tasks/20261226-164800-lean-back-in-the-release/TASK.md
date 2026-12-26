# Lean goes back into the release; no package leaves to save time

- STATUS: OPEN
- PRIORITY: 100
- TAGS: release,owner,lean

## The owner, 26 December 2026, about 16:48

"Of course lean should be in the release.... Don't just go and remove hard earned packages..."

And on 25 December (20261225-052317-unlock-round), when the old demos went: "This does not apply to external programs and things
that are a part of the toolchain of course, only things like airtime, voxel, slopyard etc."

## What happened

Lean was on the site in 0.1.11. An agent took it off the site's list on 25 December at 23:45 (be8d10a8f) and left its four images out of
the big build (scratch-R4/catalog.sh), to save build time. Nobody asked the owner; the owner heard of it only on 26 December.

## To do

1. be8d10a8f undone on round/unlock; the link stays on the landing page.
2. lean-stage0, lean-std, lean-meta, lean built beside the running build, on the release's runtime (about 1 h 40 alone by R4's table).
3. Lean's tests in Chrome and Firefox; installing it with amy.
4. Every image, package and npm package of 0.1.11 compared with the release; what is missing without the owner's word goes back.

## The rule from now on

No image, package or link leaves a release to save time. If the time is short, the owner is told, and they decide.
