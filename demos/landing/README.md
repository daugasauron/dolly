# landing

The page a visitor lands on: a running Dolly instead of a description of one. The image holds a
shell, its tools, [cher](../cher/README.md) and one screen of tiles, and nothing else. A tile
fetches what it needs when someone asks for it: `amy install` brings the package, `nena` enables
the host modules the package needs, and the tile's command runs. The base stays small and grows
with what the visitor does.

- [`home.c`](home.c): the screen of tiles (`/usr/share/landing/apps`). A tap, a click or a tile's
  key opens it. A window of cher's (the terminal, Python at its prompt, the file browser) gets a
  workspace of its own; an application that draws the page itself (GridCraft, WordCraft, DeckCraft,
  PhotoCraft) takes the page until it quits. Below the tiles are the page's links and what the
  system holds at that moment (`/proc/memory`).
- [`tabs.c`](tabs.c): cher's bar, a tab for each workspace with a window.
- [`href.c`](href.c): `href NAME` names one of the page's links (`href@0`, [`host/href`](../../host/href/href.mjs)).
  The page owns the list ([`site/links.json`](../../site/links.json), and the demo videos where
  the site has them); a program only names one, and the page offers it in its own words. The
  click that opens the new tab is the visitor's, on the page's own note.

Every window is the whole screen under the bar (`windows full` in cher's keys), on a phone and a
desktop alike; the leader key is the backtick, and its panel says what may follow.

## Images

- `landing`: where a visitor lands: tiles that fetch and open Python, office apps, a shell.
- `landing-home`: the landing's screen of tiles, its bar of tabs, and `href`.

Test: `npm run test:demos -- landing` ([`test/`](test/)).
