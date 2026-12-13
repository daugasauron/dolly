# cyndi: SciPy's import failed in Firefox on every retry ("cannot import name 'SparseABC'")

- STATUS: OPEN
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

## Done when

The cause is measured and fixed, and cyndi-browser passes ten times alone and ten beside busy loops
per browser.
