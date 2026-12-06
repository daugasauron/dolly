# desktop-xonotic-browser fails now and then in fullscreen frame sampling, in either browser

- STATUS: OPEN
- PRIORITY: 90
- TAGS: test,gpu

Round 10 of 0.1.10 (7 December 2026), on :148: passed in the first gpu stage; then failed in Firefox
twice ("Xonotic: no focused window" after replay-fullscreen sampled 0 or few frames, 0.0 fps at the end
of replay-window); run alone at 06:00, Firefox passed and Chromium failed "match-fullscreen: its frames
show the world, not a flat surface" (frames read "shown"). The game played and replayed each time.
The changes between the passing and failing runs touched libdolly-upload only (2b8c33bf2).

Done when the test's fullscreen sampling waits for frames the game drew, and five runs pass in both
browsers on :148.
