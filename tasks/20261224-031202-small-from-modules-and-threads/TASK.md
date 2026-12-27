# A killed GPU program's answer can reach the next one, and a save takes an unfinished download along

- STATUS: CLOSED
- PRIORITY: 80
- TAGS: audit,gpu,snapshot,packages,upload,small,parked

## State
24 December 2026, at main 35cb5208e. Both seen in native runs of the real kernel, the first under ThreadSanitizer (`scratch-A1/k/race.c`), the second in `scratch-A1/k/modules.c`. Not run in a browser, and nobody is known to have met either. Nothing is changed.

## The finding
- **A GPU program can get the last one's answer.** gpu@0's reply slots are the only mailbox written from another thread than the kernel's (the GPU Worker's `publish`). The kernel clears a slot, then asks the Worker, which may publish the killed owner's last answer in between. The slot
  then says "answered" while the new scope's numbers are written, before the length and the error are. Seen: the first call of the new program with the old answer's length, a few times in 24,862 kills, with a kernel that asks without pause and a Worker that does no work.
  In a page it must be far rarer.
- **A save meets a file still coming.** Upload and package bytes grow in `/tmp/dolly-upload-*` and `/tmp/dolly-package-*`. A session saved meanwhile lists the unfinished file, and nothing removes it after the restore (the restore is read, not run). If its program is killed during the save, the
  file goes at once, though every program's own changes wait for the save: it fails with "changed while the session was saved; save again".

## Ways to reconcile
1. Page side, one line, no image: the GPU Worker sets the slot's state to 0 when it accepts an OPEN. It is the slot's only other writer, so the order is then certain. Tried in the model: no report and no wrong answer in 31,612 kills.
2. With a core batch: the save leaves both names out, as it does other paths (`dolly_session_excluded_path`). That mends both halves of the second.

## Done when
`race.c` with the Worker's line gives no report; a session saved during `amy install` restores without the unfinished file.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
