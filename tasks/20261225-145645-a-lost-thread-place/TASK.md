# A thread the kernel has no memory for takes one of the 384 places with it

- STATUS: CLOSED
- PRIORITY: 10
- TAGS: threads,page,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

`#launchWorker` (`page/process-supervisor.mjs`) makes the thread's Worker, then asks the kernel for a mailbox. When there is none, or the kernel doesn't know the thread, it ends the Worker itself and does not tell
`threads@0` (`host/threads/threads.mjs`, `release`), which goes on counting it. Each such refusal takes one of the 384 places until the module is disposed. Found by reading, 25 December 2026; not run.

It needs a kernel out of memory, or a hostile one, which harms only its own page.

### Way

End it through `threadHost.release(worker)` where the process is threaded, as `#disposeThread` does.

### Done when

A test with a kernel whose `malloc` fails for one thread sees `available()` count that Worker no more.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
