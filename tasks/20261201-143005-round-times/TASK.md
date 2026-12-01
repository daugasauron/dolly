# The round's commits carry each stage's time; rounds per release read from git

- STATUS: CLOSED
- PRIORITY: 220
- TAGS: iteration,seed

Step 1 of `20261201-093700-growth-01`, which the owner approved on 1 December ("the current
workflow is unsustainable"). The rounds are already in git: `scripts/round.sh` commits "Recipes:
pinned for the round", "Recipes: pinned as the round built them" and "Seeds: pinned as the round
built them; not yet a fixed point". In 0.1.9 (nine days): 22 pin rounds, 5 seed rounds, and each
seed round was followed by another full round within minutes. What git lacks is the time each
stage took and what triggered a seed round.

## Done when

- `round.sh` puts each stage's wall time in the commit it makes (or in the stage's passed file
  and the next commit), so no separate state file is kept.
- A short script prints, per release tag interval: pin rounds, seed rounds, their times, and the
  commits that changed the seed's inputs between them (`git log -- process programs/compiler.cpp
  kernel include`). Run on v0.1.8..v0.1.9 and recorded in growth-01.

## State, 2 December 2026

Measured from git alone (06:20, by the integrator; the commands are below, nothing added to
the repository yet). Release tags only; rounds before v0.1.8 did not commit under these
subjects, so there is nothing to count before it.

| release | days | rounds started ("pinned for the round") | seed rounds ("not yet a fixed point") | "the fixed point" | commits changing the seed's inputs |
| --- | --- | --- | --- | --- | --- |
| v0.1.7 to v0.1.8 | 5 | 8 | 2 | 0 | 9 |
| v0.1.8 to v0.1.9 | 9 | 22 | 5 | 0 | 12 |

- Neither release reached the compiler's fixed point: the commit "Seeds: the fixed point, at this
  version's release" never appears. Each shipped on a compiler one step behind its own.
- A seed round, from its "pinned for the round" commit to its "Seeds: pinned" commit (the
  images and compiler stages, not the suites): 10.3 h and 6.5 h in 0.1.8; 8.4, 7.7, 7.6, 6.2 and
  6.7 h in 0.1.9. 0.1.9's seed rounds alone come to about 37 hours, each followed by another
  round on the new compiler.
- Commit times only approximate a stage's time (a round can wait for a person between stages).

Commands: rounds per release, `git log --format=%s A..B | grep -c '^Recipes: pinned for the round'`
(and the two `Seeds:` subjects); seed inputs, `git log --no-merges A..B -- process
programs/compiler.cpp kernel include`; durations, the commit times of each "pinned for the round"
and the next "Seeds: pinned".

Left: the stage times in `round.sh`'s own commits (the first done-when), and whether the counting
belongs in a script in the repository or stays a recorded command.

## State, 2 December 2026, 07:42 JST: the stage times are in git

`scripts/round.sh`'s `commit_pins` adds a second paragraph to each commit it makes, "Round stage
STAGE: N min", the minutes that stage had run (exercised in a scratch repository: "Round stage
images: 121 min"). Stages that commit nothing (lint, suites, gpu) keep their times in the round's
log only. `docs/development.md` names the query: `git log --grep='^Round stage' vA..vB`. With the
trailer, the per-release count is that query and the two greps above, so no script is added; the
seed-input commits between rounds are `git log --oneline vA..vB -- process programs/compiler.cpp
kernel include` (with `libc` once arch-06 lands).
