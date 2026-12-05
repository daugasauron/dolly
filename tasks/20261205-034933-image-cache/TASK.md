# A rebuilt catalog image in the image cache is used before the published one by every later build on the origin

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: security,boundary

From arch-03's audit, section 6 (storage across versions), 5 December 2026, by reading; not run
in a browser.

## What the code does

The site's image cache (`site/image-artifact.mjs`: files of origin-private storage, indexed in the
IndexedDB `dolly-image-artifacts-v3`, which every version served on the origin shares) keys an
entry by the image build ID and the digest of the recipe. An entry of a catalog recipe is written
by `prepareImageArtifacts` from the published packs (`site/image-build.mjs` `materialize`,
checked against the catalog), and also by `site/build-worker.mjs:239` from a build: a rebuild
route of that image, or "building missing X artifact" when a build needs an image the directory
does not publish. A build's bytes are what its Wasm kernel captured
(`dolly_snapshot_capture_read`); the page checks only that the snapshot's `/etc/dolly/Dollyfile`
has the recipe's digest and retains the recipes it names (`describeImageArtifact`).

`prepareImageArtifacts.resolve` asks the cache first (`loadImageArtifactDescriptor`) and the
published metadata only when the cache has no entry for those inputs. So once a build of catalog
image X is in the cache, every later build on the origin that reads X (a `/custom/` recipe
`FROM X`, a rebuild route of an image built from X, a guest's `build@0` request) starts from that
build's bytes instead of the published ones, in any tab, until the entry is evicted or the build
ID changes.

## Why it matters, and how much

AGENTS.md counts every byte of Wasm memory as the attacker's, a build's kernel included. A build
whose kernel was compromised can leave bytes in the cache that later builds on the origin take
for X, beyond the tab that built them. What runs from them still runs with the modules its own
recipe declares (the identity's host requirements come from the digest-checked Dollyfile), so no
module is gained: this is persistence of a compromise across tabs, not a way out of the
perimeter. In practice a build of X runs X's recipe on inputs pinned by digest, so a guest that
asks `build@0` for X's exact text gets X's own bytes; the case needs a compromised build.

`docs/browser-boundary.md`'s Persistence section now names it beside sessions, exports and custom
images (`fix/arch-03-b`).

## Done when

The owner chooses: keep it (documented), or have `resolve` take the published image whenever
the directory publishes one for those inputs and the cache only for an image it does not
publish (offline, a rebuild of an unpublished recipe). The second changes what a user who
rebuilt X gets in later builds; Studio's flows would need checking.

## Closed (2026-12-06)

The owner, 5 December 2026: "go with your recommendation". By default a build reads the
published image; a locally built one is used only where it was built, or where the user opens it.

The change (`fix/image-cache`): `resolve` no longer asks the cache. It takes the directory's
published metadata for each image the build reads, and `materialize` takes the cache's copy only
when its bytes hash to the published digest, else the packs. An image the directory does not
publish for those inputs is built for that preparation alone; its entry in the cache serves no
later build. The cache's other readers name the exact digest they want: a custom image's tab
(Open image), which is the user's choice. Nothing in Wasm chooses an entry. A rebuild route runs
the image it built, as before. The site has no way to pick a rebuilt catalog image for a later
build, and none was added. Studio builds through `build@0` and the same `resolve`: a recipe
`FROM X` there gets the published X.

The reproducibility check (`npm run image -- IMAGE --reproducible`) loses its third, "warm" build,
which took every dependency from a build-written cache entry: two isolated cold builds remain
(`scripts/verify-snapshot-reproducibility.mjs`, `--unpackaged` now a plain flag).
`docs/browser-boundary.md`'s Rules say it; at the merge with `fix/arch-03-b`, the Persistence
sentence about "an image this browser rebuilt" no longer holds and goes.

Evidence, `test/image-browser.mjs` on `f5b3b389d` (6 December 2026, round 6's images): a rebuild
of system in one tab, whose build Worker was served with its capture changed (a line more in
`/etc/gitconfig`, as a compromised kernel may leave), runs those bytes there; a build `FROM`
system in another tab of the origin then reads system's packs again and makes the image the
published system makes, byte for byte; with system's metadata hidden, system is built, and the
next preparation asks to build it again. Chrome passed in 375.7 s, Firefox in 402.3 s. With
main's `site/image-build.mjs` the same test fails in Chrome at the second tab: its image was
built on the cached hostile system (`8e5c281e…` for `9bd40791…`, the cache's file read, no
pack fetched). `test/custom-session-browser.mjs` (a custom image built, opened and saved; a
rebuild route) passed in Chrome (150.8 s) and Firefox (158.9 s), and Studio's
`demos/studio/test/studio-browser.mjs` (`dollyfile-build` through `build@0`, Open image) in Chrome
(127.8 s) and Firefox (135.1 s).
