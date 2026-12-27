# Other places ask the browser once and give up

- STATUS: CLOSED
- PRIORITY: 50
- TAGS: page,memory,parked

Found by reading while a process's memory got its patience (`swarm/process-memory-patience`, 762494fb9). Nothing here was run.

- The kernel's memory at page start: 16 GiB are asked once. If refused, the page silently takes the iPhone's settings (4 GiB kernel, 512 MiB a
  process). A page opened again before the old one's memory is freed might meet it. Try that first: reload quickly, many times, and read what
  the page took. If it happens, wait as for a process, and say so when the small settings are taken.
- One try, then the program does not start: the module's compile, the gate instance, a process's Worker, the kernel's memory for its mailbox.
- Firefox holds 261 memories, more than the 56 processes there can be, and refuses with an error that is no `RangeError`; its wait never applies.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
