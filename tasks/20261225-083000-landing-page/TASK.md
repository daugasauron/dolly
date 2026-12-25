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

## A stranger's phone, 25 December

Chrome emulating 360x640, 390x844, 430x932, 844x390 and 820x1180 with the processor halved (load 40 to 86), and
Playwright's WebKit, which can tap but not flick. `demos/landing/test/front-phone-browser.mjs` holds the rows with a star.

| | Before | Now |
| --- | --- | --- |
| The font arrives late * | Chrome shifts 0.0007 to 0.0012; WebKit by up to 2 px | 0 in both (the fallback fonts carry the font's widths and heights) |
| Text at 200 % * | 59 px of room to the side at 390, 90 at 360 | none (the jump links wrap) |
| Names on a narrow phone * | 15 words broken in two at 320, 3 at 360 | none (one column at 320) |
| Fetched before the first scroll, 1.6 Mbit/s, 150 ms, processor at a quarter | 633 kB on both phones, 932 on the tablet | 320 kB at 360, 556 at 390, 516 on the tablet |
| First text, first picture there | 0.6 to 1.0 s, 1.7 to 1.9 s | 0.8 to 1.1 s, 1.1 to 2.0 s (one run each: no difference shown) |
| Height of the jump and footer links | 41 to 43 px | 44 at least |
| What a screen reader reads | "long 6,952 stones" | "long, 6,952 stones" |

Right before and after: no flick moved the page the wrong way, moved an entry or shifted the layout; a flick that starts
on a card or a program opens nothing *; a finger in an open window leaves the page behind exactly still; Back after
turning the phone twice comes back to the same entry (8 px off in Chrome, 0 in WebKit). Contrast: grey 7.1, yellow 10.3, text 11.8 to 1.
Nothing on the page is animated.

Left as the browser has it: a finger that stops a moving page opened nothing in 75 tries, one that comes when the page
has stood still (18 ms and more) is a tap and opened all 15 times; a guard would swallow tapped links too. A swipe
clearly more sideways than up moves nothing, on an empty page as well.

Not measured: a real phone and its address bar (no rule of the page uses the window's height, nothing is
fixed), Safari on a device; in Playwright's WebKit wheel and keys scroll and the layout stands. All pictures and icons together: 1.44 MB in two sizes, 0.41 of them the small ones; a device takes one size, as it comes near.

## Open

- The footer's "A sandbox in your own page" leads to `docs/npm.md` until the README with "A sandbox of your own"
  (branch next/npm) is published with the release; then to https://github.com/daugasauron/dolly#a-sandbox-of-your-own.
- The sizes under the demos are what Chrome fetched from the hosted copies of 25 December until nothing new came for 12 s,
  each address once: house of windows 115.0 MB, rising city 70.9, the bell 64.7 (packs 60.9, the rest 3.8; agent 06 counted the
  same at a server) and 64.5 more at the first HANG (06's count), Dolly from inside 61.3, every byte 58.7, city of its own code
  42.0, twenty lines of C 38.2, the forest 28.2; not named: six worlds 9.5, wind 7.3, the office 6.2, the second dominoes 7.4.
  The programs' sizes are the first number of cher's own list. Measure them again on the release's images.
- The demos' addresses (machine-page, windfield and the rest) are images of their own branches; the release needs them built.
- The demos (class `new`) are provisional: the owner picks; their images are not on this branch, so
  `demos/landing/front.test.mjs` leaves them out until they are.
- "Desktop" and the program tiles open cher (its 40 names hold all 30 tiles; Home planner, the X11 desktop and Wine are
  not among them). `open_asked` in `home.c` has no caller left: take it out after site-6, it changes the old desktop's image.
- A tap on a demo that still loads opened the phone's keyboard over half the page once (emulated Android). In two later runs a tap
  brought none while the card's picture lay over the demo; after it, only where the demo had ended and a prompt stood. That phone
  has no WebGPU, so a tap just before a demo draws is not seen.
- Android's own Chrome 145 (emulated, site-6): 28 of 28 gestures of the whole row and 20 of 21 single ones scrolled as they should, the
  21st a fault of the test; no window opened. An earlier run had six swipes that moved nothing, three of which opened a window, at
  the minute the PC ran out of the swarm's memory; not seen again.
- An open window on a phone (390x844, 844x390, 375x667; Chrome with a finger, WebKit with a wheel): the page behind moved when
  a loading demo, the window's note or a refused page was pulled; a phone turned under the window left the tapped card wholly in view in 1 of
  12 cases in WebKit; a reload with a window open made the next Back do nothing. Mends are given to `next/site`; with them 0 of 60 pulls
  moved it, 24 of 24 cards were in view, 6 of 6 Backs closed. No finger can be moved in Playwright's WebKit: an iPhone's own flicks are not
  tested by us, nor is `touch-action` on the note, meant for Safari before 26.4 (webkit.org/b/240859).
- The page does without `viewport-fit=cover`: Safari then keeps it, and a window over it, clear of the notch by itself
  (webkit.org/blog/7929). By the book; no emulator here has a notch.
- If the owner reports a window's bar pushed off the screen after the keyboard closed: iOS 26.0 leaves fixed layers shifted then
  (webkit.org/b/297779, b/300523; an engineer of WebKit expected the mend in 26.1). No lines for it here.

## 25 December, afternoon: every demo opened in its window (Chrome, 50 Mbit/s, phone slowed 4x, PC at load 50-70, one play each)

- First picture of its own, seconds after the tap, on site-6. Phone: Terminal ready 3.6, bell ~2, dominoes 7.8, Desktop 9.1, wind 15.2,
  forest 16.5, six worlds 17.9, every byte 22.4, Workspace ~28, rising city 30.4, machine 30.9, office 34.7, city of its own code 35.5,
  house 36-43, twenty lines of C 42.8. PC: bell at once, six worlds 4.0, Terminal 4.0, wind 5.2, Desktop 5.8, dominoes 7.7, office 8.4,
  forest 9.3, city of its own code 15.5, every byte 16.1, rising city 16-30, machine 18-19, house 27.4, twenty lines of C 37.5.
  × left the page in the same place in every play; no page errors.
- The window looked for a demo's end by selecting the screen's text: a press, a drag and a release inside the image. On a slow start they
  moved the machine's camera (28 records in one phone play, 14 in one slowed PC play). Mended in the window (68fd5fb13).
- Site-8: four plays of the machine slowed 6x without a pointer record. Control on 9433: a mouse click and the terminal's reader write
  lines, a finger none (it goes through touch@0). The old window pressed in only 6 of 20 openings (07's count), so four silent plays are
  weak alone; the walk logs every card.
- Site-8's page on an emulated phone: 10 of 10 runs passed.
- Twenty lines of C and the city of its own code moved to 9436: 38.9 and 42.4 MB, new pictures, "39 MB". The city stands seen from
  the side by itself, from straight above in the old window.
- The house of windows ended by itself in 4 of 7 phone plays: a shader of 676,470 letters holds Chrome's graphics process until its
  watchdog ends it. It goes into the release only with that shader made small, or with a restart.
- Six worlds takes no gesture for 59 s after its first picture on the slowed phone (two shaders compile); mended in its source, not built.
- `demos/landing/tour.html` line 52 still says "Demo videos"; the front page says "Recordings". cher's Ladybird shows the tour, and the landing's
  image pins it: change the word when that image is rebuilt anyway.
- For the release: the forest, the machine and the bell open with their own page (film or still), not their bare image; the machine's image is
  called `machine` from c24a10f19 on, so its card's address and picture take that name. The deep hedger takes the bell's place among the
  demos when `/deep-hedger/` opens; the bell goes to the programs.
- Seen in Chrome only: the walk opens nothing in Firefox, where cher's own test drew black on 25 December (cause not known then).

## 25 December, evening: the walk on site-8 (Chrome, 50 Mbit/s, phone slowed 4x, PC at load 40-96, one play each)

Seconds after the tap to the demo's own first picture; until then the card's picture stands. Every gesture did what the card's words say, × closed all
but two, the page never moved, no page errors, no pointer record but my own.

| Card | Phone | PC | MB | Copy, and what to know |
| --- | --- | --- | --- | --- |
| Dominoes | 5.1 | 5.1 | 7.8 | 9435 |
| Six worlds | 9.0 | 5.2 | 9.9 | 9423, successor comes; takes the mouse on a PC: × only after Escape |
| Wind | 10.4 | 4.9 | 7.7 | 9412 |
| Dolly from inside | 17.3 | 14.9 | 61.8 | 9440, before its own page |
| Office | 7.3 | 6.4 | 6.6 | 9438 on the phone, PC too; takes the mouse: × only after Escape |
| Forest | film at once, 11.7 | film at once, 9.0 | 32 | 9441; the seconds are those without its page |
| House of windows | 36.8 | 25.1 | 115.6 | 9430, replaced since by 9431; the film's window still empty 4 s after going in |
| City that rises | 22.9 | 17.7 | 71.3 | 9434, replaced since by 9442 |
| Twenty lines of C | 11.2 | 9.2 | 38.9 | 9436, successor comes; some ten frames a second while a number is dragged on the PC |
| City of its own code | 20.0 | 11.9 | 42.4 | 9436, successor comes; seen from the side again; gravity's change compiled in under 12 s on the PC, not in 12 s on the phone |
| Bell | at once | at once | 66.3 | 9426; to be shaped only once Blender's 61 MB are there |
| Every byte | 15.4 | 13.0 | 59.1 | 9319 |
| Terminal | 3.5 | 2.7 | 7.6 | seconds to its prompt |
| Desktop | 7.2 | 5.6 | 17.0 | 9432 |
| Workspace | 15.5 | 16.9 | 62.7 | its picture; the agent ready between 42 and 72 on the phone, before 39 on the PC |

## 25 December, 19:00: the new copies, the machine's own page, Firefox

- On 9425, measured as in the walk. The city that rises (9442): first picture after 11.0 s on the phone, 11.8 s on the PC, 46.5 MB. The house
  of windows (9431): 22.9 s and 23.9 s, 105.0 MB; its card says "half a minute to open" (6daa25f94).
- The machine opens with its own page and still: 3 of 3 plays good, 64.0 MB.
- Firefox 162: the page scrolls evenly down and up (longest between two frames 34 ms, none against the wheel), no picture missing, × closes
  Desktop, Terminal and Workspace with the page where it was. Workspace ready to type after 7.3 s; the agent's own buttons answer.
- Other demos in Firefox 162 with WebGPU switched on (02, one play each, PC at load 62 to 76): Six worlds 17.7 s to the first picture, then about
  20 s "the graphics card is making the street", W walks after it; the wind 6.3 s, drawing over the field moves the grass. Console empty.
- The house's six repeats on the slowed phone (house10): 6 of 6 without losing the graphics device, × closes, no errors.
- 02's other three in Firefox (load 61 to 72): the office 15.2 s, the hammer breaks the glass; the city that rises (rise-12) 12.5 s, not watched to its
  end; Twenty lines of C (world7's copy) 9.2 and 10.2 s, an empty sky first, the land within 14 s more. No demo black or stuck, console empty.

## 25 December, night: scrolling looked at frame by frame

The owner: "it didn't feel nice, wasnt smooth. Things should be smooth and feel native, the smallest lags are problematib".

- The page has no listener for scrolling, wheel or finger, no shadow, filter, fixed layer or scripted scrolling; every picture has its size, is
  decoded aside and is sent in the device's own pixels. `demos/landing/test/front-phone-browser.mjs` now fails if a script hears a finger move
  (red with such a listener added).
- A trial of `scratch-r1/smooth/tonight.sh` at load 48 to 60, late frames in all / of those the page's own / longest ms. Phone: alone 17/0/37, first
  way down 33/0/49, second 46/0/65, after dominoes closed 37/3/51. Firefox on the PC 0 to 3, longest 35 ms. Chrome's PC numbers at that load say
  nothing (the page alone 80 late). The quiet run decides.
- What Chrome shows goes through its graphics process, where a starting demo works too: `tasks/20261225-215500-shaders-in-turns` (`next/gpu-turns`).
- A trap in measuring: Playwright's own waiting listens for fingers, and Chrome then scrolls the page on its main thread. Only `evaluate` is clean.
- On a first visit a start waited for the browser's file store to open, 0.5 to 4.9 s in some: `needs/r1-a-start-waits-for-the-browsers-file-store.md`,
  mended by R3 on `next/late-store`. Two copies told apart by one word, the house's returning visit: no pack downloaded again in 6 of 6.

## A new demo on the page

1. One entry in `every` of `scratch-r1/land/make.py` (name, bar title, title, line, size, words on its tile) and its name in `SHOWN`.
2. Its picture without a frame, 1280x800, given to `webp.mjs`: 800x500 and 480x300 (one of the large ones: 1280x800 and 800x500) in `front/`, and a
   line in `colours.txt`.
3. Its address in the site's map; `data-still` if the program draws its first picture with WebGPU, nothing if its page paints one itself.

The first three to six cards are large, so that the rows are full with any number: tried with 13 to 16 at 390, 844x390, 820 and 1600.

Shown and not yet the final copy: all demos are being polished, so pictures, sizes and plays wait for each. Coming: the deep hedger, the local models,
a Godot game, the text editor.

## The first ten seconds of a demo, from the page's side (25 December, 22:00)

A first visit through a line of 10 Mbit/s and 80 ms made on this PC, files kept as a release sends them, load 55 to 70, one play a number
(`scratch-r1/first/first.mjs`). Seconds from the tap:

| | window | runtime starts | packs asked for | packs there | program opens the card | first picture |
| --- | --- | --- | --- | --- | --- | --- |
| Dominoes (6.4 MB), Chrome PC, 3 plays | 0.02-0.04 | 1.5-1.9 | 1.9-2.8 | 7.2-8.1 | 9.5-12.2 | 10.0-13.2 |
| Dominoes, Chrome as a phone slowed 4x, 3 plays | 0.05-0.17 | 1.6-2.9 | 1.9, 8.8, 9.9 | 7.3-15.1 | 8.8-22.7 | 9.1-23.4 |
| Dominoes, Firefox | 0.04 | 1.7 | 2.4 | 7.7 | 8.3 | 8.4 |
| Six worlds (8.4 MB), Chrome PC, 3 plays | 0.02-0.03 | 1.7-2.1 | 2.2, 2.9, 6.3 | 9.1-13.2 | 9.7-14.2 | 13.1-19.1 |
| Six worlds, Firefox | 0.05 | 1.8 | 2.5 | 9.5 | 10.0 | 18.9 |

- The line decides: 5 to 7 s of the time are the packs' bytes. In 5 of all 22 plays the packs were asked for only after 4.5 to 9.9 s;
  that is most likely the browser's file store opening, not timed here; `next/late-store` waits 0.3 s for it at most.
- Tried and left out: fetching the 90 small files every start shares (1 MB) before the tap. The packs were then asked for 0.6 to 1.3 s earlier; the
  first picture came 1 s earlier on the phone's shape, 0.8 s in Firefox, and on the PC not at all. Every visitor would pay 1 MB for it. From the second
  demo on they are there anyway.
- Not separated: how much of the second between "packs there" and "opens the card" is this PC's load.

The creature (`demos/creature`, 9244): 334 MB on the PC, 250 on a phone's shape, clay in hand after 51 and 49 s. Its page named its files from the root
of the address and did not start inside the site; the card waits for that.

**Cards and the catalog (R1, 26 December).** Packaging leaves out a card whose image is not in the release and names it (7c41c966a). The page's CSS now
makes 2 to 5 of the demos large, by their number, so that no row has a hole with 4 to 14 of them; measured in Chrome at 320 to 1920 px
(`demos/landing/test/front-phone-browser.mjs`; it fails when the rule is broken). Six more demos have a 1280 px picture, for when they move up.
The deep hedger has a card, words and picture its owner's; it stands only where the image `deep-hedger` is in the release. Not yet played from the card in a window.

**The WebGPU notice (`next/needs-webgpu`): one failure without a proven cause.** 26 December, 01:25, WebKit, load about 90: the marked demo opened in a window
with an adapter was not ready in 60 s (run b3). No stacks, no text of the page. Counted afterwards, in turns, two starts an opening: marked 3 of 150 openings
late, unmarked 7 of 150. All three marked ones stood past the notice, in Dolly's own start; one of them has stacks, WebKit's stop in its garbage collection
(20261225-132436-webkit-start-stands-still), two have none. Known limit: an adapter request the browser never answers leaves the picture without a word at the
demo's own address; in a window the window speaks after 15 s.
