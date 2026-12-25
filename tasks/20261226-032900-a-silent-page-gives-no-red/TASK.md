# A test whose page falls silent says nothing until somebody ends it

- STATUS: OPEN
- PRIORITY: 60
- TAGS: test,next-core

## State

Found while the demos of the next version were made, on or after 24 December 2026.

## The finding

- STATUS: OPEN
- PRIORITY: 60
- TAGS: test,next-core

R1, 26 December 2026. `demos/landing/test/front-browser.mjs` in WebKit, R4's run of 03:19: the window after dominoes was not ready
in 180 s, `frame.waitForFunction` gave up, and nothing was printed for over a minute more, until R4 ended the browser.

**Cause.** `browserTest` (`test/browser.mjs:400`, at round/unlock e5dcc5568) asks the page for its terminal's text after a failure,
with `page.evaluate`, which has no limit. A page whose main thread stands never answers, so the failure already caught is never thrown.
Only the test's own `timeout` would end it: `deadline` still runs, but `expired` is read before the question, so its error
does not tell of the first one. For `front-browser` that is 30 minutes.

**To do.** The question gets a limit of a few seconds; without an answer the red says "the page does not answer" beside its reason.
No retry, no longer limit for anything else. For round/next-core: `test/` changes make the tests run anew.

**Done when** a silent page gives a red with its reason within the test's own limit: shown with a page that runs `for (;;);` after its
load, in Chrome and WebKit.
