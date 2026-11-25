# Two image builds in one tree collide on the builder's Chrome profile and port

- STATUS: OPEN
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
