# Kernel

`dist/dolly.wasm`: one Wasm module in the runtime Worker that owns all mutable
state of a session. Processes reach it only through packets; the page reaches
it only through the kernel's exports and mailboxes.

```mermaid
flowchart LR
  subgraph K["Kernel memory"]
    FS["Files<br/>WasmFS in 1 MiB blocks"]
    FD["Descriptors and open files"]
    PR["Processes, signals, locks"]
    PI["Pipes, sockets, pseudo-terminals"]
    T["Boot terminal"]
  end
  P["Process packets"] --> D["dolly_process_dispatch"] --> FD & PR & PI
  FD --> FS
  T --> DISP["display@0 / input@0"]
```

| Part | Code |
| --- | --- |
| Boot, the boot terminal, kernel exports | [`kernel/dolly.c`](../kernel/dolly.c) |
| Process operations: files, spawn, wait, signals, locks | [`kernel/process-kernel.c`](../kernel/process-kernel.c) |
| Pseudo-terminals | [`kernel/pty.c`](../kernel/pty.c) |
| File bytes in blocks; `ENOSPC` instead of an abort | [`kernel/file-blocks.cpp`](../kernel/file-blocks.cpp) |
| Restoring an image's snapshot | [`kernel/system-snapshot.c`](../kernel/system-snapshot.c) |
| A device leased to one process (gpu, audio) | [`kernel/device-lease.c`](../kernel/device-lease.c) |
| What Emscripten's libc asks of a host, answered from Dolly's imports | [`kernel/libc-host.c`](../kernel/libc-host.c) |
| A module's operations: its table entry | [`kernel/process-kernel.h`](../kernel/process-kernel.h), `host/NAME/kernel.c` |

## Files

- One filesystem, in kernel memory. Browser storage holds only image
  snapshots, packs and saved sessions.
- A write memory cannot hold fails with `ENOSPC`; 128 MiB stays free for the
  kernel itself.
- An image's files are dated 1980-01-02 at each boot, so make never rebuilds
  them.

| Path | |
| --- | --- |
| `/bin`, `/usr/bin` | Slop, commands, tools |
| `/usr/include`, `/usr/lib` | Headers and libraries |
| `/etc/dolly` | The image's identity, ENTRY, enabled modules |
| `/home/dolly` | `HOME` |
| `/workspace` | Where ENTRY starts |
| `/tmp`, `/run` | Scratch, never saved |
| `/proc/processes`, `/proc/memory` | The process table, memory |

## A call

1. The process's Worker copies the packet into its mailbox (1 MiB, in kernel
   memory) and rings its doorbell.
2. The supervisor calls `dolly_process_dispatch`.
3. The kernel answers, or parks the call (a read of an empty pipe, a `wait`)
   and wakes it when it can.

Only the dispatch is serial; processes run in parallel.

## Not here

The kernel links no module but through the table in
[`process-kernel.h`](../kernel/process-kernel.h): a module adds its
operations without the kernel naming it ([host modules](host-modules.md)).
