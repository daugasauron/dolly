# The two tests of the personas are skipped in the release rounds whose logs were read, and the round says passed

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: audit,test,release,npm

## State
Found by reading, 24 December 2026, at main e9130c6ac (the code is 069e5a4c0's). Not run. Nothing is changed. `scripts/round.sh` and `demos/run-browser-tests.mjs` of round/0.1.12 name neither personas nor their build.

## The finding
`demos/personas/interview/test/interview-browser.mjs:27` and `demos/personas/workspace/test/corp-workspace-browser.mjs:31-33` end with status 77 ("skipped") when the
persona's site is not built, which takes `npm install` and `npm run build` in the persona's folder. No script does that: `scripts/round.sh` does not name them.

Seen in the logs, not only read: `work/night-1201/build/round/suites.log:4185,4189,4190` holds the three skips, and line 4342 "111 passed, 26 skipped, 0 failed". The
other skips there are tests that need a GPU window, which the round's next stage runs ("22 passed, 0 skipped", `gpu.log:274`). These have no next stage. An older round's log
(`suites-11g.log:3952`) has the same. The site was not built in that tree when this was read.

What a round leaves untested: the interview sandbox and the company workspace on cher, both as a user gets them (npm packages, a site of
their own, the relay and policy). They may well pass; nobody is told that they did not run. The other personas have no test.

## Ways to reconcile
1. Recommended: the suites stage builds the two sites first, from the round's own packages as `test/npm-browser.mjs` installs them, without the registry. And the stage
   fails when a test is skipped that no other stage runs: the skip list with its reasons is already in `demos/run-browser-tests.mjs` (`display`). No image is rebuilt.
2. Only the second half: a skip nobody covers fails the round, and the owner of the persona decides.
3. The tests leave the suite and become a step of the release list. Weaker: it depends on a person.

## Done when
A round's log shows both tests passed in Chromium and Firefox, and a round with an uncovered skip does not pass.

Closed, 27 December 2026. Nothing to do: both personas left with the demos the owner dropped (25 December).
