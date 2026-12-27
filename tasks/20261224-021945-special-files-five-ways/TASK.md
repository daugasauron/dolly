# The kernel recognises its own files in five ways, at every open, and they answer stat, ls and seek differently

- STATUS: CLOSED
- PRIORITY: 130
- TAGS: audit,core,kernel,cleanup,parked

## State
Found by reading, 24 December 2026, at main e65e5edec (kernel, libc, include and abi are the same on round/0.1.12). Nothing is changed. Read from the code, not run. The cost in microseconds is not measured.

## The finding
What the kernel answers itself in `/dev` and `/proc` is found by five separate pieces of `kernel/process-kernel.c`: `process_list_file` (1218), `memory_file` (1286), `device_open` with
`device_nodes` and each module's `open_node` (251), `standard_stream` (859), `controlling_terminal` (872), and by path text `kernel_link` (1378) for readlink alone.

- **Cost.** `path_open_packet` asks them all for every ordinary file: five `fstat` and three walks of a path (`/proc/processes`, `/proc/memory`, `/dev/tty`), each walk allocating two PATH_MAX buffers. The
  file's own open is one walk. A module that has files (`aretha@0`) adds its own search. Opening is one of the calls 20261224-020030-system-call-cost finds slow (15 us).
- **Twice the same code.** `open_process_list` and `open_memory_list` share all but their lines: make a pipe, place it, fill it, release both ends, answer.
- **Answers that disagree.** `stat` of `/proc/processes` says a regular file of size 0; `fstat` after opening says a FIFO; `lseek` fails ESPIPE. A program that reads `st_size` bytes gets nothing, one that maps it ENODEV.
  `/proc/self/exe` and `/proc/PID/cwd` answer `readlink` only with those very letters; `stat`, `open` and `ls -l` of them say ENOENT, and `/proc/1/../1/cwd` too. `ls /proc` shows no process.
- **Two formats.** `/proc/processes` is columns without a header; `/proc/memory` mixes named lines with lines that start with a PID. The parsers are written by hand in
  `demos/tmux/osdep-dolly.c`, `demos/landing/home.c`, `demos/desktop/system-monitor` and the `ps` tool.

20261224-020038 (start times), 020039 (pipes) and 020032 (watching files) each ask for more such files. As it is each adds a sixth, seventh and eighth way.

## Ways to reconcile
1. Recommended: a node kind of its own in `kernel/fs.c` (which has DEVICE already) that holds a small number: which file it is. `open` learns the kind from the node it just walked to, with no other lookup; one table
   maps the number to a function (a module's stream, the process's descriptor 0-2, its terminal, or "write the text now"). The snapshot is held as a file's bytes, so size, seek and `fstat` agree.
   `/proc/PID` stays readlink-only until someone needs more. Kernel, no contract change: every image. Do it before or with the first of the three tasks above.
2. Only merge the two list functions and test `S_ISCHR` or an empty regular file first, so an ordinary open pays one `fstat`. Ten lines.

## Done when
An open of an ordinary file makes no lookup but its own; `stat` and `fstat` of `/proc/memory` name the same type; a new `/proc` file is one table row and one function.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
