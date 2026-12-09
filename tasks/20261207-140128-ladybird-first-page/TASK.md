# Ladybird: a fresh browser's first page (the HTML Standard's bookmark) shows only after a refresh

- STATUS: CLOSED
- PRIORITY: 240
- TAGS: ladybird,0.1.11

The owner, 7 December 2026, round 10 of 0.1.10 on 9076 (ladybird-browser): from a fresh browser, the HTML
Standard's bookmark leaves the view unchanged until a refresh.

- ladybird-app-browser.mjs does this very first action and passes, but waits up to 60 s and does not time
  it, so a view held for ~30 s (the frame asked for when a render-blocked document's 30 s run out,
  ladybird-dolly.patch, tasks/20261125-043819-ladybird-stable, 26 November) would pass.
- Not a stylesheet that never comes: the page's four stylesheets (resources.whatwg.org's three,
  html.spec.whatwg.org/styles.css) answer 200 with Access-Control-Allow-Origin * in about 1 s from here.
- First: time the step in the test (print it, then require ~10 s), on the owner's setup (Chrome, the
  window size of the owner's screen), and read in Ladybird's log what holds the first paint.

Done when the standard shows within a few seconds of the click in both browsers, in the test too.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 7 December. Ladybird ships as it is in v0.1.10.
