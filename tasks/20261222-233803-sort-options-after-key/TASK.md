# `sort` ignores options given after its key

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: core,commands,0.1.12

- `sort -t'|' -k3 -nr` gives a wrong order and no error in 0.1.11; `sort -t'|' -nr -k3` is right. Found by swarm agent 08
  while it rehearsed the company gateway's video: agents and people write it both ways.
- Cause, as the agent read it in sbase's `sort.c`: `-k` takes the options given before it
  (`addkeydef(EARGF(usage()), global_flags)`); POSIX applies them to every key that has none of its own.
- Fix: give such keys the options after all of them are read, a few lines. `sort` is in the base, so this rebuilds every
  image: it goes with the next core batch.
- Done when a test in a real browser gives the same order for both spellings, and a key with its own options keeps them.

Closed, 27 December 2026. In the release: e5163c3bf.
