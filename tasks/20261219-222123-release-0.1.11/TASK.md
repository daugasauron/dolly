# Release 0.1.11: the candidate from round 20

- STATUS: OPEN
- PRIORITY: 980
- TAGS: release,owner,0.1.11

## The owner (19 December 2026, about 22:15)

"Work through the night, I'll check in tomorrow morning around 8am. Reconcile the work to start
preparing for the next release."

## Plan (22:21)

Tag, GitHub release, npm and Pages stay the owner's (docs/development.md "A release";
release-checklist.sh prints them, never runs them). Tonight, locally:

1. Round 20 (round/20 in night-1201: main with round 19, cher's pacing, batch/20, Pi 1.10.0 and the
   round's fixes) passes every stage: its 10x reruns, then compiler, lint, suites and gpu. The compiler
   stage tells whether the batch's seed changes need a second round for the fixed point.
2. round/20 into main (--no-ff); the open tasks it closes closed with their evidence.
3. CHANGELOG.md's 0.1.11 section (work/changelog-0.1.11-draft.md, with Pi 1.10.0 and the phone).
4. scripts/package-pages.sh (the sealed release) and scripts/release-checklist.sh; the candidate
   served locally for the owner to try, its URL in this task.

22:22: CHANGELOG.md's 0.1.11 (2026-12-20) is in round/20 (fae30cc17, merged d8b216a61) before the
round's next images pass, so the verdict passes on the commit that dates it (release-checklist.sh
step 1); its date is the day the owner publishes, to change with a new round's verdict if another.
After the reruns (round20-chain), work/night-2026-12-09/round20-confirm.sh runs compiler to gpu.

01:36: the reruns of what failed or what the fixes touched passed 10 of 10, all 16 (cher's eight,
the Mojo terminal, whitney's C window and ImGui, amy, terminal, npm, local-llm, local-source;
build/10x-batch20b). The compiler stage then pinned a new kernel seed and Rust seed (67a1553af, "not
yet a fixed point"): the batch's seed changes reach them, so the release round is a second run from
seed on them (round20b, from 01:34: every image, then compiler, lint, suites, gpu; about 08:30).
