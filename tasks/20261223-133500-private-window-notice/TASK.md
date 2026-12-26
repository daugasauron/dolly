# The private-window notice decides by 2 KB, and the theme test did not know it

- STATUS: CLOSED
- PRIORITY: 90
- TAGS: snapshot,release,0.1.12

- 0.1.12 says after a save in a private Chrome window that the window forgets it (`forgets()` in `host/snapshot/ui.mjs`), in place of
  "Saved NAME locally". `test/theme-browser.mjs` waits for the old words, and Playwright's Chrome is a private window, so the suites stage
  of the release run failed on 23 December, 12:59. The save itself was made (38 MB). Firefox gives no sign and passes.
- The rule compares Chrome's estimate with the save's size. In a private window Chrome counted 5.3 MB for a 38 MB save; in an ordinary one the
  first save of a fresh profile exceeded the size by only about 2 KB. 20 ordinary saves gave no false notice; 150 MB ones are being tried.
- Decided: compare with half the size, so that an estimate a little behind cannot tell someone wrongly that their work is lost.
- What failed earlier: the candidate was tested by the tests of what it changed, chosen by hand, and this core test was not among them.
  The whole suites stage has to run before a candidate is recommended.
- Done when both sides are proven on the final commit, the suites stage passes there, and `swarm/next-0.1.12-full` has the same commit.

Closed, 27 December 2026. In the release: `host/snapshot/ui.mjs` compares with half the size.
