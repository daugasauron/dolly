# A restored session keeps 16 to 22 MiB more of the browser's memory than it needs

- STATUS: OPEN
- PRIORITY: 60
- TAGS: page,snapshot,memory,0.1.12

Codex's trial (22 December, page code only): filling the session's existing 1 MiB transfer before each write to
the kernel saves about 16 MiB in Chrome and 22 MiB in Firefox for each restored workspace, with nothing piling
up over 12 restores in either. Its notes are being written in ~/dev/auto/codex/memory; copy them and the patch
here when they are done. The next batch.
