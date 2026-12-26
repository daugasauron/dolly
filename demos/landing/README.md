# landing

A start page that is a running Dolly, at `/landing/` of the site. The site's front page is a web page instead
([`sites/slopshare.dev/index.html`](../../sites/slopshare.dev/index.html)). The image holds a shell, its tools,
[cher](../cher/README.md) and one screen of tiles, and nothing else. A tile fetches what it needs when someone asks
for it: `amy install` brings the package, `nena` enables the host modules the package needs, and the tile's command runs.

- [`home.c`](home.c): the screen of tiles, each saying what it is and how much it fetches: rows in columns on a wide screen, everything there is on one, and boxes on a phone. Typing shows only the tiles whose name, words or group has a word that begins so. A tap, a click or a tile's
  key opens it. Its icon is the landing's own ([`icons`](icons)), else the X desktop's. A window of cher's (the terminal, Python at its prompt, the file browser, an X
  server with one client) opens over home; an application that draws the page itself (GridCraft,
  WordCraft, DeckCraft, PhotoCraft, the Godot games) takes the page until it quits. The images that are whole workspaces (the home planner, the workspace with an agent) are large tiles near the top where the page links them. Below the tiles are the page's other links and what the
  system holds at that moment (`/proc/memory`).
- cher's bar with a tab for each window, and how each tile's program runs, are
  [cher](../cher/README.md)'s (`cher-apps`).
- `href` ([`Dollyfile-href`](../../Dollyfile-href)): `href NAME` names one of the page's links (`href@0`, [`host/href`](../../host/href/href.mjs)).
  The page owns the list ([`site/links.json`](../../site/links.json), and the demo videos where
  the site has them); a program only names one, and the page offers it in its own words. The
  click that opens the new tab is the visitor's, on the page's own note.

On a wide screen a window opens framed over home, with a title bar (minimize, window or whole
screen, close); on a phone each is the whole screen under the bar, a workspace each, and a sideways
swipe along the bar moves between them ([`keys`](keys)). The leader key is the backtick, and its panel says what
may follow.

## Images

- `landing`: tiles that fetch and open Python, office apps, a shell; drawn by Dolly.
- `landing-home`: the landing's screen of tiles, its bar of tabs, and `href`.

Test: `npm run test:demos -- landing` ([`test/`](test/)).
