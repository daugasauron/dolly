# poll calls a pipe writable when a small write still has to wait

- STATUS: OPEN
- PRIORITY: 140
- TAGS: audit,core,kernel,bug

## State
Found by reading, 24 December 2026, at main e65e5edec (kernel, libc, include and abi are the same on round/0.1.12). Nothing is changed. Read from the code, not run.

## The finding
`pipe_poll` (`kernel/process-kernel.c:434`) answers POLL_WRITE as soon as one byte is free. `pipe_send` (412) refuses a write of at most PIPE_BUF (4096) bytes unless all of it
fits. With 1 to 4095 bytes free the two disagree:

- a nonblocking writer of, say, 1000-byte lines with 500 free: `poll` returns at once, `write` fails EAGAIN, `poll` returns at once. The event loop spins, two system calls a turn
  through the kernel's one Worker, until the reader reads. A slow or stopped reader makes that for good.
- a blocking writer that polled first is stopped in `write` all the same.

Linux says writable only when a buffer of PIPE_BUF bytes is free, for this reason. Sockets and pseudo-terminals take what fits, so theirs is right. A write larger than PIPE_BUF takes what fits and isn't touched.

## Ways to reconcile
1. Recommended, one line: writable when `DOLLY_KERNEL_PIPE_CAPACITY - pipe->size >= PIPE_BUF`. A kernel change: every image, so with the next batch.

## Done when
A fixture fills a nonblocking pipe to 100 bytes short: `poll(POLLOUT, 0)` gives 0; after 4096 bytes are read it gives POLLOUT and a 4096-byte write succeeds whole.

## Done on round/core, 25 December 2026

`pipe_poll` answers writable from PIPE_BUF free bytes. Natively: the old kernel called a pipe with 100 bytes of room writable, the new one does not.
`test/fixtures/sockets.c` has the case for the browser.
