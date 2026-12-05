# A rebuilt catalog image in the image cache is used before the published one by every later build on the origin

- STATUS: OPEN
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
