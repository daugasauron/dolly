# The landing's GPU test: the console was never enabled, once

- STATUS: CLOSED
- PRIORITY: 90
- TAGS: 0.1.12,tests,landing

- 0.1.12's final run (762494fb9, 23 December, graphics card stage): `demos/landing/test/landing-gpu-browser.mjs` failed in Chromium on the
  desktop's page, "the console was never enabled" (`landing.mjs:134`). Three times `nena enable console` was typed into the Terminal tile and
  the page never got its console. Firefox passed on both pages. It had passed in the runs before, also on 16964ae20.
- Seen again in round 10 of a hunt, alone on the card, with a screenshot (agent 01, `swarm/landing-console`): the first Enter opened no
  Terminal, and the line stands in home's search field. So the console was never asked for. The test's check "the terminal is shown" passes
  when home's tab is not lit yet, 10 ms after the Enter.
- Cause: a window opens without a title and says it in a second call; cher gave it the keyboard at once and took it back from the bar only
  when it saw the title "bar". A key pressed in between goes to the bar, which ignores it. Seen in cher's state with a bar held back on
  purpose; the natural failure itself was not caught in that state. About 1 in 35 with the old test. In 183 good starts home was visible
  before its tab was lit in 6, for 33 ms at most. A second Enter worked in all 12 lost rounds where it was pressed.
- Fix on `swarm/landing-console` (5171b2746, read by the coordinator): a window gets the keyboard with its first line. Its test holds the
  bar back and fails on the old images in both browsers. The old test's check is corrected apart (df03d8487). Nine images, about 3.4
  minutes: cher-build, cher-phone, cher-session, cher, cher-cpu, terminal, workspace-session, workspace, landing. Its runs are going.
- No program opens a window without a line about it; a window whose size came with its opening now counts too (86ef75c73).
- Passed on 36fb2c839 (agent 01): the first-key test and `landing-gpu` 10 of 10 in each browser; cher, cher-touch, cher-gpu, the terminal,
  the workspace, its session and the landing once in each. In both 0.1.12 branches. Left: a final run that passes whole.
- The stages before it (seed, images, compiler, lint, suites) passed on this commit, and so did the repeats of the memory fix: 30 of 30
  beside a load, 20 of 20 in Chromium beside hostile-kernel and image (npm did not run there: that tree lacked playwright-core).
- Done when the cause is known and mended, the test passes ten times in both browsers, and the final run passes whole.

Closed, 27 December 2026. In the release: `swarm/landing-console`.
