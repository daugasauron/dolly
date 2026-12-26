# A threaded program takes the last of what Chrome commits, and its first threads end the page

- STATUS: OPEN
- PRIORITY: 330
- TAGS: bug,threads,memory,browser,0.1.12

## Seen (26 December 2026)

`test/thread-workers-browser.mjs`, its part under `prlimit --data` of 6 GiB: "Target crashed" in 2 of 14 runs of the round's
rehearsal. Measured with the renderer's `VmData` read every 5 ms (`work/swarm/scratch-R3/churn.mjs`): 6 of 30 runs on
today's page, 6 of 30 on the published 0.1.11.

- Good runs: Chrome refuses the program 16, 8 and 4 GiB and commits 2. The renderer stands at about 2.1 GiB before, and peaks at
  4.3 to 4.5.
- Bad runs: 4 GiB just fit, since the renderer stood at 2.0 GiB. It holds 6129 to 6143 of its 6144 MiB, and the first
  threads' Workers find nothing left. The renderer ends itself; the kernel kills nothing.

## The mend

`processMemory` (`page/process-worker.mjs`): once the browser has refused a size, the page commits room for a thread on each processor
while the memory grows, and gives it back at once. Where a size does not fit beside the room, the memory gets that size less the room,
at least three quarters of what it got before. While the browser refuses nothing, nothing changes.

Not covered: the declared maximum fits at the first try with less than that room left; and what grows later, such as another program's
memory, can still take the room before the threads start.

Left for the next version: `docs/process-model.md` ("A program's memory") should say it; a change there rebuilds `dolly-docs`, so it waited.
Better still: ask for the room of one Worker before each thread's start and answer EAGAIN without it, which covers both cases above.
