# A browser test asked to run in Firefox may run in Chromium and say nothing

- STATUS: OPEN
- PRIORITY: 60
- TAGS: tests,0.1.12

- `demoTest` in `demos/browser.mjs` starts Chromium unless the test itself passes `browser`. 94 of the 199 `*-browser.mjs` files
  neither read an argument nor name Firefox. Swarm agent 01 counted twenty "Firefox" runs of adele's and enya's tests that were
  Chromium's.
- The swarm's other logs named for Firefox do say that Firefox passed (checked 23 December, 02:05, by file name).
- Done when: a test asked for a browser it does not run in fails, and it is written down which of the 94 are Chromium's alone
  for a reason; the others run in both.
- 23 December, 12:30: `swarm/tests-browser-asked` (c5efd84ed) is ready: a demo test runs in the browser asked for or fails and says why, and
  a mistyped name is refused. 11 tests ten times in both browsers, the others once; host tests 540 of 540. Not run after the change: the
  interview persona's test, and deep-hedger in Chrome. The company tests and graphics tests with their own launch code are not covered.
- When it is merged with `swarm/next-0.1.12-keys`, take `browser: process.env.DOLLY_BROWSER ?? "chromium"` out of the adele and enya tests.
