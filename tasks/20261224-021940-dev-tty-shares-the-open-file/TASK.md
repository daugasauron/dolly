# Opening /dev/tty gives the shell's own open file, so a program's O_NONBLOCK outlives it

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: audit,core,kernel,ports,parked

## State
Found by reading, 24 December 2026, at main e65e5edec (kernel, libc, include and abi are the same on round/0.1.12). Nothing is changed. The damage was measured on 13 October 2026 in 20261012-130814-tmux (closed), which went around it; the cause was left.

## The finding
On Linux an `open` makes a new open file with flags of its own. Here `path_open_packet` (`kernel/process-kernel.c:2353-2369`) answers `/dev/tty` and `/dev/stdin` with
`copy_descriptor`, a duplicate of the stream the process already stands on, and O_NONBLOCK is one flag a stream (`dolly_kernel_socket.nonblocking`, `process-kernel.h`). So
`open("/dev/tty", O_RDWR | O_NONBLOCK)`, which exists to leave the shell's terminal alone, makes it nonblocking for all programs on it, and it stays when the program has ended. Measured
then: `cat` afterwards ends with "cat: standard input: Resource temporarily unavailable". The access mode asked for is ignored too: O_RDONLY gives a descriptor that writes.

What works around it: libc has no `ttyname` any more (libuv would take this way for every program), so tmux carries two hunks that name `/dev/tty` themselves
(`demos/tmux/tmux-dolly.patch`), CPython states `ac_cv_func_ttyname_r=no`, and libuv keeps blocking writes on terminals. Only O_NONBLOCK needs to be apart; the bytes are rightly one stream.

## Ways to reconcile
1. Recommended: keep the open file's flags (access, O_NONBLOCK) in the kernel beside the stream rather than in it: a small counted record that `dup` and inheritance share and `open` makes new, for
   files as well, which have `description` numbers already (`dolly_kernel_descriptor`). `ttyname` can then answer `/dev/tty` and the workarounds go. Kernel, then libc: every image; a batch of its own weight.
2. State it in `docs/process-model.md`, which doesn't mention it today, and keep the workarounds.

## Done when
A fixture opens `/dev/tty` with O_NONBLOCK and exits; `cat` in the same shell waits for input, at the display's terminal and in a tmux pane.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
