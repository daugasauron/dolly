# Voxel Flyover: climbing straight up, the view still looks down and around freely

- STATUS: OPEN
- PRIORITY: 240
- TAGS: flyover,godot,0.1.11

## State (10 December 2026)

Done on feature/flyover-look (from 92d244444, built in work/lane-b2) but for the end of the
ten-run series of the two changed tests (below), which goes on in user unit laneb-flyover-ten on
:148 under work/gpu.lock, slowed by the local-models measurements that hold the lock for up to
half an hour each: 29 of 40 runs passed and none failed by 11:13. Close once
work/evidence-2026-12-10/flyover-climb-look/ten/summary.log has 40 passes, 10 per test and browser.

The owner, 9 December: "When going like straight up the camera angle is limiting, I want to
be able to go up and look around more it feels a bit strange at the moment, basically I want to be
able to go straight up, but still look down, and look around more while doing it. Small nitpick
but I want the change."

## Decided and changed (10 December, demos/godot/voxel-flyover/main.gd)

- The flyer's pitch goes to straight up and down (`STEEPEST` = PI / 2); its two clamps that only
  repeated asin's range are gone (`chase`, `cross_bodies`).
- The look keeps its frame: around the world's up, then over or under the flyer; what changes is
  its vertical limit. Before, the look's own part was held to 1.2 either side of the flyer's
  heading and the view to 1.5 of level, so climbing at 86 degrees it could not come under the
  heading. Now the view alone is held, to `STEEPEST_VIEW` (1.5, 86 degrees) of level, the dip
  from high up included (`view_pitch`, set in `follow`, read by `turn_view`): climbing straight
  up, the mouse or a finger turns it from the nose through level to 86 degrees down, the ground
  under the flyer, and round it. It never reaches the vertical, so it never turns over the top
  (no flip); a turn round the world's up while looking near straight down spins the ground under
  the view, as a head turned while looking down does. Holding the view, not the look, also stops
  the view from passing straight down from high up (before: 1.2 of look plus a dip of up to 1.3).
- Level flight: the default view, the mouse's 0.0035 radians a pixel and the spring back on
  letting go are as they were; the look's range over and under the flyer is 86 degrees where it
  was 69. The tour has no look (the view springs to the heading, which stays within the range at
  every height) and flies as before.

## Measured (work/evidence-2026-12-10/flyover-climb-look/)

- godot-flyover-browser.mjs: Enter, the board taken, the view 60 degrees for 300 pixels and the
  heading kept (as before); then W held: pitch 90 (both browsers), and the mouse down the page
  and across it (Firefox moves a test's mouse only within the page): view 175 degrees under the
  nose (85 below level) and 321 degrees round, in both browsers (try2/). With Chrome's mouse
  beyond the page (try/, before the test kept it within): 444 degrees round. The autopilot's
  chain, moon voyage and tour pass as before.
- godot-flyover-touch-browser.mjs: a third flight on a phone held sideways, the stick all the
  way up: pitch 90, one finger's drag down and across: 175 degrees under the nose and 369 round
  in both browsers, and the other flights as before (sideways: view 86,
  turned 108, zoom 0.45; upright: the ring gives the board back).
- A second finger's going up ended the thumb's touch too under Chrome's touch events (the first
  try: three drags, the stick let go), so the test drags once.
- A full turn by the mouse: a test's mouse in Firefox stops at the page's edge (Playwright
  refuses a move outside it), so the mouse test turns 321 degrees across the page; a person's
  mouse, captured, has no edge, as Chrome's 444 showed, and the finger turns the full 369.
- The ten-run series (ten/, runs.sh with GPU=1): by 11:13, godot-flyover-browser 8 of 8
  (Chromium) and 7 of 7 (Firefox), godot-flyover-touch-browser 7 of 7 and 7 of 7, every run at
  pitch 90 and 175 degrees under the nose, the mouse 321 round, the finger 369. Their seconds
  hold the lock's waits (66 to 1,882).
- npm run test:source: 484 of 484.

## Done when

- The flyer climbs straight up (90 degrees), and meanwhile the mouse and a finger turn the view down
  to the ground under it and a full turn around, smoothly through the vertical, in both browsers.
- Level flight and the tour feel as before; the flyover tests (godot-flyover, its touch test) pass,
  10 of 10 alone per browser for any changed test.
