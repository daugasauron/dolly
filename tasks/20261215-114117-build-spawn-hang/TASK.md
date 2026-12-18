# Builds: a recipe step hangs after Codex's cargo build (the next spawn never returns)

- STATUS: CLOSED
- PRIORITY: 420
- TAGS: bug,kernel,lifecycle,build,0.1.11

## What happened (round 11p, 15 December 2026)

Codex's image (demos/codex/Dollyfile-codex) built in round 11p from 07:23. cargo printed "Finished",
then the recipe printed `+ SLOP CWD / mkdir -p /usr/libexec /usr/share/licenses/codex
/usr/share/dolly/builds` and nothing more: the next step's line never came. The builder's renderer
had used 3 h 46 min of CPU and then stood idle (CPU time unchanged over 30 s, RSS 6.08 GB, no I/O)
until 11:40, when it was killed (round 11p's images stage failed on it). In round 11n Codex built in
2,560 s with an 18.7 GB peak, and the same steps after "Finished" ran at once.

So a spawn (or its wait) after a build that spawned thousands of processes (cargo, rustc, the
linker) never completed. Candidates to check: a process slot or shared memory not released after
exit (Chrome holds about 62 shared memories in a page, docs/process-model.md), the kernel waiting
for memory it cannot grow, a lost exit notification, a Worker that never started.

Evidence: work/evidence-2026-12-15/round-11p-codex-hang/ (process tree, the build's last 40 lines,
the renderer's status).

## Next

Reproduce: Codex's image alone in a tree at round/seed-10 d074a7303 (about 45 min), with a watchdog
that dumps /proc/processes and the kernel's process and memory counts when the log goes silent with
the renderer idle. A smaller repro: a recipe step that spawns N short processes in a row, then one
more, for growing N.

Done when: the cause is known and fixed, with a test that spawns past the limit that was hit, and
Codex's image builds in a round.

## Closed (18 December 2026, 18:59)

Not done: not met since; reopen with the step that hangs if a build meets it again.
