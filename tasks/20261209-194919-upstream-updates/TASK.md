# Every upstream program at its latest version, unless a pin has a real reason

- STATUS: OPEN
- PRIORITY: 285
- TAGS: upstreams,ports,0.1.11

## Paused: Chromium (owner, 10 December 2026, 08:10)

"Chromium and everything chrome related is PAUSED. Do not work on it." The Chromium 159 port
session is not done, nor V8 and Chromium's HSTS list, which follow it. (Chrome as the browser the
tests run in is the harness, not this.)

The owner, 08:15: "I guess it's good to keep the test harness chrome up to date." The harness:
Google Chrome 156.0.8078.47 (apt's candidate and the stable channel: 159.0.8154.58; the upgrade
needs the owner's sudo) and playwright-core 1.63.0 with its Firefox 155 (npm: 1.65.2). Both move
between rounds, before 11b's suites, not under an agent's ten-run series. Held (owner, 08:22:
"Lets hold chromium test harness upgrade"): Chrome stays at 156, Playwright with it.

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

First pass (9 December, 19:55; `work/upstream-audit/`): `inventory.mjs` lists main's inventory (481
rows: Pi's npm tree 120, amy-categories' tiles 37, Neovim's parsers 6, 318 single upstreams);
`latest.py` asks GitHub (gh api: latest release, highest stable tag) and GitLab instances (tags by
version) for the 318; `compare.py` writes `compare.tsv`. Its statuses are a heuristic, not verdicts
(tags such as GTK's MULTIHEAD_MERGEPOINT, SDL3's releases for SDL2, CPython's alphas): 76 current,
17 behind a patch, 55 a minor, 33 a major, 18 pinned to a commit, 49 unparsed, 61 off GitHub and
GitLab (Chromium, Go, Rust crates, Wine, Blender), 9 without a release or with an error. Named by
the owner: Pi 1.0.3 (npm 1.8.0, 3 December), Codex (no pinned version in the inventory; upstream
rust-v0.175.0), Ladybird (commit 48f845b3b4c2; upstream 2026.50.0, 8 December).

## Done when

- Every row of the inventory has its pinned and latest version and a verdict here.
- The updates are merged, built in a round and their tests pass; each kept pin's reason is written
  next to the pin (recipe comment or upstreams.json), so the next audit does not redo it.

## Verdicts

| Upstream | Pinned | Latest | Verdict |
| --- | --- | --- | --- |
| Pi (`@earendil-works/pi-coding-agent`, with pi-agent-core and pi-ai) | 1.0.3 | 1.8.0 (npm, 3 December) | Updated on `feature/pi-audit-2` (f0976f30d): `package.json` and the lock, `demos/pi/Dollyfile-pi`. It needed two things of Janis, `readline/promises` and `FileHandle.createReadStream` (Pi's read tool); then `demos/pi/test` 6 of 6 in Chrome and Firefox, and Pi on the desktop ran the Opus re-check of the pi-fable-audit task. Its catalog knows claude-fable-5-2 and claude-opus-5-5. Its npm tree (the inventory's 120 rows) is the lock's for 1.8.0. |
