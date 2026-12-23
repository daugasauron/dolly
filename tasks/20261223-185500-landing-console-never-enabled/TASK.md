# The landing's GPU test: the console was never enabled, once

- STATUS: OPEN
- PRIORITY: 90
- TAGS: 0.1.12,tests,landing

- 0.1.12's final run (762494fb9, 23 December, graphics card stage): `demos/landing/test/landing-gpu-browser.mjs` failed in Chromium on the
  desktop's page, "the console was never enabled" (`landing.mjs:134`). Three times `nena enable console` was typed into the Terminal tile and
  the page never got its console. Firefox passed on both pages. It had passed in the runs before, also on 16964ae20.
- Cause unknown. Not known either whether a visitor's keys could be lost in the Terminal, or only the test's.
- The stages before it (seed, images, compiler, lint, suites) passed on this commit, and so did the repeats of the memory fix: 30 of 30
  beside a load, 20 of 20 in Chromium beside hostile-kernel and image (npm did not run there: that tree lacked playwright-core).
- Done when the cause is known and mended, the test passes ten times in both browsers, and the final run passes whole.
