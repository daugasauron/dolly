# A program that catches Ctrl+C can't leave a call to a silent module

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: audit,core,libc,host,parked

## State
24 December 2026, at main 81a4fc781. Nothing is changed. The kernel's half ran natively against a page that never answers (`work/swarm/audit/scratch-A1/k/silent.c`); the libc's and the page's halves are read.

## The finding
What ends a program whose module does not answer:

| waits in | SIGKILL, or Ctrl+C not caught | Ctrl+C caught by a handler | the next programs meanwhile |
|---|---|---|---|
| gpu, audio, microphone, nena | ends | goes on waiting | wait or get EBUSY |
| packages, html | ends | goes on waiting | wait |
| upload | ends | goes on waiting | EBUSY |
| touch (without a deadline) | ends | goes on waiting | read on, or EBUSY |
| http, download, clipboard | never waits in the kernel once admitted | | not held up |

After a kill every module works again as soon as the page answers.

The middle column is `interrupted` in `libc/musl/src/dolly/gate.c`: the handler runs, then the call is made again, for every operation outside its list. So a Python program that waits for the user in `nena` or in the
file picker, and relies on KeyboardInterrupt, waits on. It is the same list as in 20261224-021838-blocked-socket-calls-ignore-signals, whose recommendation keeps the modules as an exception. This is why it must, for now:
a leased device (gpu, audio, microphone, nena) whose call is given up stays pending in the kernel. The program's next call, CLOSE too, then gets EBUSY until the page answers (measured: errno 16 for all four).

Two waits no signal ends, because the kernel's own Worker waits in them (read, not run): http's admission (`createHttpAdmission`, `host/http/broker.mjs`) has no time limit and stops every process until
the page's main thread answers; gpu's packet hand-over (`host/gpu/bridge.mjs`) waits 5 s, then ends the GPU for the session. Neither waits for a user or for the network, so only a page that is stuck itself shows it.

## Ways to reconcile
1. Recommended: decide it with the socket task, for the next libc batch: upload, packages and html return EINTR like any waiting call, since each can be asked again. The leased devices keep the exception, written as one sentence in `docs/process-model.md`.
2. Leased devices too: the kernel then cancels the pending call when a new one or CLOSE comes. A larger change of the contract, for a case no program has met.

## Done when
A program with a flag-setting SIGINT handler leaves `dolly_upload_file` on Ctrl+C, and the document says which calls do not return EINTR.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
