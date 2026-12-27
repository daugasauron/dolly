# landing

The site's front page as a program: a running Dolly at `/landing/`, which the front page shows in a frame over itself
([`site/front.mjs`](../../site/front.mjs)). The words, cards, pictures and links are those of that page's HTML
([`sites/slopshare.dev/index.html`](../../sites/slopshare.dev/index.html)): [`page-list.mjs`](page-list.mjs) makes home's list from it, and the HTML is what a browser
without Dolly shows. The image holds a shell, its tools, [cher](../cher/README.md) and one page of cards and tiles, and nothing else. A tile fetches what it needs when someone asks
for it: `amy install` brings the package, `nena` enables the host modules the package needs, and the tile's command runs.

- [`home.c`](home.c): the page. Its pixels are drawn once by the processor and kept on the graphics card, where there is one, so a scroll only moves them ([`page.c`](page.c)). Typing shows only the tiles whose name, words or group has a word that begins so. A tap, a click or a tile's
  key opens it. A window of cher's (the terminal, Python at its prompt, the file browser, an X
  server with one client) opens over home. What draws the whole screen itself (a demo, a desktop, GridCraft, a Godot game) opens
  in a window of the page, by its link. What the system holds at that moment is read from `/proc/memory`.
- cher's bar with a tab for each window, and how each tile's program runs, are
  [cher](../cher/README.md)'s (`cher-apps`).
- `href` ([`Dollyfile-href`](../../Dollyfile-href)): `href NAME` names one of the page's links (`href@0`, [`host/href`](../../host/href/href.mjs)).
  The page owns the list, its own cards and links; a program only names one. In the front page the
  visitor's press opens it; `/landing/` alone offers it in a note, whose click is the visitor's.

On a wide screen a window opens framed over home, with a title bar (minimize, window or whole
screen, close); on a phone each is the whole screen under the bar, a workspace each, and a sideways
swipe along the bar moves between them ([`keys`](keys)). The leader key is the backtick, and its panel says what
may follow.

## Images

- `landing`: the site's front page, drawn by Dolly.
- `landing-home`: the landing's screen of tiles, its bar of tabs, and `href`.

Test: `npm run test:demos -- landing` ([`test/`](test/)).
