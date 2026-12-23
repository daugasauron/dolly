# Ctrl+C or a handler can't end a program that waits in accept, connect, recv or send

- STATUS: OPEN
- PRIORITY: 210
- TAGS: audit,core,libc,bug

## State
Found by reading, 24 December 2026, at main e65e5edec (kernel, libc, include and abi are the same on round/0.1.12). Nothing is changed. Read from the code, not run.

## The finding
After a handler installed without SA_RESTART, a waiting call must return EINTR. `interrupted` in `libc/musl/src/dolly/gate.c` decides that by a list
of operations: FD_READ, FD_WRITE, WAIT, FD_POLL, CLOCK_SLEEP, FD_LOCK. The socket operations (ACCEPT 164, CONNECT 165, SEND 167, RECEIVE 168) are
not in it, so the gate runs the handler, acknowledges the signal and makes the call again. `read()` on the same socket goes through FD_READ and does return EINTR;
`recv()` does not.

Outcome, by input:

    python3 -c "import socket; s = socket.socket(socket.AF_UNIX); s.bind('/tmp/s'); s.listen(); s.accept()"

Ctrl+C: CPython's handler sets a flag and relies on EINTR to raise KeyboardInterrupt. Here `accept` starts again, and since the handler was
acknowledged the kernel's 500 ms grace is over too. Neither Ctrl+C nor `kill` with a handled signal ends it; only SIGKILL does. The same holds for a C server that sets `stop = 1` in its
SIGTERM handler and loops on `accept`. Servers that wait in `poll` are not touched, which is why no port has met it.

No document says so: `docs/process-model.md` line 75 says a call "returns EINTR".

## Ways to reconcile
1. Recommended: turn the list round. A call that failed with EINTR returns it, unless every handler asked for a restart; the calls that must not see it (the ones a libc makes for
   itself, the host modules') are the exception, named by their callers. `may_wait` then asks for the socket operations too (its nonblocking case: 20261126-123229). libc, so the seed: every image.
2. Add the four operations to the list. Two lines; the next operation that waits is forgotten again.

## Done when
`test/fixtures/process-interrupt.c` has a case each for `accept` and `recv`: EINTR without SA_RESTART, no return with it; and the line of Python above ends on Ctrl+C.
