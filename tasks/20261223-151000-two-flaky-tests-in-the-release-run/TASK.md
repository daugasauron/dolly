# Two browser tests fail in one release run and pass in the other

- STATUS: OPEN
- PRIORITY: 90
- TAGS: test,release,0.1.12

- 23 December, suites stage of `swarm/next-0.1.12-full` (cc4b912a1): `test/process-browser.mjs` in Chromium (the program that checks
  inherited signals ended with 1, its message scrolled away) and `cher-touch-browser.mjs` in Firefox (a swipe right left 3 tiles, not 4).
  Both passed at `swarm/release-0.1.12-keys` (16964ae20) with the same code.
- Suspected, not shown: 80 children started at once under load, a start being refused after 5 s; the page's late "No GPU" note taking the
  swipe. Swarm agent 05 probes both, idle and under load, and counts process slots to rule out a leak.
- Done when each cause is shown by a run, the fix passes ten times per browser idle and beside a load, and both versions have it.
