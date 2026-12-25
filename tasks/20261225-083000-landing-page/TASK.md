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

## Measured, 25 December (load 20 to 60, emulated phone 390 wide, processor slowed 4 times)

| | The page of 0.1.11 | This page |
| --- | --- | --- |
| Finger, Chrome phone | a new picture in 64 to 76 % of the frames, longest wait 66 to 109 ms | 0 of about 175 frames dropped (Chrome's own count, two runs of five throws); while pictures still arrive 13 dropped, none that Chrome counts against the scrolling; with `site/windows.mjs` loaded 1 of 377, at load 20 to 60 |
| Wheel, small steps, keys, Chrome and Firefox PC | Page Down, End and Home do nothing in a low window | every way moves, longest frame 17 to 26 ms |
| First text | 3.0 to 3.2 s | 0.2 to 1.2 s; at 400 kbit/s and 400 ms 0.8 to 1.2 s |
| Without JavaScript | nothing | whole, links lead to the images' pages |
| After a reload in the middle | not measured | the same place |
| Shifts while it loads, slow line | | 0.0004 to 0.0009 |
| Turning the phone | | the entry in the middle moves by one |

With a window open on the PC the wheel beside it scrolls the page (longest frame 24 ms) and over it does not; a jump
link leaves it open. On the emulated phone a pinch zooms to 5 and back to 1, and after a sheet and Back the page stands
where it stood.

Zoom, text and keyboard, 25 December, Chrome and Firefox: at 1440 wide with 200 % zoom, and with text at 150 % on the PC
and the phone, nothing is cut and nothing scrolls sideways. Tab reaches 69 links, each with a ring; Chrome brings each
wholly into sight, Firefox leaves one that is partly in sight where it is (as little as a fifth of a picture card).
Enter opens a window and its program has the keys; Ctrl+Shift+X and Enter close it (08's). Without WebGPU a demo's
window says so in one sentence.

A tile by its name, 25 December, Chrome: `home.c` of this branch was compiled in a landing session of older images and
started with the name in `/tmp/opened-with`: `netsurf` opened NetSurf, an unknown name opened nothing, and the file is
gone after it is read. Not run: the image built with it, and `./program/#NAME` through the page to that image. A build in
a tree with older images rebuilt the whole closure from system-build; it was stopped. The round builds it, unless cher3
takes the programs' names first: then `open_asked` in `home.c` goes again.

Not measured: a real phone and its address bar (no rule of the page uses the window's height, nothing is
fixed), Safari on a device; in Playwright's WebKit wheel and keys scroll and the layout stands. All pictures and icons together: 0.95 MB, loaded as they come near.

## Open

- The footer's "A sandbox in your own page" leads to `docs/npm.md` until the README with "A sandbox of your own"
  (branch next/npm) is published with the release; then to https://github.com/daugasauron/dolly#a-sandbox-of-your-own.
- The sizes under the demos are what Chrome fetched in the first 25 s from the hosted copies of 25 December (dominoes 7,
  the office 6, six worlds 10 MB: not named). Measure them again on the release's images.
- The demos' addresses (machine-page, windfield and the rest) are images of their own branches; the release needs them built.
- The demos (class `new`) are provisional: the owner picks; their images are not on this branch, so
  `demos/landing/front.test.mjs` leaves them out until they are.
- `home.c` has the change but no image has been built with it.
