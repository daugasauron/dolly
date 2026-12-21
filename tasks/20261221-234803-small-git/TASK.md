# A small repository, ready for autonomous work

- STATUS: OPEN
- PRIORITY: 100
- TAGS: git,owner,0.1.12

The owner, 22 December 2026: "I also want to prepare for the autonomous takeover of this project, so
I want you to clean stuff up from git etc. I think the videos can be resources on github or
something? Idk but I want git to be smaller."

Measured: a checkout is 927 MB, 888 of it demo videos; the history 1,415 MB, 1,335 of it MP4s (72
now, some in a dozen versions). Without them: 40 MB and about 80 MB. 746 local branches (640 in
main), 50 tags that are not versions, 13 worktrees.

- [x] A backup of every ref: work/git-backup-2026-12-22 (bundle verified; the copy on dolly-vm failed,
  the VM was off). No unmerged ref goes before a second copy exists.
- [x] chore/videos-out 35412516b: the videos out of the tree, listed by SHA-256, fetched when the
  domain's site is packaged. Merged after 0.1.11's release commit is final.
- [ ] The videos as assets of a GitHub release `showcase-videos`.
- [ ] The history rewritten without MP4s: every commit and tag gets a new ID, so it needs a force
  push and new clones; rehearsed first in a scratch clone. The owner's decision, after 0.1.11.
- [ ] Merged branches, finished worktrees and old tags removed.
