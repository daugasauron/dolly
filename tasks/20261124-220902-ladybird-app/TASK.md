# Ladybird running smoothly: its own application image, on X11 too, and a default application next to Ghostty on the desktop

- STATUS: OPEN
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

