# Janis has no performance.mark, and Claude Code asks for it in about one start of 200

- STATUS: CLOSED
- PRIORITY: 70
- TAGS: janis,agents,0.1.12

- Janis's `perf_hooks` is QuickJS's `performance` alone (`demos/javascript/janis.js`), with no `mark` or `measure`. Claude Code turns its
  own profiling on for a small random share of its starts, by swarm agent 02's reading about 1 in 200, and then ends with an error at
  startup. Seen once by chance, in Firefox. With the
  profiling forced on (`Math.random` returning 0) the released code dies in Chrome and in Firefox: `TypeError: not a function`, from
  Claude Code's `profileCheckpoint`.
- `swarm/next-0.1.12` already has `mark` and `measure` (from the npm branches), so the crash should be gone there. `swarm/janis-user-timing`
  adds listing and clearing them; its runs in Dolly are queued. By swarm agent 09's reading Claude Code also profiles 1 `-p` run in 20.
- A test that starts Claude Code meets it now and then: a source of flaky tests.
- Done when `performance` and `perf_hooks` in Janis have the User Timing functions Node has (`mark`, `measure`, `getEntries*`, `clear*`,
  or as many as programs here call), compared with Node's own answers by the oracle test, and Claude Code starts with its profiling
  forced on.

Closed, 27 December 2026. In the release: Janis has `mark`, `measure`, `clearMarks` and the `getEntries` functions, the last ones empty. The whole timeline (swarm/janis-user-timing, one commit) is not in.
