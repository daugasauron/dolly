# cher-touch: a finger's tap beside the bar's 2 brought no workspace, once in twenty runs

- STATUS: OPEN
- PRIORITY: 200
- TAGS: cher,test,0.1.12

- `cher-touch-browser.mjs` on `swarm/cher-keys-scale` (22be7a0ab), Chromium run 6 of 10; Firefox 10 of 10.
- Suspected, not shown: the test waits for the 2 by counting pixels that are not the bar's dark grey, and window one's red counts as well, so it
  can tap before the bar is there. 0.1.12's test (fb4f93912) waits the same way. Otherwise a tap is really lost, in cher or its bar.
- Holds 0.1.12's final run. Done when the cause is shown, and the test passes ten runs in each browser, also with the bar started late.
