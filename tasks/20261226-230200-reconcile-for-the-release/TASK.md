# Everything since 0.1.11, gone through and brought to a release

- STATUS: OPEN
- PRIORITY: 400
- TAGS: release,0.1.12

The owner, 26 December 2026, 23:02: "I want you to stop all subagents (after they finish their current work) and do the rest of the work
in this session only. Work methodically and organize the tasks in tatr. The current goal is to reconcile towards a release. I want you to
go through everything that's happened since the last release and review if it makes sense and if anything was missed."

This task leads. What the owner said of the preview stays in 20261226-181200-owner-review-of-the-preview, word for word.

## State (26 December, 23:03)

Six agents (R4, 01, 02, 03, 05, 10) finish what they had in hand, write `work/swarm/handover/NN-last.md`, and end. No new ones.

## The review, in this order

1. **The owner's words.** Every message since 0.1.11 (22 December) against what was done: done, open, or dropped by the owner. What was missed gets a line here.
2. **Branches.** 489 branches with a commit since 20 December are not in `round/unlock`: each is merged under another name, dropped for a reason, for the next
   version, or missed.
3. **The code that goes in.** 1,629 commits and 2,434 files since v0.1.11, by area: core and contracts, host modules and the browser's perimeter, libraries, packages, demos, the
   site, npm, docs, tests. Does it make sense, is it needed, is it tested?
4. **Packages.** The catalog against 0.1.11's: nothing may be missing but what the owner dropped.
5. **Tasks.** 379 open: closed with evidence, moved to the next version, or in this release.

## Then the release

Merge the handed-over branches, one frozen tree, the images, the tests in Chrome and Firefox, the site and the npm packages, the candidate for the owner. Merging to
main: told to the owner first. Tag, push, publish and deploy only on the owner's word.
