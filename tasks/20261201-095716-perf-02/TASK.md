# A read that fills its buffer makes a second kernel call: 4 KiB reads run at 415 MB/s, writes at 757

- STATUS: CLOSED
- PRIORITY: 210
- TAGS: audit,performance,libc

## State, 5 December 2026

Fixed on `fix/perf-02` (`a6851c84d`), a seed input: it reaches programs with the next seed
round's images. Left: that round, then the measurement plan below; close on its figures.

From the audit of 2026-12-01 (`work/audit-1201/REPORT.md`, performance). Measured on the served
v0.1.9, headless, with `work/audit-1201-evidence/perf/bench.c` compiled inside the `system`
image (`syscalls-chromium-summary.txt`, `syscalls-firefox-summary.txt`).

## What was measured

- A kernel call from a private process costs about 4.7 us in both browsers: `getppid` 4.75 and
  4.67, `lseek` 4.78 and 4.55, a 1-byte write 4.98 and 4.88 (Chromium and Firefox, 100,000
  calls). On 2026-11-03 `lseek` was 10.7 and 21 us by the same method: 2.2 and 4.6 times
  better. Natively 37 to 73 ns, about 100 times less. `clock_gettime` stays in the Worker:
  0.29 us.
- A 1-byte read of `/dev/zero` costs 9.5 us, a read at end of file 4.7 us, `lseek` plus read
  14.4 us: a read that returns all it was asked for costs two calls.
- Over 256 MiB: 4 KiB writes 757 MB/s, 4 KiB reads 415 MB/s; 1 MiB writes 2.45 GB/s.

## The cause, read in the code

`process/libc-adapter.c:245-262`, `fd_read_full`: after a packet comes back full
(`current == packet`) the loop asks `descriptor_is_regular_file` (one `DOLLY_PROCESS_FD_STAT`
call) before its condition `*completed < size` is tested again, so the call is made even when the
request is already complete. The comment above it (`:242-244`) states the intent: "Only a full
first packet costs the one DOLLY_PROCESS_FD_STAT call that tells the two apart"; the closed task
`20261007-083500` says reads of pipes, terminals and small files pay nothing. A full read of a
small buffer, the most common read there is (`read(fd, buf, 4096)` in a loop over a file), pays
it every time.

## The question

None of design: the code does more than its own comment intends. Whether the answer to "regular
file?" may be remembered per descriptor in the process (it cannot change while the descriptor is
open, but `dup2` over it can) is the only choice.

## What would settle it

Test the stat only when `*completed < size`; rerun `bench.c`: the 1-byte read should fall to
about 4.7 us and 4 KiB reads approach the write figure. It is a libc change, so it goes with a
seed round. A count of kernel calls per libc call (a counter in the process Worker) would find
other doubles; none exists today.

## Where the second call came from (5 December 2026, main's code at `83518dadd`)

The libc alone. Since arch-06 the code is the musl port's `read_full`
(`libc/musl/src/dolly/files.c`), which kept the adapter's loop: after a full packet it asked
`is_regular_file` (one `DOLLY_PROCESS_FD_STAT`) before the loop's condition saw the request
complete. Not the gate: `gate.c`'s `dolly_process_call` makes one call unless the kernel answers
`EINTR`. Not the kernel: `DOLLY_PROCESS_FD_READ` is one call (`kernel/process-kernel.c`,
`fd_read_packet`). Not musl's stdio either, though it pays it: `__stdio_read` refills a buffer
with `read()` (getc, fgets) or with `readv` of two vectors, which the port serves with one
`read_full` into a copy; every refill that fills the buffer made the second call.

The fix (`fix/perf-02`, `a6851c84d` on `83518dadd`; merges cleanly onto main and `fix/round7-a`):
a packet shorter than 1 MiB, or one that completes the request, ends the read; only a full 1 MiB
packet that leaves some of the request unread asks the stat. The fixture
`test/fixtures/process-full-read.c` (`test/cases/process.json`) adds the boundaries the loop
decides at: requests that end on the first and on the second packet and inside the first, a pipe
read in two, a byte of `/dev/zero`. It passes natively on Linux.

## Measured before the round (5 December 2026)

No image carries the change yet: `work/perf-1205/perf02/readfix.c` is the fixed `read()`, linked
before `libc.a` into `bench.c` and into the fixture, both built by `cc` in `system` on round 5's
images (`perf02.mjs`: the two binaries alternated, 3 repeats each, headless; logs
`perf02-chromium.log`, `perf02-firefox.log`, summaries by `summarize.mjs`). A round was building
beside it: load average 30-35 (Chrome) and 21-29 (Firefox) on 16 processors, so every figure
is slower than the audit's; compare the columns, not the audit.

| | Chrome, libc as is | Chrome, fixed | Firefox, libc as is | Firefox, fixed |
| --- | --- | --- | --- | --- |
| `getppid` | 6.2 us | 6.2 us | 11.1 us | 7.5 us |
| read 1 B `/dev/zero` | 11.5 us | 6.1 us | 21.3 us | 7.9 us |
| read 1 B at end of file | 5.6 us | 7.2 us | 9.3 us | 7.5 us |
| `lseek` + read 1 B | 19.0 us | 14.0 us | 27.3 us | 17.7 us |
| 4 KiB writes, 256 MiB | 553 MB/s | 451 MB/s | 370 MB/s | 375 MB/s |
| 4 KiB reads, 256 MiB | 242 MB/s | 467 MB/s | 269 MB/s | 423 MB/s |
| 1 MiB reads, 256 MiB | 6.1 GB/s | 5.8 GB/s | 8.5 GB/s | 10.5 GB/s |

A read that fills its buffer now costs one call, as `getppid` does; 4 KiB reads run at the
writes' speed. The load moves a figure by as much as Firefox's two `getppid` show. The fixture
passed with both reads, in both browsers.

Seen beside it, not this task's: `pwrite` of 1 byte to a file costs 12.6-13.8 us in Chrome, 18-21
in Firefox, with either read, where the audit measured 4.97 us on v0.1.9 and a 1-byte `write` to
`/dev/null` costs 5.6. The port's `pwrite_vectors` makes one `DOLLY_PROCESS_FD_PWRITE` call, so
the time is the kernel's write to a regular file; not looked into.

## Measurement plan for the round's images

In `system` on the images of the seed round that carries `a6851c84d`, both browsers:
`work/audit-1201-evidence/perf/bench.c`, `bench calls 100000` and `bench io 256 4096` (the
audit's method, `syscalls.mjs`): read 1 B of `/dev/zero` at a `getppid`'s cost, 4 KiB reads at
the writes' throughput. `test/process-browser.mjs` runs the fixture's new boundaries.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 5 December. An audit finding not taken up.
