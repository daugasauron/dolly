# The round's commits carry each stage's time; rounds per release read from git

- STATUS: OPEN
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

## State, 1 December 2026

Not started; tonight's focus is arch-06 (owner, 1 December).
