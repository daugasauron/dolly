# Ladybird on Qt: the page loads (loading stops, icons update) but what is shown does not change

- STATUS: OPEN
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
