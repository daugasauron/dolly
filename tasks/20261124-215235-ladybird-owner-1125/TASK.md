# Ladybird, the owner's first try: nothing works; slopshare.dev must open; dark theme by default

- STATUS: CLOSED
- PRIORITY: 230
- TAGS: bug,ladybird,owner,0.1.9

The owner (2026-11-25, morning), after trying `amy install ladybird` and the window on 9065
(`work/ladybird`, `port/ladybird` `d981e4157`): "Thats a good start, but nothing works. It should be
able to open slopshare.dev for example. Also I want the default theme to be dark theme."

Given to the Ladybird agent; its task (`20261123-224919-ladybird`, on `port/ladybird`) carries the work.

## Done when

On a served page, in Chromium and Firefox, as the owner does it: `amy install ladybird`, then
`ladybird https://slopshare.dev` (no path) opens the site in its window on the page, and a
click on a link and typing a URL work. The browser's interface is dark by default. A browser
test does each of these steps.

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9): Ladybird opens slopshare.dev, links and a typed URL work, dark by default (`ladybird-dolly.patch`); `demos/ladybird/test/ladybird-app-browser.mjs` passed in the round, both browsers.
