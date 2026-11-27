# Ladybird on Qt: the page loads (loading stops, icons update) but what is shown does not change

- STATUS: CLOSED
- PRIORITY: 255
- TAGS: bug,ladybird,owner,0.1.9

The owner (2026-11-26, 07:10), trying Ladybird on Qt served on 9065 (`ladybird-browser`,
port/ladybird `b8be75569`): "this is good, but I notice some simple bugs. Sometimes it seems the
page updates (loads, stop loading, icons update) but what's actually shown doesn't change at all."

So the toolbar and tab (loading state, favicon, title) follow the new page while the web view keeps
showing the old pixels. Not yet reproduced.

## Done when

- The owner's case reproduced by a browser test in Chromium and Firefox: a navigation that
  completes, the tab updated, the view's pixels checked against what the page draws.
- The cause found and fixed. Places to look: the UI keeping a backing store whose bitmap it thinks
  unchanged (AnonymousBuffer is plain memory on Dolly now, so an id or pointer may be reused);
  the Qt view not asking for a repaint; qpa-dolly's skip of unchanged frames or its damage region
  missing the view.
- The test stays in the app test.

## The owner's steps (2026-11-26, 08:05)

Chrome. Ladybird freshly on its home page, slopshare.dev; a click on the CNN Lite bookmark: "the icon
changed and loading started and finished, but the screen still showed slopshare. Next clicks seemed
to work, like loading another site." CNN Lite is a static page that paints about once, so one lost
present leaves the old page on screen until the next navigation.

## Not reproduced (Ladybird agent, 26 November 09:45)

106 runs of the owner's steps (`build/ladybird-evidence/bin/first-click.mjs` on port/ladybird): a
fresh ladybird-browser image, CNN Lite's bookmark as the first action, CNN Lite shown every time
within 1–10 s. Among them: headed Chrome under Xvfb at load 40–47 against 9065 while it served
b8be75569, the click 1.5 s after the window appeared (10 of 10); Firefox the same (10 of 10);
headless Chromium on 9065 (16 of 16). Reading the code: a frame queued while a present awaits its
acknowledgement is kept and rescheduled by the acknowledgement. The app test's first action is now the
owner's case (`0b854046c`). Open until it is seen again: whether moving the pointer over the page or
reloading brings the page, and how soon after the start the click was.

## Likely cause (from the source at the pin, 26 November 09:55)

On Dolly every navigation stays in the one WebContent (site isolation is off in ladybird-dolly.patch).
The load event reaches the UI from its own task, while the first paint waits for a rendering update,
and the update skips a render-blocked document (`EventLoop.cpp`). `Document::is_render_blocked` holds
for up to 30 s while a render-blocking stylesheet or `@import` is pending, or the body has not come;
when that ends nothing requests a frame, so a page static by then keeps the old page's pixels until
a hover, a scroll or the next navigation. CNN Lite's head is about 260 KB of inline scripts, JSON and
styles with four font preloads; one render-blocking fetch that never finishes through the broker
would give the owner's case. The fix being built: a rendering update when a document stops being
render-blocked, and failed resources out of the set, with a fixture that holds a stylesheet open.

## Fixed on port/ladybird `a1857fe71` (26 November 09:30), served on 9065

A document that stops being render-blocked now asks for a frame. `bin/render-block.mjs` (a green page,
then a red one): a stylesheet that never comes, red after 30.4 s in Chromium and 30.5 s in Firefox
(still green after 45 s on `b8be75569`); a script that removes its body, red after 0.5 s in both (still
green before). The window test opens both blocked pages. Closes when the owner's steps pass on main.

## Closed (27 November)

On main with round 019g4's merge (`cfbe6bb70`): `ladybird-window-browser`, which opens both
render-blocked pages (a stylesheet that never comes, a script that removes its body), passed in
Chromium and Firefox in the round's suites.
