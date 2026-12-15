# `npm run image` narrows a tree's catalog to one build's closure, breaking every test started meanwhile

- STATUS: OPEN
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
