# Lean belongs in 0.1.12: it was left out to save time, and comes back

- STATUS: OPEN
- PRIORITY: 150
- TAGS: lean,release,0.1.12

## Why
The coordinator's decision of 25 December 2026: the catalog on round/unlock's kernel and libc stands about 04:00, and
Lean's four images (`lean-stage0`, `lean-std`, `lean-meta`, `lean`) take 98 minutes on a quiet PC and 3 h 35 as
measured last, one after another. Nothing is wrong with Lean itself. 0.1.11 has it, at `/v0.1.11/lean/`.

## To take back
- `config/domain-pages-images.txt`: `lean-std`, `lean-meta` and `lean`; `stack-wrap` comes along with them.
- `test/dollyfile-graph.test.mjs`: the four names in `leftOut` (the test is red as soon as one is published).
- `CHANGELOG.md`, 0.1.12: "Lean is not in this version" is that version's; the next one says that Lean is back.
- cher's list of programs, enya's (`/usr/share/enya/about`) and the guide's, if their Lean rows were taken out.

## Done when
Lean's images stand on the next version's kernel, `demos/lean/test` is green on them, and the four places are as before.

## State
- 26 December 2026, about 16:48, the owner: "Of course lean should be in the release.... Don't just go and remove hard earned packages..."
- Taken back on round/unlock: the site's list, the test (no package is left out), the changelog, cher's list of programs, the guide's row and its
  test. `lean-dolly.patch` applies to 4.36.0 without a conflict, to `stage0/src` and to `src`; the process-group change of it is on next/core only.
- The four images build on top of the catalog since 16:52.
- 26 December, 22:37: `lean-stage0` (1,537 s), `lean-std` (9,884 s), `lean-meta` (7,154 s) and `lean` (1,834 s) stand on this version's kernel, built
  beside other work. `demos/lean/test/lean-browser.mjs` passed in Firefox (97 s) at 22:42: installed through amy, proofs checked, a false one refused, a
  lake package built and run. Not yet run in Chrome, nor Lean's tile from cher's list or from the front page.
