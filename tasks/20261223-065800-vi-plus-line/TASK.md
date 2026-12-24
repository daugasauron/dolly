# Dolly's vi takes +LINE for a file name

- STATUS: OPEN
- PRIORITY: 40
- TAGS: core,vi

- `vi +12 FILE` treats `+12` as a file and quits. Programs that open an editor at a line call it that way (less, git tools, pagers); the
  notebook on `swarm/lang-notebook` did, and now leaves the line out. Found by swarm agent 09.
- If `vi` belongs to the core, this waits for the next core batch, with `sort`'s options and the full disk.
- Done when `vi +N FILE` opens FILE at line N, with a test.
