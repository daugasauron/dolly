# Two image builds in one tree collide on the builder's Chrome profile and port

- STATUS: CLOSED
- PRIORITY: 110
- TAGS: bug,tooling,0.1.9

Met three times on 2026-11-24/25:
- Ladybird's tree: EADDRINUSE on 127.0.0.1:36368, its deps image lost.
- The Ladybird desktop agent's tree: a ghostty-gtk build beside a closure build, EADDRINUSE on
  127.0.0.1:22530.
- Chromium's tree: chromium-ui beside a tsgo build.

In each, a second `npm run image` in the same checkout failed within a minute. Both builds use the
tree's one snapshot browser profile (`.cache/snapshot-browser-profile*`) and its port, so the
second fails late and leaves the first's slot taken for nothing. An agent cannot tell from the
slot that its own tree is busy.

## Done when

A second image build in a checkout either runs beside the first (a profile and port of its own)
or refuses at once, naming the build that holds the tree, before it takes a slot. A test starts
two builds in one checkout and shows which.

## Closed (2026-11-25)

A second image build in a checkout refuses at once, naming the one that holds it
(`scripts/image-build-lock.mjs`, taken by `scripts/build-image.mjs` for every build but `--plan`): the
lock file `build/image-build.lock` names the build's process, its images and its start; a lock whose
process has ended is taken. Running beside the first was not chosen: the two would also share `dist/`,
its catalog and the staged sources. Measured in this tree: a `libdolly-sockets,system,default` build,
then a `default` build started while it ran exited in a second with "dolly: another image build holds
this checkout: process 1031432 (libdolly-sockets,system,default), since …". `work/slot.sh` takes its slot
before the command starts, so the refused build holds a slot for that second.
`test/image-build-lock.test.mjs` holds the lock in one process and shows the second refused, then
taken once the first has ended.
