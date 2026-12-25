# A browser test that gives up should leave its picture and the page's text

- STATUS: OPEN
- PRIORITY: 120
- TAGS: test, 0.1.13

**State (26 December 2026):** nothing done.

`demos/godot/test/godot-gpu-browser.mjs` went red in Firefox in 0.1.12's pass (26 December, 07:21): the page was not
ready in 300 s (its line 164). It left only the timeout: neither the start's text nor a picture. So nobody could say
whether the start was slow or stood still, and it took a second run to look. `test/npm-browser.mjs` was the same an hour
earlier (`shows`, its line 706). `0ad-graphics-browser.mjs`, which starts its page through `demos/browser.mjs`, left both
that morning, and its red was read in a minute.

A start that is slow and one that stands still are told apart by: the start's last lines and the seconds since they
changed, whether `navigator.storage.getDirectory()` answers, the locks held and pending, and the files in `dolly-packs`.
`work/swarm/scratch-R4/page-hook.mjs` prints these every 15 s without changing a test.

**Done when** a test that opens its page by itself (`browser.newPage`, `page.goto`) leaves the picture and the start's
text when it fails, as those of `demos/browser.mjs` do, by using that helper rather than by code of its own.
