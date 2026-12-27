# A restored session leaves 16 to 22 MiB of the guest's file capacity unused

- STATUS: CLOSED
- PRIORITY: 60
- TAGS: page,snapshot,memory,0.1.12

Codex's trial (22 December, page code only; session-fill.patch and codex-evidence.md here): filling the
session's existing 1 MiB transfer before each write to the kernel saves about 16 MiB in Chrome and 22 MiB in
Firefox for each restored workspace, with nothing piling up over 12 restores in either. The figure is the guest's
file capacity in /proc/memory, not the browser's own memory (RSS), which was not what it measured.
Its source test fails on the old code, and both tests pass with the patch (Codex's runs, not repeated here).
The next batch.

Closed, 27 December 2026. Not done: 16 to 22 MiB of file room after a restored session, as in 0.1.11.
