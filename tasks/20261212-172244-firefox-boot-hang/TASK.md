# Firefox: the desktop page's boot hung under load (gate run 3, 12 December), not reaching ready or failed in 240 s

- STATUS: CLOSED
- PRIORITY: 360
- TAGS: browser,firefox,bug,0.1.11

## State (13 December 2026, 16:04)

Most likely the known stall of tasks/20261205-034353-firefox-boot-stall (the runtime Worker hung in
`new Worker()` of gpu@0's Worker on a busy machine), whose fix (6a3b20d86, 565a60b62; closed after
round 11m) the gate's tree lacked: it is not in fix/x-text-input-run, and it is in
fix/xonotic-stall-run and fix/xonotic-stall, where the 20 boot probes below all passed. To close as
that task's case once fix/xonotic-stall's series (tasks/20261212-053654-xonotic-replay-load), which
has the fix, shows no boot hang; to stay open if one appears there. desktop()'s boot wait reports an
occurrence: a screenshot and the page's status and boot log, with how long they had stood still.

## Seen

fix/x-text-input's gate, desktop-xonotic Firefox run 3 on :154 (installed Firefox, round 11c's pins
with that branch's xorg-server and desktop; work/laneb-xonotic, since removed), 18:39:18 to
18:43:24 on 12 December: `page.waitForFunction: Timeout 240000ms exceeded`, desktop()'s wait for the
page's `dollyStatus` to be ready or failed (log: work/evidence-2026-12-12/firefox-boot-hang/).
Load average 26.6 at its start: dolly-fixes-11k-ten's 12 busy loops on every CPU, lane A's Lean
build and lane B's run itself, pinned to CPUs 0-7. It started the moment run 2 (a replay-window
failure) closed its Firefox. Runs 2 and 4 to 6 beside the same loops booted.

Missing to diagnose it: no screenshot and no page text (the wait then had neither), so where the
boot stood (the page's script, the image's fetch, the runtime Worker's start or its configure)
is not known.

## Measured: a boot is not slow enough to explain it

The desktop's start alone, five times per browser each way, pinned to CPUs 0-7, 13 December
(work/evidence-2026-12-12/xonotic-stall/boot.txt):

- quiet (load 2 to 6): ready in 2 s (Chromium) and 2 to 9 s (Firefox), its status and boot log
  still for 3 s at most; its display and taskbar within 1 s each;
- beside 16 busy loops on CPUs 0-7 (load 12 to 28): ready in 4 to 13 s, still for 1 s at most; its
  display within 1 s, its taskbar 1 to 12 s later.

240 s is 18 times the slowest: a hang, not a slow boot. The three waits stay fixed limits, as hang
detectors (coordinator, 13 December).

## Completion

The cause found from an occurrence's report, and fixed, or the hang shown to be gone; until an
occurrence, nothing to act on.

## Closed (13 December 2026)

As firefox-boot-stall's case: on fix/xonotic-stall-run, which has that task's fix (6a3b20d86,
565a60b62), no Firefox boot hung in 30 starts: 10 boot probes (5 quiet, 5 beside 16 busy loops) and
the stall series' 20 Firefox runs (10 quiet, 10 beside 16 busy loops on CPUs 0-7, load 21 to 26),
each start ready in 2 to 9 s (work/evidence-2026-12-12/xonotic-stall/boot.txt and summary.txt).
desktop()'s boot wait still reports any later hang with a screenshot and the page's state.
