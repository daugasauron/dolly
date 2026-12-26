# Chrome refuses a new program its memory, once in a while, and Dolly does not ask again

- STATUS: CLOSED
- PRIORITY: 90
- TAGS: test,release,0.1.12

- 23 December, suites stage of `swarm/next-0.1.12-full` (cc4b912a1): `test/process-browser.mjs` in Chromium (the program that checks
  inherited signals ended with 1, its message scrolled away) and `cher-touch-browser.mjs` in Firefox (a swipe right left 3 tiles, not 4).
  Both passed at `swarm/release-0.1.12-keys` (16964ae20) with the same code.
- Suspected, not shown: 80 children started at once under load, a start being refused after 5 s; the page's late "No GPU" note taking the
  swipe. Swarm agent 05 probes both, idle and under load, and counts process slots to rule out a leak.
- Touch, shown at will: with the page's "No GPU" note left visible, the swipe starts on its link and never reaches cher; same error as in the
  release run. The test hides the note only if it is already there. That it came late in the failed run is expected, not shown yet. The fix
  waits for the note itself.
- 15:39, that cause is open again: with the note held back 3 seconds the unchanged test passed once in each browser. The visible note does
  give the same error, but how it came to be visible in the failed run is not shown. Tried next: 1, 3 and 5 seconds late, with and without
  the fix. The fix is not committed before the late note brings the failure about.
- Touch, shown by a run: with the note 1 second late the unchanged test fails in Firefox with the release run's error; the note came 1 second
  before the swipe and the finger landed on its link. At 3 and 5 seconds the swipe is over before the note comes, so it passes. In Chromium
  the finger lands beside the link. A fault of the test. The fix (wait for the note, then hide it) is being run with the same delays.
- Signals: 232 runs without a failure, 132 of them beside the same three tests as in the failed run.
- Signals, earlier: no failure in 64 rounds (idle, beside 16 busy processes, after the test's earlier steps). No slot is lost (53 free before and after)
  and 80 children take at most 0.68 s, so neither a leak nor the 5 s limit explains it. Next: beside the same tests as in the failed run,
  with the program's message kept.
- Signals, the cause (16:53): beside a load the whole test failed 2 of 10 in Chromium, its message now kept:
  `process 590 was refused: WebAssembly.Memory(): could not allocate memory`. Not signals: the step starts 80 programs at once, and Chrome,
  still holding the memories of ended ones, refuses a new one. A shared memory is asked for again for 5 seconds (`reservedMemory` in
  `page/process-worker.mjs`); the unshared memory of a program without threads, since eb90d776f, is asked for once. The program then does not
  start. A fault of the product, in 0.1.11 too: anything that starts many small programs quickly in Chrome can meet it.
- Fix: the same patience for both. Page side only; no image rebuilds. Release commit 0023d602e is withdrawn, the six stages wait for it.
- Fixed on `swarm/process-memory-patience` (762494fb9), read by the coordinator: one function asks for both kinds. `test/process-room-browser.mjs`
  fills Chrome's room: the old code refuses after 20 to 40 ms; the new one runs when room comes after 1 s, and refuses with one clear line
  after 5.2 s when none comes. Chrome holds 62 memories of 64-bit programs a page. Repeats beside a load are running.
- Done when each cause is shown by a run, the fix passes ten times per browser idle and beside a load, and both versions have it.

Closed, 27 December 2026. In the release: 762494fb9.
