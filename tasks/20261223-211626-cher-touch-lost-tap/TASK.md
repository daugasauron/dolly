# cher-touch: a finger's tap beside the bar's 2 brought no workspace, once in twenty runs

- STATUS: DONE
- PRIORITY: 200
- TAGS: cher,test,0.1.12

- `cher-touch-browser.mjs` on `swarm/cher-keys-scale` (22be7a0ab), Chromium run 6 of 10; Firefox 10 of 10.
- Suspected, not shown: the test waits for the 2 by counting pixels that are not the bar's dark grey, and window one's red counts as well, so it
  can tap before the bar is there. 0.1.12's test (fb4f93912) waits the same way. Otherwise a tap is really lost, in cher or its bar.
- Shown to be the test: with the bar started a second late the old wait loses the tap in Chromium and Firefox, the new one (the number's grey and
  the bar's dark together) does not. edf841846, 10 of 10 in each browser on 0.1.12's commit. 33 clocked runs with the old wait in Chromium: 29 with
  the 2 drawn first, all answered; 4 with the finger first, one of them lost, 211 ms before the 2.
- Held 0.1.12's final run. Done when the cause is shown, and the test passes ten runs in each browser, also with the bar started late.
