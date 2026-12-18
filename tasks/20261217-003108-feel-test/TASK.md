# A test that guards the native feel by counts, not times

- STATUS: CLOSED
- PRIORITY: 642
- TAGS: cher,whitney,aretha,performance,tests

## State (17 December 2026, 09:40)

Not started. Step 7 of `work/fable-cher-plan/PLAN.md` (its last part); after `tasks/20261217-003103-cher-pace` and
`tasks/20261217-003104-cher-loop-calls`, whose results it keeps. Only `demos/cher/test/`.

## Why

The times (frame rate, pacing, input to photon) depend on the machine's load: under load 30 Chrome
gave its own page 29.5 frames a second. A test that asserts them would be flaky, and the owner's
rule is "There should be NO flaky tests in the suite." What the fixes establish, though, are
ratios that hold at any load, and a later change can break them silently: two frames drawn per
frame shown, pixels through the CPU again (a window that falls back to its frame file), lists that
grow past a batch. Those are counted, and counts do not flake.

## Steps

1. `demos/cher/test/feel-browser.mjs`, in the shape of `surface-browser.mjs` (the `system` image,
   the managers built from fixtures by `managers.mjs`, a real adapter: `webgpu: "window"`): cher
   with `layout full`, and imgui-whitney built as `demos/whitney/test/imgui-browser.mjs` builds
   it. If building both makes the test over ten minutes, run it on the cher image instead and say
   so in its head comment.
2. The drag: press on the ImGui window's title, 300 pointer moves through `page.mouse.move`, each
   after the page's next animation frame (so the test's speed follows the machine's), release.
3. Counted from the start to the end of the drag:
   - page frames: the animation frames the test itself steps through;
   - app frames: imgui-whitney's frame count. It prints one every 120 frames; the test needs the
     count at two moments. Prefer what exists: the app's last report at its end (the test ends
     the app after the drag and a second, shorter run without a drag gives the frames outside
     it). If that is too indirect, `main.cpp` prints its count when it is told SHOWN 0 (the test
     switches the workspace before and after): one line in the program, and it earns it;
   - cher's presents and bytes: `__dolly.gpu.stats` (`frames`, `packetBytes`, `readbackBytes`)
     on the page.
4. Asserted:
   - app frames at most page frames + 3; cher's presents at most page frames + 3 (one frame drawn
     and one composed per frame shown; the 3 covers the ends);
   - app frames at least 1 (the drag reached the app);
   - `readbackBytes` did not grow (no pixel came back from the GPU);
   - `packetBytes` per present at most 256 KiB (lists only: a window whose import failed uploads
     its rows, megabytes a frame);
   - the app's window has a surface: cher's line for it in `/dev/win/wm`'s state (read
     `/dev/win/ID/ctl` from the session) names a handle that is not 0.
5. No time is asserted, no sleep is used as a wait, nothing is retried. The test waits on the
   page's animation frames, the app's lines and gpu@0's counters.

## Verify

- 10 of 10 alone in Firefox and in Chrome on the hardware adapter, quiet machine; then 10 of 10
  in each with the machine loaded (a build running): the counts must hold there too, which is the
  claim of this task.
- It fails when it should: with `demos/cher/pace.mojo` put back to its state at 6bcaa1f17 (the
  double frame), and with the app's surface line removed from `demos/whitney/whitney/window.mojo`
  `show` (rows through the file); each tried once, by hand, and written here.

## Done when

The test is in cher's demo tests, passes 10 of 10 in both browsers quiet and loaded, has been seen
to fail for the two regressions above, and the counts of one run are in this task.

## Closed (18 December 2026, 18:59)

Not done: no suite test guards the feel; the harness (demos/cher/test/feel-measure.mjs) measures it, and a test by counts waits until SHOW_NEWEST has settled what the counts should be.
