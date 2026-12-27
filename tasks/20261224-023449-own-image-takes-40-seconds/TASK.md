# From a chosen set of tools to one's own running image: 40 seconds, 5 of them building

- STATUS: CLOSED
- PRIORITY: 250
- TAGS: packages,performance,npm,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** The composer hands over a recipe. The page can already build it and start it without a server (`/custom`): agent, cher, DuckDB, Typst and jq as an image of their own. That is the strongest thing Dolly has for custom sandboxes, but nobody watches a log for 40 seconds.

**Measured** (Chrome, everything from this machine's own server, load about 45; the page's own log, `node demos/compose/test/cost-browser.mjs` on `swarm/compose`; the first figure is when the step began)

| Step | from | takes |
| --- | --- | --- |
| before the first package is there | 0.5 s | 10.0 s |
| 38 packages read, one after another | 10.5 s | 16.5 s |
| the build itself: every INSTALL of the recipe | 27.5 s | 6.0 s |
| the image captured, checked and kept | 33.5 s | 5.4 s |
| the new image started, to cher's first frame | 38.9 s | 1.3 s |

"Try it" in the same page puts the same tools into the running session in 2 seconds, because the packages come while the person is still choosing.

**Where.** `site/image-build.mjs`: `resolve` reads the description of every image that any package was ever built with, each only after the one before (for this recipe 83 files, 9.3 MB), then `materialize` reads each package the same way, one at a time, digests it, writes it to the browser's storage. The digest is `page/sha256.mjs`, in JavaScript: 499 ms for 100 MB here against 88 ms with WebCrypto (Node, `node work/swarm/scratch-03/closure.mjs`). Over a real network the 83 requests in a row cost 83 round trips on top.

**What it would unlock.** "Make me a sandbox for this" answered with a link that opens in ten seconds; an agent that builds, tries, changes and builds again.

**Ways to do it**
1. Descriptions and packages fetched several at a time, the order kept only where the build needs it. Page side only; no contract, no image changes. I expect most of the 26 seconds from this; not tried.
2. The descriptions of a release in one file, or the published digests in `dolly-images.json`, so that only the packages' own descriptions are read. Changes what a release publishes.
3. Packages digested by WebCrypto piece by piece: each pack has its own digest already, and it is small enough to hold.

**How to know it's done.** The same recipe under 12 seconds on the first visit and under 6 on the second, in both browsers, and a changed byte in any package still stops the build.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
