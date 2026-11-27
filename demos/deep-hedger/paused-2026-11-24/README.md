# The deep hedger, paused on 2026-11-24

The owner paused the deep hedger's work on 2026-11-24 at 21:30 (task `20261121-050345-dh-41`,
"Where this stands"). This folder keeps the code and results that were outside git then, as they
were, so that nothing is lost. It is a snapshot, not a build input: no recipe reads it.

## patches/

Four changes to the committed `demos/deep-hedger` model, each measured as far as the task says,
none built into a tested commit. Each applies to main as it stands (`git apply --check`, 2026-11-26).

- `B-student-days.patch`: dh-gui writes the history's degrees of freedom; dh-fit starts each law
  at Student's law of them and keeps it near.
- `M-moments.patch`: B, and dh-gui reads keep, swing, lean and the degrees of freedom by the
  clustering's moments (the owner's question 2), the usual day by likelihood.
- `S-start.patch`: B, and a path starts at the state the history's last day left (question 1).
- `T-no-three-ticks.patch`: B, and the closures' target is the market's spread as it is.

## scripts/

The measurement scripts of the task (`build/dh-ui-evidence/` of `work/dh-ui`): `ticker-runs3.sh`
fits names in variants (base, b, m, s, s0, t) and restores the committed sources after;
`table.py` makes the tables; `yahoo-names.py` reads a fetched chain's names; `capture.mjs`,
`analyse.py`, `boot.mjs` capture and read a fit; `clustering*.py`, `lawshape.py`, `slope.py`,
`smile.py`, `twoday.py`, `twofits.py`, `needles.py` are the history and smile studies;
`freeze.sh` serves a frozen build for the trader; `gpu-run.sh` and `test.sh` run the browser test
under the GPU lock. `native/` is the GUI built natively against saved quotes, for quick looks;
`mtest/` the moments' tests. `table-t2.md` is a results table of the second ticker run.
They name paths of `work/` as they were.

## trader/

The test user's harness (`work/dh-trader/`): `ui` and `ui.mjs` drive a page for a model with no
programming knowledge, `HOW.md` is all that model reads, `TRADER.md` its role, and `reports/` the
trader rounds' reports and the builds they saw (rounds 1 to 10).

## Left out, and where it is

- The owner's own words: `work/dh-trader/OWNER-INPUT.md` (made from the owner's messages),
  `work/dh-trader/EXPECTATIONS.md` (its section for the trader) and `work/dh-owner-words/`.
- Market data: `work/dh-ui/build/dh-ui-evidence/yahoo/` (the live chains of 2026-11-24),
  `tickers/`, `history/`, `hist-aapl1120/`, `native/chain.json` and `history.json`,
  `mtest/aapl.txt`.
- Captures and builds: `work/dh-ui/build/dh-ui-evidence/capture-*` and `frozen-12/` (62 GB),
  their `*.log`, the screenshots (`look/`, `work/dh-trader/shots/`), and `edits/`, the model
  variants of the three experiments the task measured and did not keep.
