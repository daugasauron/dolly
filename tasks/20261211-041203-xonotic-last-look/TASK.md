# desktop-xonotic fails now and then: a replay's last look after its window closed (round 11c), and a log check with status 2 and no screen

- STATUS: CLOSED
- PRIORITY: 380
- TAGS: tests,gpu,bug,0.1.11

## Closed, 15 December 2026

Done: fix/xonotic-flaky merged (96a28ba7d), 20 of 20 alone, and the GPU stages of the rounds since
passed it (11n, c9fb364ae). Cause 2 was not seen again; the test names the failing log check if it
is.

## State (11 December 2026, 13:12)

Fixed in the test on fix/xonotic-flaky (424154ea8, from main): ten runs alone per browser passed
on round 11c's images. Ready to merge; close once round 11d's GPU stage passes it. Cause 2 was
not seen again: the test now says which log check failed, with the shell's screen.

## Seen

1. Round 11c's GPU stage (work/night-1201/build/round/gpu.log), Chromium: "replay-window: its frames
   show the world, not a flat surface" (line 118). The replay's last look: 841,405 pixels changed,
   666 colours.
2. Alone on :148, run 6 of 10 (work/evidence-2026-12-11/xonotic-ten/run-6.log), Chromium: line 143,
   `assert.equal(status, 0)` got 2, from afterX's one command that grepped live.log, window.log and
   full.log. Every look before it was fine, and no screen was kept.

## Cause 1, with evidence

The stage ends when Ghostty shows the colour printed after the replay has quit. A look taken after
the replay's window closed and before that colour showed is the desktop under the window, shown flat
until its programs draw again, not a frame of the game. An experiment read the X frame as often as
it could while a short demo replayed, with gpu@0's frame count
(work/evidence-2026-12-11/xonotic-hunt/end-3, the script is kept as work/evidence-2026-12-12/laneb-xonotic/exp/xonotic-end.mjs).
Its last read, at 41.4 s, had 119 colours, and gpu@0's count stood at 773, as at the read before.
The screenshot taken just after it shows the window gone and the colour shown.

Fix: a look is sampled only if gpu@0 drew a frame after it: the next look's count, or the count once
the stage has ended, is higher. A failure names the flat looks, and marks the looks with no frame
after them.

## Cause 2: not found

grep exits 2 when a file is missing or unreadable, and `test "$(grep -c ...)" -ge 4` exits 2 when
the count is not a number. Read, not seen: the engine opens its log_file in append mode at its first
print after the cvar is set, so each log exists once its instance printed; log_file is not saved to
config.cfg, so no later instance writes another's log. A spawn that fails inside `$(...)` would leave
the count empty, but that is not shown. Run 6 shared the machine with lane A's load (load average
about 40). The test now checks the logs one by one: `ls -l` of the three, then live.log's lines, its
four bots, the replays' frame rates. Each failure names its log and carries the shell's screen.

## Evidence (fix/xonotic-flaky-run in work/laneb-xonotic: round 11c's pins 6ce63bde5 merged under it)

Ten runs alone per browser on :154 under work/gpu-154.lock, CPUs 0 to 7, 08:58 to 13:11
(work/evidence-2026-12-11/xonotic-hunt/ten/, summary.txt with the load and lane A's units at each
run's start and end; series.sh beside it): Chromium 10/10 (731 to 942 s), Firefox 10/10 (685 to
717 s). Chromium's runs 1 to 7 shared the GPU and the machine with lane A's load (CPUs 8 to 15, load
average up to 35); Firefox's ran beside lane A's Xvfb alone.
