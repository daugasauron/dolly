# cher's pacing: one frame drawn and one composed for each frame the page shows

- STATUS: CLOSED
- PRIORITY: 646
- TAGS: cher,performance

## State (17 December 2026, 09:40)

Not started. Step 7 of `work/fable-cher-plan/PLAN.md` (after Ladybird runs; before step 6 if the harness shows two frames a refresh). Gate: `tasks/20261217-003102-feel-baseline`
finds more than 1.2 app frames or cher presents per page frame during a drag; if it finds 1.0,
close this as moot. Only `demos/cher`; rebuilds the cher image.

## Why

Predicted from `demos/cher/pace.mojo` and the loop in `demos/cher/cher.mojo`, at 6bcaa1f17:

1. Nothing is on its way. cher presents frame A; `Pace.presented` returns True and the windows are
   told FRAME at once.
2. The app draws its next frame within milliseconds and names its damage. cher is not "owed"
   (`owes()` is False until a second present), so it composes and presents frame B in the same
   refresh interval; now `owed` is set.
3. The page shows the newer, B. A was drawn, composed and submitted for nothing.
4. cher waits for the page (`ready`), tells FRAME, and the pair repeats.

So each refresh costs two ImGui frames, two compositions and two submissions, both from input
sampled just after the last frame was shown; nothing sampled later reaches that refresh. The first
measurement fits: the GPU Worker counted 211 frames in 2 s against 119 page frames.

The immediate FRAME exists for a reason, written in pace.mojo: "a lone key's echo goes straight
through". That must stay true.

## Steps

1. Confirm with the baseline's counts. If only one of the two (app frames, presents) is doubled,
   write here which, and adjust the next step to it.
2. `demos/cher/pace.mojo`: one present in flight means the windows drawn into it are told FRAME
   when the page has shown it, not at once. The lone frame keeps its speed without the double:
   the first present after idle still goes at once (the echo is on the screen at the next page
   frame, as now); what changes is that its FRAME waits for that page frame. State the rule in
   the file's head comment in one sentence; `presented` then returns nothing and `cher.mojo`'s
   `tell` goes.
3. `demos/cher/phone-shell.mojo`, `solo.mojo` and `nest.mojo` use Pace or their own copy of the
   rule (`grep -n 'Pace\|presented\|owes' demos/cher/*.mojo`): the same change where they share
   pace.mojo; say here what each does if not.
4. Pace takes tina's `Display`, so `demos/cher/test/cher-desk.mojo` (native, 15 s) cannot reach
   it. Do not add a trait for the test's sake; the counts in the browser are the check (step 5),
   and `tasks/20261217-003108-feel-test` keeps them.
5. Build the cher image in `work/laneb-win`, run the harness and the baseline's counts.

Do not tune when in the interval the app draws (as late as the budget allows): that is a later
step, and only if N3 misses its target after this one.

## Verify

- During the 10 s drag: app frames per page frame and cher presents per page frame both between
  0.95 and 1.05 (before: the baseline's figures), in Firefox and Chrome.
- N1 not lower than the baseline's; N3's median not higher.
- A lone key in the terminal on workspace 1: its echo still at the next page frame. Until N6 has
  its scenario, check with `demos/mojo-terminal`'s terminal test and `demos/cher/test/
  workspaces-browser.mjs`, `cher-browser.mjs`, `surface-browser.mjs`, `phone-shell-browser.mjs`:
  each 10 of 10 alone in each browser (they wait on FRAME; a missing FRAME hangs them).
- `demos/cher/test/window.c`'s "shown after" figures (damage to FRAME) before and after, written
  here: they rise by up to one page frame for a lone frame, which is what FRAME now means ("the
  last damage is on the screen", contract v0 5.4).

## Done when

The two ratios are 1.0 within 5% in both browsers, the tests above pass 10 of 10, and the
harness's table before and after is in this task.

## Closed (18 December 2026, 18:59)

Done: cher presents one frame at a time, its windows told FRAME when the page shows it (a054309b0); input to photon 27.6 ms in Firefox and 50.4 in Chrome, the table in tasks/20261218-110117-gpu-newest-frame, whose SHOW_NEWEST (next round) gives back Firefox's smoothness.
