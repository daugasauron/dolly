# The test suite made small and fast; GPU tests first

- STATUS: OPEN
- PRIORITY: 100
- TAGS: tests,owner,0.1.12

The owner, 22 December 2026: "launch subagents that go through each time consuming test in detail
and rethinks how to make those tests faster, or if we can just remove them completely. I feel like
the GPU tests are the things that slows down things the most. Use up to 6 subagents to reconcile the
test suite. Go through each test individually to check if it still deserves to be there."

Before (0.1.11's round 21g): suites 169 files, 206 min of test time, 45 min wall; gpu 49 files, 142
min, 55 min wall on three displays. desktop-xonotic alone 28 min; the desktop's GPU files 55.

Six agents (desktop, games, cher, core, apps, languages) on branch tests/lean (work/lean-tests), the
brief and each area's table of verdicts in work/test-audit/. They edit while 0.1.11's final round
runs, and run the changed tests after it: 0.1.11 keeps the suite it was tested with.
Done when: every file has a verdict, the changed tests pass 10 times alone, and one round's suites
and gpu stages have run on the new suite with their times recorded here.

22 December, 09:10: all six areas judged and edited, committed on tests/lean; one table per area beside
this file. Expected test time, seconds before to after: desktop 5066 to 1300, games 2968 to 1205, cher
3625 to 950, apps 3309 to 1285, core 3447 to 2230, languages 2644 to 750; the GPU stage 142 min to
about 32. 493 Node tests pass; no browser test has run yet. Overruled: three policy checks stay in
both browsers, the planner's undo and doors stay proved.

12:18: first headless runs of the 115 changed files (two at a time): 105 passed at once, 4300 s of test
time in all. Not passed: rust and interview (inputs the tree lacked), cher-touch, sdl-cher and
ladybird-app (the rewritten tests' faults, fixed), slopyard-world, 0ad-multiplayer, hostile-kernel
("no process was attacked": the grouping lost an attack), npm, touch. Back with their agents, who then
run their GPU files and each changed file ten times.
