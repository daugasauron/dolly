# The owner's desktop session ended at 03:41 while fifteen agents worked: something told every process to stop

- STATUS: OPEN
- PRIORITY: 300
- TAGS: machine,swarm

Owner (24 December 2026, morning): "I just woke up and logger in.. you crashed my PC..."

## What is known
- The PC did not restart: up since 22 December 23:54. At 03:41:17.96 the user's service manager (systemd, pid 979) began an orderly exit (`exit.target`), and the desktop, tmux, Chrome, the containers and the agents' jobs all got SIGTERM.
- The kernel log has no out-of-memory kill and no crash in those seconds. Load was about 70 before, 109 a few seconds after.
- The graphics driver refused memory 64 times between 02:00 and 03:00 and 36 times from 03:00 on, the last at 03:39:27; on the day before, 11 times in all. No link to the exit is shown.

## Not known: who sent it
- It fits `kill(-1, SIGTERM)`, or a SIGTERM or exit request to the manager. No command the agents gave directly in the last minute does that; what their running scripts did is not fully traced.
- `test/fixtures/process-lifecycle.c:329` calls `kill(-1, SIGTERM)` and expects Dolly to refuse it. Built for Linux it would do exactly this. No sign that anybody ran it so was found.
- `work/swarm/scratch-10/brush/behave.py` and `replay/pick.py` call `kill(-1, 9)`. That is SIGKILL, behind a check for a process namespace in the first; it doesn't fit the orderly exit.

## Mended for the swarm, 24 December 09:20
Owner: "CONTINUE". `work/swarm/box` runs a job with bwrap in process ids of its own, without session bus and systemd, at most 32 GB and 12 processors for all together; the queue uses it. `kill(-1, SIGTERM)` sent inside stopped only the box's own program; the session and its manager stayed. Chrome has the real graphics card in it as outside. What agents start by hand is boxed only by rule (BRIEF.md). The fixture is not changed yet.

## Before many agents run again
- Their jobs in a process namespace of their own (`unshare --pid` or a container), so that no signal reaches the owner's session.
- A cap on the processors, memory and browsers with the graphics card that they use together.
- The fixture refuses to run anywhere but in Dolly.

## Done when
Agents' jobs can't signal the owner's session, shown by sending `kill(-1, SIGTERM)` from inside one.
