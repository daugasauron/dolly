# The package npm is not on the list of what is published on npm

- STATUS: OPEN
- PRIORITY: 85
- TAGS: npm,company,0.1.12

- `npm install` and `npm test` work on the site, but `npm` is missing from `config/npm-images.txt` in `swarm/next-0.1.12-keys`, `-office-npm`
  and `-full`, so `dolly-build add npm` finds nothing and a company's own workspace cannot have it. Found by swarm agent 01 while it wrote
  the owner's overview page (`work/swarm/overview/index.html`), 23 December.
- Being added to `swarm/next-0.1.12-full`: only the list changes, no image. New names on npm need the owner.
- Done when a project made by the guide adds it and runs `npm install` and `npm test` in both browsers against a registry on this PC.

State, 27 December 2026. On `config/npm-images.txt` since tonight (fix/answer-loops, for round/unlock). Left: the run against a registry on this PC, with the npm packing.
