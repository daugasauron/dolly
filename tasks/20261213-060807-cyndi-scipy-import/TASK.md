# cyndi: SciPy's import failed in Firefox on every retry ("cannot import name 'SparseABC'")

- STATUS: CLOSED
- PRIORITY: 350
- TAGS: bug,flaky,test,python,0.1.11

## Failure

Lane A's step 2 tests, 13 December 05:49 (work/upstreams, build/upstreams-step1; cyndi's images and
the Python stack not rebuilt there): demos/cyndi's cyndi-browser in Firefox. The notebook cell's
`import scipy` failed on every retry with `ImportError: cannot import name 'SparseABC' from
'scipy._lib._sparse'` (work/evidence-2026-12-13/cyndi-scipy-import/cyndi-failed-firefox.png). It passed
on one rerun in both browsers. It ran beside lane B's desktop-xonotic series (CPUs 0-7, :154), lane
A's tests on CPUs 8-15. Log line: work/evidence-2026-12-12/upstreams/tests.log:49.

Lead, not measured: the cell imported SciPy while amy was still installing it, and the kernel kept
the half-loaded module, so every retry in that kernel failed the same way.

## Next

Reproduce: cyndi-browser ten times alone per browser on round 11m's images, then beside busy loops.
Read where the test starts the import against where the install ends. If the lead holds, the fix
belongs where the import waits for the install, or where a failed import does not stay cached.

## Measured and fixed (lane A, 13 December 2026; fix/cyndi-scipy-import)

Evidence: `work/evidence-2026-12-13/cyndi-scipy-import/` (`series.log`, `probe-4.log`,
`probe-check.log`).

- The lead holds. kernel.py runs the pip line's install on a thread of its own while cells keep
  running from the work queue. In one Python process, as the kernel's, a probe started amy install
  scipy and imported SciPy every 0.2 s: "No module named 'scipy'" while amy wrote, then "cannot
  import name 'norm' from 'scipy.linalg'" from the moment amy had ended, on every one of 20 tries
  over 9 s more, importlib.invalidate_caches() before each: the half-loaded modules stay
  (`probe-4.log`).
- Why the test meets it rarely: with a diagnostic kernel, the SciPy cell began after the install
  had ended in 6 runs of 6 alone (the installs took 6.8 to 9.3 s, typing the cell longer); it
  overlaps only when the install outlasts the typing, as under load.
- Round 11m's images: cyndi-browser passed 20 of 20 alone and 18 of 20 beside 8 busy loops on
  CPUs 8-15 (beside lane B's 16 on 0-7); the two failures were another race, the kernel check's
  half-second wait for output that bypasses sys.stdout (AssertionError ('out', 5)).
- The fix: a cell waits while an install runs (kernel.py, a threading.Event; an interrupt still
  ends a waiting cell). The kernel check now sends a cell while its wheel installs and wants it
  after pipdone with the wheel's value: round 11m's kernel failed that twice in two sessions, the
  fixed one passed both. It reads the forwarded raw output until both lines came, not after 0.5 s.
- With the fix: cyndi-browser passed 10 of 10 alone in each browser (12:04-13:19); beside 8 busy
  loops on CPUs 8-15: 10 of 10 in each browser (16:48-18:38, lane B's series done, nothing else loaded).
- Rebuilds cyndi and cyndi-sales.

## Done when

The cause is measured and fixed, and cyndi-browser passes ten times alone and ten beside busy loops
per browser.

## Closed, 14 December 2026

The fix (a cell waits for the pip line's install; the kernel check without fixed sleeps) passed 20 of 20 alone and 20 of 20 beside busy loops, and round 11n passed every stage with it (main c9fb364ae).
