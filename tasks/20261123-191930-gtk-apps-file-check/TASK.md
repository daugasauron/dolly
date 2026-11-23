# gtk-apps browser test: the final file check failed once under load and passed on rerun

- STATUS: OPEN
- PRIORITY: 90
- TAGS: flaky,test,x11

## State (2026-11-24)

Seen once, on `feature/gtk-apps` at `5ff8a724f`, in Chromium at load average 27 (round 019b and
the fleet): the final check of `/tmp/files/note.txt`, the made directory and Emacs's file failed,
and an immediate rerun passed in 104 s. Which step missed was not looked at.

## Done when

Repeated on a quiet machine. If it fails there, the test waits for what it checks instead of a
time. If it never does, find the step that is timed and make it wait for its effect anyway, since
rounds run under load.
