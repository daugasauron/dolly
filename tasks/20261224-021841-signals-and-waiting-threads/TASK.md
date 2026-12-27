# A threaded program's signal handler doesn't run while its main thread waits for a thread's work

- STATUS: CLOSED
- PRIORITY: 160
- TAGS: audit,core,libc,bug,parked

## State
Found by reading, 24 December 2026, at main e65e5edec (kernel, libc, include and abi are the same on round/0.1.12). Nothing is changed. Read from the code, not run. The first half was noted as open in 20260930-230009-rust-threads, which is closed; no open task holds it.

## The finding
The kernel hands signals to one thread, the lowest living one (`host/threads/kernel.c`, `signal_tid`; `process-kernel.c:2804`), at its next system call. Two usual
shapes of a threaded program break on that.

1. **The main thread waits on a condition variable or mutex**, as Tokio's `block_on` and C++'s `cv.wait` do. That wait is `memory.atomic.wait32` inside
   the process (`libc/musl/src/dolly/futex.c`, `wait`), which the kernel can't interrupt: the supervisor's `#interrupt` only answers a parked system call.
   The handler never runs, and 500 ms later the kernel ends the process (`arm_grace`, 600). So a program that handles SIGTERM or Ctrl+C to save its work is killed
   without saving. `docs/process-model.md` line 77 says only "A handler still running 500 ms later ends the process".
2. **One thread takes the signals with `sigwait`, all others block them**, POSIX's own advice. `pending` is `_Thread_local` in `gate.c`. The main thread takes the signal at its
   next call, keeps it in its own pending set because it is blocked, and tells the kernel it is dealt with. The `sigwait` thread, which the kernel never answers with EINTR, waits for ever: the
   signal is lost and the program can't be ended politely.

`pthread_join` is not touched: it waits in the kernel (THREAD_WAIT). How many ports are affected isn't measured.

## Ways to reconcile
1. Recommended: (a) libc keeps one pending set for the process, and a thread in `sigwait` is the one that takes a signal it waits for: the kernel lets any thread ask (INTERRUPT_POLL)
   for a signal the lowest one blocks. (b) The main thread already notes the word it waits on (`main_waiting` in `pthread_create.c`, for the process's end). Exported like `dolly_heap_break`, it lets the
   supervisor notify that word on an INTERRUPT; `wait` wakes, asks for the signal, runs the handler and waits again. libc, the process contract, `page/process-supervisor.mjs`: the seed.
2. Wait in slices of 100 ms and ask between them. libc alone, but every idle threaded program then wakes ten times a second.
3. Only write both down in `docs/process-model.md`.

## Done when
A `-pthread` fixture whose main thread stands in `pthread_cond_wait` runs its SIGTERM handler and exits 0, and one with a `sigwait` thread gets the signal there.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
