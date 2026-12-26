# Closing the page during a save loses it without a word, on every page but the site's own

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: page,snapshot,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

- Where: `host/snapshot/ui.mjs`: `if (site) addEventListener("beforeunload", ...)`, and only once a session has a name. A page of one's own (`boot()` without `site`) never asks, and the first save has no name yet, so the site doesn't ask during it either.
- Seen: the first stranger, 25 December 17:35: Save, closed 12 s later while it said "Saving invoices...". Then `?session=invoices` gave "FATAL Session 'invoices' was not found in this browser". Note and report were gone. The save he waited for took about 40 s at load 60; mine 7 s at load 30.
- Mended outside, on `next/words`: `init`'s `public/saves.mjs` asks while a save runs or work is unsaved, and explains a name that was never saved in place of FATAL. The company guide's page asks always. Pages that exist already, and pages people write with `boot()`, keep the fault.
- In the module: ask on every page while `saving` is set. The unsaved case can stay the site's. Page side only, no image is rebuilt. No branch made: `init`'s page doesn't need it.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
