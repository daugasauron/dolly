# The landing page: ordinary HTML that the browser scrolls

- STATUS: OPEN
- PRIORITY: 200
- TAGS: landing,release

The owner, 25 December 2026: "Improve the landing page, its not smooth. Scrolling was off and had trouble with it on the
phone, it should be PRISTINE." and "on the landing page I want things to start in a window, never fullscreen."

## Cause

The page of 0.1.11 is a canvas. `demos/landing/home.c` draws the tiles and `scroll.c` computes the scrolling, momentum
included; the canvas has `touch-action: none` and the document has nothing to scroll (0 px) and no text (0 letters). So
the browser's scrolling, its address bar, pinching, finding and keys have no part in it.

## What is there now

`sites/slopshare.dev/index.html` with `front/`: one HTML page. Each entry is a link that `site/windows.mjs`
(`tasks/20261225-075217-one-site`) opens in a window; without JavaScript it is a link. A tile of the desktop is
`./landing/#NAME`: the route writes the name to `/tmp/opened-with`, home (`home.c`) opens that tile.

## Open

- The demos (class `new`) are provisional: the owner picks; their images are not on this branch, so
  `demos/landing/front.test.mjs` leaves them out until they are.
- `home.c` has the change but no image has been built with it.
