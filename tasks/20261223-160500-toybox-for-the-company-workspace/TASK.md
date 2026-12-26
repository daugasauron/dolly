# The company workspace gets toybox's grep and sed

- STATUS: CLOSED
- PRIORITY: 60
- TAGS: company,npm,0.1.13,parked

- `swarm/company-guide-toybox` (9cfad4b85, on `swarm/company-guide-next`): toybox replaces `grep` and `sed`, so that an assistant's
  `grep -rn`, `-A`, `-o` and `sed -i` work. New test and the workspace's programs, keeping and first-click tests: 10 of 10 in both browsers.
  The guide's own test once in each, on 0.1.11's packages and a toybox package made here.
- Not in 0.1.12: its images are fixed and in their last run. toybox is not on npm in 0.1.11 either, so the guide's line works only from the
  version that publishes it; add it to `config/npm-images.txt` there.
- A recipe that installs only `workspace-session` needs its own `INSTALL /demos/tools/Dollyfile-toybox` line, after posix.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
