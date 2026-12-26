# The page `dolly-build init` writes shows a small desktop on a phone

- STATUS: CLOSED
- PRIORITY: 230
- TAGS: npm,phone,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** The project from the composer runs. Opened at a phone's size, agent and terminal stand side by side in letters a third of their size, as on a monitor seen from far away.

**Measured.** Chrome's phone mode, 412 by 839, the same built site twice: as written, cher sees a wide screen (`work/swarm/scratch-03/home/phone-60.png`); with one line more in `public/index.html`, letters and bar have a phone's size (`work/swarm/scratch-03/home/phone2-30.png`). That the two windows still share the width there is the other need, 03-beside-halves-a-phone.

**Where.** `scripts/dolly-build-init/public/index.html` has no `<meta name="viewport" …>`; the site's own pages have it (`index.html`, `menu.html`, `terminal.html`, line 5). Without it a phone lays a page out about 980 pixels wide.

**What it would unlock.** "One link, phone and PC" for everybody who makes a sandbox with npm.

**Ways to do it**
1. `<meta name="viewport" content="width=device-width, initial-scale=1, interactive-widget=resizes-content">`, as `terminal.html` has it, and a word in `docs/embedding.md` for pages people write themselves. One line; new projects only, those that exist keep their page.

**How to know it's done.** A page from `init`, opened at a phone's size, has the phone's bar and one window at a time; checked where `test/npm-browser.mjs` opens that page.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
