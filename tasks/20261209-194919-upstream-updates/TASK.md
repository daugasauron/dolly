# Every upstream program at its latest version, unless a pin has a real reason

- STATUS: OPEN
- PRIORITY: 285
- TAGS: upstreams,ports,0.1.11

## State (9 December 2026)

Open. The owner, 9 December: "I want an audit of all programs that checks whether they should get
updated. This includes pi, codex, ladybird etc. Boring time consuming work but I want it done. Some
packages are pinned at old versions for real reasons, but in general I want only the latest, as
long as it makes sense."

The inventory is the licences page's (`scripts/upstreams.mjs` `upstreamInventory`: every
`upstreams.json` row, its pinned version or commit, and the npm packages of each npm tarball). Each
row gets: pinned version, latest release upstream (registry, tags or releases), and a verdict:
updated (commit, the images rebuilt and their tests), kept (the real reason, e.g. a seed or compiler
coupling, a port patch that upstream breaks, a release that regressed), or a later round's (why).

## Done when

- Every row of the inventory has its pinned and latest version and a verdict here.
- The updates are merged, built in a round and their tests pass; each kept pin's reason is written
  next to the pin (recipe comment or upstreams.json), so the next audit does not redo it.
