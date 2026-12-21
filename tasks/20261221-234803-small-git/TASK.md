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
- [ ] The videos as assets of a GitHub release `showcase-videos`: uploaded to a draft (private, no tag) on 22
  December; the owner publishes it, then the fetch works from anywhere.
- [ ] The history rewritten without MP4s: every commit and tag gets a new ID, so it needs a force
  push and new clones; rehearsed first in a scratch clone. The owner's decision, after 0.1.11.
  Rehearsed 22 December (git filter-repo, --path-glob '*.mp4' --invert-paths): 1.35 GiB to 54.5 MiB,
  7,953 commits kept, main, v0.1.9 and v0.1.10 with the same files but the MP4s. 548 commit IDs
  named in messages: filter-repo rewrites those it can; IDs in tasks/ stay the old ones.
- [x] The local branches in main deleted; five finished worktrees removed (landing-cher,
  landing-smooth, webkit-memory, aretha-sdl, rc0110-serve).
- [ ] The unmerged branches (after the second backup) and the pages-*, rc-*, checkpoint tags.
