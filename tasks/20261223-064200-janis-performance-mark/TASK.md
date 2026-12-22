# Janis has no performance.mark, and Claude Code asks for it in about one start of 200

- STATUS: OPEN
- PRIORITY: 70
- TAGS: janis,agents,0.1.12

- Janis's `perf_hooks` is QuickJS's `performance` alone (`demos/javascript/janis.js`), with no `mark` or `measure`. Claude Code turns its
  own profiling on for a small random share of its starts, by swarm agent 02's reading about 1 in 200, and then ends with an error at
  startup. Seen once, in Firefox, on a branch; the released v0.1.11 has the same `perf_hooks`, so it should happen there too.
- A test that starts Claude Code meets it now and then: a source of flaky tests.
- Done when `performance` and `perf_hooks` in Janis have the User Timing functions Node has (`mark`, `measure`, `getEntries*`, `clear*`,
  or as many as programs here call), compared with Node's own answers by the oracle test, and Claude Code starts with its profiling
  forced on.
