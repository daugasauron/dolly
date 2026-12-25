# Lean is left out of 0.1.12 and comes back with the next version

- STATUS: OPEN
- PRIORITY: 150
- TAGS: lean,release,0.1.13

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
