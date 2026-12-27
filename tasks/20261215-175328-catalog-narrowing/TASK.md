# `npm run image` narrows a tree's catalog to one build's closure, breaking every test started meanwhile

- STATUS: CLOSED
- PRIORITY: 300
- TAGS: tooling,build,tests

`npm run image` (and `DOLLY_BUILD_IMAGES=a,b npm run image`) rewrites the tree's dist/dolly-images.json,
dolly-images.mjs and amy-index.txt to that build's closure; the catalog stays partial until a full
`generate-routes` runs. Any test started meanwhile fails on an image missing from the catalog (lane B's
whole cher series, 60 runs, 15 December: a TypeError in test/browser.mjs's composed()), and amy offers
only the closure's packages (the home planner hit it on 14 December; dolly-workspace-layout notes it
since October). Every agent re-learns it.

Done when: building some images leaves the rest of the catalog as it was (the build updates its images'
rows and keeps the others), so tests and amy keep working during and after a partial build; a test
proves it (build one image in a tree with a full catalog, the catalog still lists every image).

## Done (17 December 2026)

fix/catalog-keeps-images: `generate-routes.mjs` stages and inspects only the selection's sources, as
before, but writes the catalog as `keptCatalog(previous, rebuilt, order)` (scripts/image-directory.mjs):
the selection's records again, every other record the checkout's catalog had, with the static sources
those read; the menu, amy-index, pages and views cover the same set. Evidence, on a copy of
work/serve-11q's catalog (351 images, the same recipes as main): `DOLLY_BUILD_IMAGES=jq` with main's
script left 20 images; with this one, 351, and dist/dolly-images.json and amy-index.txt byte-identical
to before. test/dollyfile-catalog.test.mjs holds the rule (a rebuilt record replaces, the others stay,
gone recipes drop); catalog, image and graph tests 28/28. A checkout whose catalog was already
narrowed stays so until a full `npm run image`.

## Closed (26 December 2026)

Its work is in v0.1.11 (the merge is in that tag's history).
