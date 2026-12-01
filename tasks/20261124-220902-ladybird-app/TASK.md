# Ladybird running smoothly: its own application image, on X11 too, and a default application next to Ghostty on the desktop

- STATUS: CLOSED
- PRIORITY: 240
- TAGS: feature,ladybird,desktop,owner,0.1.9

The owner (2026-11-25, morning): "Your main goal today is to get ladybird running smoothly. I want
it as a separate application image and it should also run in X11, I want to add it as a default
application next to ghostty on the desktop. Slopshare.dev should be the homepage." With `20261124-215235-ladybird-owner-1125` (slopshare.dev
must open; dark by default).

Split: the Ladybird agent (`port/ladybird`) makes the browser itself smooth (the owner's flow, links, the
URL bar, scrolling, input, speed). A second agent (`feature/ladybird-desktop`) makes the application
image, the X11 path and the desktop's default application.

## Done when

In Chromium and Firefox, each by a browser test:
- Opening the `ladybird` application image shows Ladybird's window straight on the page, dark, with its
  home page, slopshare.dev, loaded; a link click and a typed URL load pages (slopshare.dev among them).
- On the X11 desktop, Ladybird runs as an X window (`GDK_BACKEND=x11`) with the same checks.
- The `desktop` image has Ladybird installed beside Ghostty, with a taskbar button, a desktop icon and
  IceWM's menu entry, and the README's key table names how to start it.
- Input to frame, a scroll and a page load are measured against Ghostty's and amy-gui's numbers.

## Sites that send CORS headers (checked 2026-11-25)

The owner: "The only limitation is CORS, it's a big one but everything else should just work. Find
some sites that allows CORS so you can try them." Each of these answers a CORS fetch with
`Access-Control-Allow-Origin` (every hop of a redirect too), checked with an `Origin` header:

- Plain documents: https://slopshare.dev/ (302 to /v0.1.8/), https://danluu.com/,
  https://karpathy.github.io/, https://lilianweng.github.io/, https://lite.cnn.com/,
  https://choosealicense.com/, https://hypermedia.systems/, https://ladybird.org/.
- Specifications: https://html.spec.whatwg.org/ (large), https://tc39.es/, https://www.w3.org/,
  https://www.w3.org/TR/css-2023/.
- Project sites with scripts: https://react.dev/, https://nextjs.org/, https://svelte.dev/,
  https://bun.sh/, https://www.typescriptlang.org/, https://rust-lang.org/, https://git-scm.com/,
  https://htmx.org/, https://getbootstrap.com/, https://brew.sh/, https://jekyllrb.com/,
  https://docs.github.com/en, https://pages.github.com/.
- Wikipedia's article API (HTML): https://en.wikipedia.org/api/rest_v1/page/html/Ladybird_(web_browser).
  The ordinary wiki pages send no CORS headers.

Any GitHub Pages site sends `*`. Without CORS headers, among others: MDN, Hacker News, Lobsters,
LWN, xkcd, BBC, go.dev, ziglang.org, nodejs.org, docs.python.org, DuckDuckGo and
`www.rust-lang.org` (it redirects to `rust-lang.org`, which has them). A page's subresources need
CORS too: an image or style from a host without the headers fails while the page loads.

## Done (2026-11-25, `feature/ladybird-desktop` at `bd00416f4`, not merged yet)

Each item of the done-when, by its test in Chromium and Firefox, with the package of `2515bdc29`:
- The `ladybird-browser` image: `ladybird-app-browser.mjs` passes (28.5 s, 27.8 s): the window on the
  page at once, dark, at slopshare.dev; a typed address and a link; danluu.com, lite.cnn.com and
  react.dev typed in and drawn.
- On X: `desktop-browser.mjs` passes (116.5 s, 116.6 s): Ladybird an X window (GDK chooses X11 where
  `DISPLAY` names a server) at slopshare.dev, a typed address and a link, its keys.
- The desktop: Ladybird installed beside Ghostty; Ctrl+Alt+B (measured to reach the page with real
  key events), the taskbar's `browser`, the desktop's Browser and the menu's Browser each start it;
  IceWM's Applications list has its entry; the README's table names the key.
- Measured beside Ghostty and amy-gui: the table below.

Left with the Ladybird agent (its task): a zoom may leave the page blank (both tests print it as a
known failure); the page backend's cursor blink (20 frames after a key on the page); `WM_CLASS`.

## Work (`feature/ladybird-desktop`, `work/ladybird-desktop`, from `port/ladybird` `d981e4157`)

Decisions:
- **The image is `ladybird-browser`** (`/ladybird-browser/`): a recipe is the file `Dollyfile-NAME`, and
  `Dollyfile-ladybird` is the package's, so the application cannot be `ladybird`. The catalog's
  convention for an application that opens into a package is the product's longer name (`neovim`,
  `gnu-emacs`), and upstream calls it "Ladybird Browser". `demos/ladybird/Dollyfile-ladybird-browser`,
  a file of its own beside the package's.
- **The home page is Ladybird's own setting**, `newTabPageURL` in `~/.config/Ladybird/Settings.json`
  (`LibWebView/Settings.cpp`; its settings page writes the same file): the page a window or a tab
  opens with when no address is given. The image writes the file as a person's configuration, as the
  desktop writes Ghostty's; the package needs no change for it. `ladybird` alone then opens
  slopshare.dev; `ladybird URL` opens URL.
- The image declares no `HTTP` rows: it keeps the page's policy. Rows would be explicit rules, which
  reject redirects (`docs/http.md`), and slopshare.dev answers 302 to `/v0.1.8/`.
- Asked of the package (integrator, 07:25; passed on with the redirect fix): upstream's desktop entry
  (`Meta/CMake/freedesktop/org.ladybird.Ladybird.desktop`, `Exec=ladybird %U`) and icon (the SVG upstream
  installs, and its 256x256 PNG, since IceWM here reads no SVG).

**The image opens** (`b35a3c47b`, Chromium, the package of `d981e4157`): the window is on the page 6 s
after navigation, 1280x800, and goes straight to `https://slopshare.dev/` from the setting, with no
address given. That package still fails the site's 302 ("Unable to connect", the Ladybird agent's fix)
and is light. Idle, the window draws no frame (the page's frame sequence stayed at 9 for 90 s).
Its snapshot is 247 MB, the package's 235 MB of it.

**On X** (x11-desktop, twm, Chromium): `amy install ladybird`, then `GDK_BACKEND=x11 ladybird
https://danluu.com/` in xterm. twm asks where to place the window 5.8 s after the command, and the
page is drawn by the next screenshot (`build/ladybird-desktop-evidence/explore/x11-chromium-02.png`):
the dated list in Nimbus Roman, links blue and underlined. twm frames the window above GTK's own
header bar (client-side decoration). Ladybird's log: `Not using GL: libEGL not available`,
`Using renderer 'GskCairoRenderer' for surface 'GdkX11Toplevel'`. The same in Firefox with
`https://lite.cnn.com/` (twm asks after 5.7 s): its story list drawn, its favicon in the bar; the
site's four web fonts fail ("Unable to connect"), which is the site's own: they answer 404 without
`Access-Control-Allow-Origin`, so a CORS fetch of them fails anywhere.

**GSK's renderer on X: cairo, by numbers.** GTK has no GL there to choose: libepoxy opens libEGL
or libGL at run time, and a static Dolly program has neither to open; Mesa here is EGL on the
surfaceless platform alone (no X11 platform, no GLX). What GL would cost was measured anyway, as the
least GSK's GL renderer does in a frame of a browser's window: one quad textured with the web view's
pixels, on softpipe (`build/ladybird-desktop-evidence/gl/composite.c`, EGL surfaceless, GL 3.3 core,
a default session with cc and mesa, Chromium):

| window | texture upload | the quad (softpipe) | readback | cairo's copy of the same rows |
|---|---|---|---|---|
| 1280x800 | 1.2 ms | 70.7 ms | 0.5 ms | 0.2 ms |
| 1600x876 | 1.7 ms | 116.3 ms | 0.6 ms | 0.3 ms |

Softpipe shades every pixel in its interpreter, about 70 ns a pixel for a texture fetch. One frame of
GL would cost a whole frame interval several times over, where cairo's path costs under a
millisecond. So GSK stays on cairo, which GTK chooses by itself; nothing is set.

**Keys, with real key events** (`build/ladybird-desktop-evidence/bin/keyprobe.mjs` and `keyprobe2.mjs`:
headed Chrome and Firefox on Xvfb `:159`, XTEST key events through ctypes, `sendkey.py`, a page whose
first `keydown` listener records and, as Dolly's page does, takes each key): Ctrl+Alt+B reaches the
page in both, as Ctrl+Alt+P and Ctrl+Alt+L do, and Ctrl+T does not. So the desktop's key for Ladybird
is Ctrl+Alt+B, by the README table's rule. Ladybird's own keys reach a page that takes them in both
browsers, and the browser then does nothing of its own: Ctrl+L, Ctrl+R, F5, Alt+Left, Alt+Right,
Ctrl+F, Ctrl+=, Ctrl+- and Ctrl+0 (no reload, no navigation, the page keeps the focus, zoom 1). Its
Ctrl+T, Ctrl+W, Ctrl+N and Ctrl+Q are the browser's, as the desktop README says of every application.

**The application image passes in both browsers** (`f027ba287`, the package of `2515bdc29`):
`ladybird-app-browser.mjs` in Chromium (25.8 s) and Firefox (28.2 s). The window is on the page
1.7 s and 3.0 s after navigation, at `https://slopshare.dev/v0.1.8/` (the 302 followed) 3.2 s and
1.6 s after it, dark (`build/ladybird-app-evidence/chromium-home.png`); a typed address 1.4 s
(both), a link 0.2 s and 0.3 s; Alt+Left, Ctrl+=, Ctrl+0, Alt+Right and Ctrl+L act; danluu.com
2.4 s and 1.5 s, lite.cnn.com 1.2 s and 1.0 s, react.dev 1.6 s and 1.9 s (Chromium, Firefox), each
fetched (200) and drawn; Ladybird draws danluu.com dark too.

**The application image's test without its home page and dark steps** (`ladybird-app-browser.mjs`,
which waits for the package with the redirect fix and dark; the same steps from a copy, the package of
`d981e4157`): passes in Chromium and Firefox. A typed address's page 1.5 s, a link 0.3 s; Alt+Left
and Alt+Right go back and forward, Ctrl+= zooms the page and Ctrl+0 back, Ctrl+L takes the bar; typed
with Ctrl+L, danluu.com draws in 1.6 s (both), lite.cnn.com in 1.4 s and 1.2 s, react.dev in 2.8 s
and 1.8 s (Chromium, Firefox). The window is on the page 9.4 s and 4.8 s after navigation. Seen in
every screenshot, for the Ladybird agent: the address bar's blue progress line stays under the
address after the page has loaded (3 s later and more); react.dev's 35 pictures fail in the page
(`net::ERR_FAILED`), though `curl -H Origin:` gets them with `access-control-allow-origin: *`. Each
failed request carries `If-Modified-Since` (Ladybird revalidating within the first visit), which is
no CORS-safelisted header, so the fetch is preflighted, and react.dev answers the `OPTIONS` with 204
and no `Access-Control-Allow-*` (curl). The broker passes the conditional headers on under the
default policy (`docs/http.md`).

**Fonts on the desktop, measured** (`build/ladybird-desktop-evidence/bin/fonts-probe.mjs`, a default
session): `ladybird` and `gtk-runtime` both install `/etc/fonts/fonts.conf`, the last one wins. Under
gtk-runtime's (ladybird installed first) Ladybird stops at once: `VERIFICATION FAILED:
m_default_fixed_width_font at LibWeb/Platform/FontPlugin.cpp:53` (status 126); under its own it
draws the page. In the desktop it is installed after gtk-runtime, so it works, and the desktop's
other programs lose gtk-runtime's `conf.d` include (urw-base35's PostScript names, Evince's) and
the Iosevka Term fallback. Asked of the package (integrator, 07:55): the three aliases in a file of
their own in `/etc/fonts/conf.d/`, and a `fonts.conf` the same as gtk-runtime's.

**First latency trial, on the page** (`demos/ladybird/test/ladybird-latency.mjs`, ladybird-browser with
the package of `d981e4157`, headless Chromium, 1280x800; desktop-latency's clock, the page's frame
sequence; median of nine where it says least): a key in the address bar 27 ms (least 16); an address
typed to the page's first frame 3 ms, whole at 186 ms; a link's click to a long page 385 ms; a wheel's
notch 64 ms down (least 41) and 80 ms up (least 64), whole in one or two frames; ten notches in a
second, 12 frames. Beside them on the desktop (x11-rice's table): a key in Ghostty 32-44 ms, in
Mousepad 14-18 ms. In that run the window kept drawing after each page load, 2.6 to 4.2 frames a
second for the whole 20 s the script waits. In Firefox (same package): a key in the bar 24 ms (least
12), an address typed 17 ms, whole at 194; a link to the long page 129 ms; a notch 51 ms down (least
19), 63 up; ten notches, 11 frames; and the long page again drew on for 20 s. **Located**
(`build/ladybird-desktop-evidence/bin/explore-anim.mjs`, each frame against the one before): the
address bar's progress pulse, a 190x2 strip under the address (y 35) moving a pixel or two right
each frame, about 5 frames a second, as long as watched, after a load of the 400-line page; after
the short page and danluu.com no frame came in 30 s. Ladybird's view of such a load does not end.
Passed to the Ladybird agent (integrator, 08:24).

## The desktop (`desktop` image)

- Merged `fix/desktop-terminals` (`42f4fceab`, main's desktop) into this branch (`607f3fd0c`): the
  recipes both sides repinned take main's text, then all are repinned; the runtime's image inputs
  are unchanged (`55126e0d`).
- The recipe: `INSTALL` of the ladybird package and `http@0`; `Ctrl+Alt+b` in `~/.icewm/keys`; the
  taskbar's `browser` after `terminal`; the menu's `Browser` second; `~/Desktop/browser.desktop`
  (named Browser, as the other launchers name what they are: it sorts first); the home page in
  `~/.config/Ladybird/Settings.json`; the terminal's greeting names the key; GTK 3's and 4's text
  cursors do not blink (`gtk-cursor-blink=false`, the Ladybird agent's measurement: GTK 4's fading
  blink drew 30 frames a second for 10 s after a key). README: the key table's rows for Ladybird
  and its own keys, the menu's items, the renderer.
- No window option reaches Ladybird: it has no `WM_CLASS` (GTK 4 names a window by
  `g_get_prgname()`, and Ladybird's front end never sets it: it calls `g_application_register`,
  not `g_application_run`), and IceWM loads options only for a window with a class
  (`wmclient.cc`); a `ladybird.geometry` did nothing. IceWM places its 1024x768 window where it
  likes. The test finds it by its taskbar button and maximizes it (Ctrl+Alt+F). Passed to the
  Ladybird agent (`g_set_prgname`), not needed here.
- The test (`desktop-browser.mjs`), after the second Ghostty (whose window it now sees go): Ctrl+Alt+B
  opens a window (a taskbar button comes), Ctrl+Alt+F maximizes it, slopshare.dev shows; a typed
  address and a link of the test's server, Alt+Left, Ctrl+=, Ctrl+0, Alt+Right and Ctrl+L; Ctrl+Alt+W
  closes it (its button goes); the taskbar's `browser`, the desktop's Browser (Ghostty minimized
  first: its window covers the launchers) and the menu's Browser each open it again at its home
  page; the shell reads that IceWM's Applications list has Ladybird's entry and that none runs at
  the end. The page's own HTTP policy now (it was no rule): Ladybird needs slopshare.dev and its
  redirect. The taskbar's buttons after `terminal` moved 61 pixels right (both desktop tests). The
  shell's colour step is 15 (it was 20: a thirteenth command made 260, no colour).
- Built in a normal slot (the staging step left out: every staged source was already at its pin,
  the two main changed copied from `integrate-018`): gtk3, gtk-runtime, poppler, evince, mousepad,
  pcmanfm, icewm and the rest; amy-gui and tzdata hard-linked from `integrate-018`. ghostty-gtk in
  the bigbuild slot from 08:41 (it waited behind the Ladybird agent's build), then ladybird-browser
  and the desktop. Two image builds in one tree cannot run at once: each builder's Chrome profile
  is `.cache/snapshot-browser-profile-N` by its index (so `DOLLY_BROWSER_PROFILE` does not choose
  it), its port follows the profile, and a build empties its profile before it starts. A second
  build failed at the port (EADDRINUSE), and once it had emptied the first's profile under its
  running Chrome; that build goes on (a profile only caches completed images).
- Merged port/ladybird `2515bdc29` (`b727f86a8`): dark, the desktop entry and icons, the redirect,
  safelisted headers only, the progress line, the fonts in `conf.d`. Its `ladybird` and
  `ladybird-js` snapshots are hard-linked from `work/ladybird` (same recipe text).
- **Passes in both browsers** (`f098945cd`): `desktop-browser.mjs` in Chromium (116.4 s) and Firefox
  (117.2 s); slopshare.dev 4.6 s and 3.3 s after Ctrl+Alt+B. The integrator's run on a hard-linked
  copy (`work/ladybird-serve`) passed both too.

## Input to frame, beside Ghostty and amy-gui (2026-11-25, 09:37 to 10:00, machine load about 5)

Headless, desktop-latency's clock (the page's frame sequence), median of nine, the least in
brackets; "whole" is the last frame of the answer's burst. Ghostty, Mousepad and amy-gui from
`desktop-latency.mjs`, Ladybird from `ladybird-latency.mjs` (on X: `DESKTOP=1`, its window
maximized; on the page: ladybird-browser, 1280x800), the package of `2515bdc29`, the same hour.

| | Chromium | Firefox |
|---|---|---|
| a key in Ghostty | 32 ms (21) | 30 ms (21) |
| a key in Mousepad | 15 ms (6) | 16 ms (12) |
| the pointer arriving on amy-gui's button | 15 ms (11), whole 40 | 17 ms (13), whole 41 |
| Ghostty's start, Ctrl+Alt+Enter | 157 ms, whole 1,101 | 143 ms, whole 868 |
| **Ladybird on X**: its start, Ctrl+Alt+B, to slopshare.dev drawn | 1,657 ms, whole 6,167 | 2,000 ms, whole 5,159 |
| a key in its address bar | 16 ms (13), 1 frame | 18 ms (13), 2 frames |
| an address typed, Enter to the page | 3 ms, whole 186 | 2 ms, whole 185 |
| the same page again | 10 ms, whole 159 | 0 ms, whole 192 |
| a link's click to a 400-line page (10:11, the click on the link) | 48 ms, whole 255 | 54 ms, whole 301 |
| a wheel's notch down, up | 39 ms (32), 43 ms (41), whole 64, 3 frames | 34 ms (30), 32 ms (30), whole 61 to 63, 3 frames |
| ten notches in a second | 30 frames | 32 frames |
| **Ladybird on the page**: its home page from the window's first frame | 759 ms | 260 ms |
| a key in its address bar | 16 ms (16), whole 448, 20 frames (the blink) | 14 ms (9), whole 446, 19 frames |
| an address typed | 29 ms, whole 189 | 21 ms, whole 200 |
| the same page again | 23 ms, whole 207 | 26 ms, whole 205 |
| a link's click to a 400-line page | 45 ms, whole 240 | 44 ms, whole 236 |
| a wheel's notch down, up | 32 ms (31), 48 ms (48), 1 frame | 39 ms (33), 38 ms (31), 1 frame |
| ten notches in a second | 10 frames | 10 frames |

- A key in Ladybird's bar on X answers as fast as one in Mousepad and faster than one in Ghostty
  (which shades on softpipe), in one frame: the desktop's `gtk-cursor-blink=false` holds (on the
  page, without it, GTK 4's blink drew 19 to 20 frames over 450 ms; the Ladybird agent makes the page
  backend answer FALSE). A page load settles within 200 ms of its first frame on both backends: no
  progress strip after it (the package's fix).
- The X rows' click and wheel were the script's mistake, not Ladybird's: its click on X missed the
  short page's link (the window is maximized there, the link at its top left), so the "long page"
  was the short one, which does not scroll, and no wheel drew a frame. The wheel does scroll
  Ladybird on X (`repro-zoom.mjs`: a notch moves the page three lines, in both browsers; Ghostty's
  scrollback moves too). Measured again with the click on the link: the rows from 10:11 in the table.
- A notch on X draws three frames over about 60 ms where the page's backend draws one; ten notches
  are 30 frames on X and 10 on the page. Not located: perhaps the X server's copy of the window
  reaching the page in pieces, as Ghostty's did before its update region (not measured).
- The page's first measurement of a link's click measured a second click (on the long page, which
  has none): fixed; the numbers above are the fixed script's. The wait for a first frame is 10 s
  now (the desktop's clock draws one a minute, which a 30 s wait caught).

## Found: Ctrl+= under a link's tooltip leaves Ladybird's page blank (for the Ladybird agent)

The integrator's run of `ladybird-app-browser.mjs` failed once in Firefox at Ctrl+=: the page stayed
blank for the whole 120 s the step waits, the link's tooltip up (the pointer was still where the
link had been clicked). Reproduced (`build/ladybird-desktop-evidence/bin/repro-zoom.mjs`, the
package of `2515bdc29`): the pointer on a link until GTK's tooltip shows, then Ctrl+=: the page
zooms (one frame), then within about 0.5 s the web view goes blank (the window's ground, the
tooltip gone) and stays so (watched 20 s) until a navigation repaints it. With the pointer off the
link, Ctrl+= zooms and stays. On the page: Chromium and Firefox, each time; on X: Chromium, and
not in one Firefox run. On X it does so without the tooltip too: in the 10:18 round the desktop
test's Ctrl+= (the pointer off the link) blanked the page in both browsers, where three earlier
runs had zoomed. Passed on (integrator, 10:08). The tests: a zoom key that leaves the page blank
prints "KNOWN FAILURE: Control+Equal left the page blank" and the test goes on (Alt+Right
repaints the page); a zoom that draws is asserted (Ctrl+= larger, Ctrl+0 back). The app test
rests the pointer on the link until its tooltip shows first, so its case is the same each run.
Both tests pass so in both browsers (10:18 to 10:24: the app test 28.5 s and 27.8 s, the desktop
116.5 s and 116.6 s, each printing the known failure).
Fixed in `port/ladybird` `af2ac72b2`: the app test zooms under the tooltip and the page stays drawn,
in both browsers (12:02 to 12:07, twice each, 31.7 to 33.2 s). Both tests assert the zoom plainly now.

## Startup, split (the integrator's question, 10:25 to 10:35)

From opening `/ladybird-browser/` to slopshare.dev drawn (`build/ladybird-desktop-evidence/bin/
startup-probe.mjs`: the page's Workers, the broker's fetches as the page sees them, the frame polled
every 50 ms): **Chromium 4.1 to 4.4 s** (four runs), **Firefox 4.5 s**. Chromium's timeline, one run:

| ms | |
|---|---|
| 0 | navigation |
| 836 | the image booted (the page ready) |
| 1,233 | a Worker: Ladybird's process |
| 1,442 to 2,009 | 30 Workers: its threads (GLib's, GTK's, the helpers', their IPC) |
| 3,252 | three more |
| 3,414 | the first request, `https://slopshare.dev/` (302) |
| 3,531 to 3,778 | `/v0.1.8/` twice (the broker follows the redirect, then LibWeb fetches it) |
| 4,026 to 4,127 | its icon and web font |
| 4,380 | drawn |

Firefox: booted at 1,554 ms, the first request at 3,722, drawn at 4,543.

The parts, measured apart in a default session with the package (`startup-split.mjs`: commands
timed from the page, round trip 25 to 35 ms; Chromium / Firefox; two sessions each, the machine at
load 5 to 13, so the ranges):

| | Chromium | Firefox |
|---|---|---|
| reading the program, 189 MB, from the kernel's files (`cat`) | 241 to 269 ms | 239 to 309 ms |
| its SHA-256, the supervisor's key (a page's `crypto.subtle`, `digest-time.mjs`) | 127 to 143 ms | 135 to 147 ms |
| **`ladybird --help` the first time in a session**: read, digest, compile, instantiate, main | **671 to 733 ms** | **1,665 to 1,917 ms** |
| the same, again (the session's compiled module) | 64 to 67 ms | 79 to 84 ms |
| **`--headless=text` of a one-line page, the first time** (after `--help`) | **1,766 to 2,188 ms** | 475 to 504 ms |
| the same, again: the helpers' threads, ICU, fontconfig, LibWeb | 340 to 481 ms | 434 to 603 ms |
| the same with fontconfig's cache removed | 370 to 481 ms | 483 to 629 ms |
| ICU's data, 32 MB, read (`cat`) | 83 ms | 78 ms |
| a window, warm, to the one-line page's last frame (GTK, libadwaita, LibWeb) | 525 to 1,109 ms | 845 to 869 ms |

- **Compilation is the largest part.** The supervisor keeps compiled modules for the session only
  (`page/process-supervisor.mjs`); nothing survives a page load: the browser's own cache of compiled
  Wasm is for modules compiled from a fetch, and a program comes from the kernel's files. Chrome
  compiles a function the first time it runs: with `--js-flags=--no-wasm-lazy-compilation` the
  first `--help` takes 3,104 ms and the first `--headless=text` 507 ms (from 1,766), so about 1.3
  to 1.7 s of the first run is V8 compiling the functions it meets. Firefox compiles the whole
  module at once (the first `--help`, 1.7 to 1.9 s) and then runs without that cost. Either way
  about 2 s of the 4.1 to 4.5 s.
- The page's boot: 0.8 s in Chromium, 1.55 s in Firefox (the 247 MB image restored; not split
  further here).
- Fontconfig: not a part. Its cache is 23 KB (eight files in `/tmp/fontconfig`); without it a start
  takes 0 to 50 ms more, within the noise. A cache made at the image's build would gain nothing
  measurable.
- ICU: its data is read in about 80 ms (if all of it is read; ICU maps the file).
- The helpers' threads: 30 Workers start over 0.57 s in Chromium's first run, among the first-run
  compilation; a warm start, threads and all, is 0.35 to 0.6 s.
- GTK and libadwaita: a warm window to its page drawn takes 0.1 to 0.6 s more than a warm
  `--headless=text` of the same page.
- The network: about 0.36 s from the first request to the document, of which the second fetch of
  the redirected document is 0.1 to 0.2 s; then 0.6 s to the page drawn (the icon and the web font
  asked 0.25 s after the document, and the last paint 0.25 s after they came).

Proposed (integrator, 10:28): (A) the browser's own cache of compiled Wasm, by compiling large
programs from a fetch, measured below; (B) a smaller program (Binaryen's `-O2`: 164 MB, -13%, out of
reach: 16 GB natively); (C) the redirected document fetched once, not twice (0.1 to 0.2 s; passed
to the Ladybird agent, 10:31).

**(A) measured, a scratch experiment: no gain worth a core change**
(`build/ladybird-desktop-evidence/bin/code-cache.mjs`, nothing of it in the repository: the page's
supervisor served changed by the test server, so a program of 16 MB and more is uploaded once as an
immutable file named by its digest, with the packs' cache headers, and compiled with
`WebAssembly.compileStreaming(fetch(URL))` in its holder Worker). One persistent profile, page loads
of the default image, each timed: `ladybird --help` cold, `--headless=text` of a one-line page the
first time. Load 3 ran 60 s of page loads after its measurement (91 to 109 loads, for V8's tier-up)
and 15 s quiet; load 4 measured after it. The baseline is the page as it is, two loads, same hour.

| | `--help` cold | first `--headless` | sum |
|---|---|---|---|
| Chromium, baseline (compile from the bytes) | 703, 734 ms | 1,997, 1,921 | 2.65 to 2.70 s |
| Chromium, streaming, loads 1 and 2 | 984, 1,008 | 2,157, 2,123 | 3.13 to 3.14 s |
| Chromium, streaming, load 4 (after the tier-up load) | 904 | 1,967 | 2.87 s |
| Firefox, baseline | 1,525, 1,534 | 328, 324 | 1.85 to 1.86 s |
| Firefox, streaming, loads 1, 2, 4 | 1,282, 1,289, 1,289 | 338, 320, 331 | 1.61 to 1.62 s |

- Chrome writes its cache (the profile's `Code Cache/wasm`: entries for this module growing from 25
  to 30 MB over loads 1 and 2, none during the tier-up load): only the code it has optimized, so the
  start's functions, run once, are compiled again each load. The cache wins 0.27 s against the
  streaming loads without it and loses 0.2 s against today's page: the 194 MB fetch costs more than
  the cache saves.
- Firefox keeps no compiled code across loads (loads 1, 2 and 4 alike), but its streaming compile is
  quicker than its compile from bytes (766 to 773 ms against about 1 s): 0.24 s a first start.
- So no core change for Chrome. For Firefox, 0.24 s of 4.5 s, at the cost of publishing each large
  program apart from its image: not proposed.

## The wheel's extra frames on X (the integrator's question, 10:39)

Each frame a notch draws, as the box of pixels it changed against the frame before
(`build/ladybird-desktop-evidence/bin/wheel-frames.mjs`, a 200-row striped page, Chromium):
- On the page: one frame, the whole page under the header bar ([0,46,1280,754]), 38 to 45 ms after
  the notch, three notches alike.
- On X (the desktop, the window maximized): two or three frames, each a band of the page across its
  width, top first, together the page once: [5,78,1590,328] at 55 ms then [5,406,1590,489] at 80 ms;
  [5,78,1590,41], [5,119,1590,82], [5,201,1590,694] at 53, 75 and 94 ms. Neither GTK's nor Ladybird's
  scroll animation (that would change the whole page each frame, by steps): the window's new pixels
  reach the X server in pieces, and Xsdl presents what has come each time it waits for more.
- The desktop starts Xsdl with `-dumbSched` (ten requests a client, then the server waits, and
  presents). Without it (an image built for the experiment, not kept) the server runs, and a notch
  is still two or three bands (53/75/94 ms; 48/83; 45/77). So the scheduler is not it either; the
  pieces come apart in time as GTK's cairo sends the 5 MB of a 1590x800 window over the socket.
- No setting of the desktop's removes them: GTK has no option for how it sends a window's pixels,
  and the X server's present is Xsdl's (`demos/x11/xsdl/sdl.c`), not the desktop's. The smallest
  change that would: Xsdl presenting a client's damage once its socket holds no more requests (it
  presents while a client is still sending), the X11 desktop's; or GTK telling frames apart with
  `_NET_WM_FRAME_DRAWN`, which Xsdl does not read. Cost now: a notch whole at 62 to 94 ms on X
  against 38 to 48 on the page.

## htmx.org: a memory burst and a trap (the integrator's question, 11:00 to 11:40)

Two separate faults, both in Chromium. Probes (scratch, not committed) in
`build/ladybird-desktop-evidence/bin/`: `htmx-memory.mjs` (a default session: the renderer's RSS and
mappings, Chrome's trace, V8 flags), `htmx-images.mjs` (the app image and the desktop),
`htmx-variants.sh` (htmx.org's page and parts of it served locally), `turbofan-overlap.py`.

**The burst.** The renderer's RSS sits at Ladybird's usual 2.4 to 2.9 GB, then gains 1.5 to 3 GB in
half a second and gives it back in the next half. Peaks: 4.1 GB in the `ladybird-browser` image
(htmx.org typed after the home page), 4.4 GB on the desktop's X window, 4.5 to 5.6 GB in a default
session that opens htmx.org as Ladybird starts, where the tab dies in the test slot's 6 GB cap in
most runs. Firefox has no burst: 2.9 GB in the app image, 3.4 GB on the desktop.
- What grows: not the kernel's files (the kernel's memory stays at 533 MB, `~/.cache/Ladybird` holds
  3.3 MB), and not Ladybird's heap or LibJS (its Wasm memory gains 0.33 GB over the load and keeps
  it). At the peak the renderer's `partition_alloc` mappings hold 1.87 GB more than 0.8 s before
  (`/proc/PID/smaps`): Chrome's own heap.
- Cause: V8 compiling five of Ladybird's functions with TurboFan at once, on five threads, 0.9 to 1.4 s
  each, the burst lasting as long. They are LibWeb's generated bindings initializers, run once for
  each JS realm: `WindowGlobalMixin::initialize` (410 kB of Wasm), `DocumentPrototype::initialize`
  (400 kB), `add_window_exposed_interfaces` (378 kB), `HTMLElementPrototype::initialize` (326 kB),
  `ElementPrototype::initialize` (256 kB). Ladybird decodes each SVG image as a document with a Window
  realm of its own (`SVGDecodedImageData::create` makes a Page and a top-level traversable), so a
  page with several SVG images runs them several times, which spends their tier-up budget. Names from
  the Ladybird agent's named build (`work/ladybird/build/ladybird-evidence/bn/Ladybird.wasm`), whose
  function indices are the package's for these.

| Chromium, htmx.org's images served locally | peak |
|---|---|
| its 44 images, or 13 of its SVGs | 4.4 to 5.6 GB; the 44 crash the tab 5 of 5 |
| the same with `--liftoff-only` (no TurboFan) | 2.6 to 3.1 GB, 5 of 5, app image and desktop among them |
| `--wasm-num-compilation-tasks=1` | 3.4 GB: the burst in steps of 0.3 to 0.6 GB, a compile each |
| `--no-wasm-inlining` | 4.5 GB, one crash in two |
| one SVG, or none | 2.8 GB; the five stay Liftoff code (`--trace-wasm-compilation-times`) |
| 7 SVGs | 4.4 GB; four of the five compiled by TurboFan |
| 18 raster images; 88 one-pixel PNGs | 2.7 GB; 2.6 GB |

- V8's count of those compiles' zones is 50 to 65 MB each, and at most 340 MB for all compiles at
  once; the RSS gains about 0.5 GB a compile, so most of it is memory that count leaves out.
- A page cannot set V8's flags. Proposed for the package (the Ladybird agent's, unmeasured): LibWeb's
  generated bindings compiled with `-Os`. Each property an initializer defines inlines a
  Utf16FlyString's destructor and a PropertyKey's construction with their VERIFY branches:
  `WindowGlobalMixin::initialize` holds 510 PropertyKey constructions, 1,144 inlined string
  destructors, 3,157 verification-failure calls and 7,884 branches. One line in
  `Meta/CMake/libweb_generators.cmake` beside its two `target_sources`,
  `set_source_files_properties(... PROPERTIES COMPILE_OPTIONS -Os)`. It works if the five shrink and
  `htmx-variants.sh imgonly svga full` peaks under about 3.5 GB in Chromium without a crash.

**The trap.** A page of 88 one-pixel PNGs traps Ladybird 5 of 5 times (`unreachable`); 44 do not, nor
did htmx.org's page in my runs. The chain:
1. The kernel holds 128 sockets (`DOLLY_SOCKET_LIMIT`, `host/sockets/kernel.c`), and RequestServer
   makes a socketpair for each request it serves. With dozens at once, `socketpair` fails: "Failed to
   create pipe: socketpair: Too many open files in system (errno=41)".
2. `Request::handle_fetch_state` has called `curl_easy_init` by then and returns before
   `curl_multi_add_handle`; the request ends in error.
3. Removing it runs `~Request`, which calls `curl_multi_remove_handle` and `VERIFY(result ==
   CURLM_OK)`. Dolly's libcurl (`host/http/libcurl.c`) answers CURLM_BAD_EASY_HANDLE for a handle in
   no multi, where libcurl answers CURLM_OK ("it is already removed so let's say it is fine!",
   `lib/multi.c`, 8.20.0). The VERIFY traps the process that holds all of Ladybird. Stack: `ak_trap`,
   `ak_verification_failed`, `RequestServer::Request::~Request()`, `HashTable::delete_bucket`,
   `ConnectionFromClient::request_complete`'s deferred call.
- Fix (core, the HTTP module's): `curl_multi_remove_handle` answering CURLM_OK for a handle in no
  multi, as libcurl does, with a check in `test/fixtures/libcurl-contract.c`. The requests past the
  socket limit then fail as network errors and Ladybird lives; whether 128 sockets suit a browser is
  a separate decision.

## Round with `port/ladybird` `5436ab30e` (12:00 to 13:10)

Merged `af2ac72b2` (`e4dd9d3f7`) and `5436ab30e` (`6e112b553`). The Ladybird agent's images are
hard-linked: gtk-build, libadwaita, gtk3, gtk-runtime, librsvg2.40, shared-mime-info,
adwaita-icon-theme-legacy, ladybird-deps, ladybird and ladybird-js, each built from this tree's
recipe. Built here: urw-base35-fonts, the desktop's 12 stale images, ghostty-gtk (bigbuild, 12:13 to
12:51), desktop and ladybird-browser.
- App test passes: Chromium 30.0 s, Firefox 31.4 s.
- Desktop test fails in both browsers at Ladybird's second start. The first start, the typed address,
  the link, the zoom and Ctrl+L pass.
- Cause, for the Ladybird agent: once the HTTP disk cache holds pages, a second start traps with
  "VERIFICATION FAILED: m_fd == -1 at Libraries/LibRequests/Request.cpp:76". That is
  `Request::set_request_fd`: a request gets `request_started` twice.
- With `~/.cache/Ladybird` removed first, the second start opens at slopshare.dev
  (`build/ladybird-desktop-evidence/bin/second-start.mjs`).

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9).
