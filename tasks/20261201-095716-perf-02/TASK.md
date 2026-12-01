# A read that fills its buffer makes a second kernel call: 4 KiB reads run at 415 MB/s, writes at 757

- STATUS: OPEN
- PRIORITY: 210
- TAGS: audit,performance,libc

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
