# Architecture

Three layers in one tab. Programs hold nothing of the browser; the kernel holds
every piece of shared state; trusted page code is the only way out.

```mermaid
flowchart TB
  subgraph W["Process Workers: one private wasm64 memory each"]
    P1["sh"] & P2["cc"] & P3["python"]
  end
  subgraph R["Runtime Worker"]
    K["Kernel (dolly.wasm)<br/>files · descriptors · pipes · processes · terminal"]
  end
  subgraph B["Page: trusted JavaScript"]
    H["Host modules<br/>display · input · http · gpu · …"]
    N["HTTP broker + policy"]
  end
  W -- "dolly_process_0.call" --> K
  K -- "imports and mailboxes" --> H
  H --> N --> X(("network"))
```

| Layer | What it is | Code | Doc |
| --- | --- | --- | --- |
| Programs | C, C++, Zig, Rust, Go… built for `wasm64-unknown-dolly` | [`libc/`](../libc/prepare.sh) | [processes](process-model.md) |
| Kernel | WasmFS in memory, descriptors, processes, terminal | [`kernel/`](../kernel/process-kernel.c) | [kernel](kernel.md) |
| Host modules | One bridge each to a browser capability | [`host/`](../host/README.md) | [host modules](host-modules.md) |
| Page | Boots an image, owns the Workers and the broker | [`page/`](../page/browser.mjs) | [boundary](browser-boundary.md) |

## Boot

```mermaid
flowchart LR
  A["boot(element, options)"] --> B["registry: the page's modules"]
  B --> C["runtime Worker: kernel + modules"]
  C --> D["image snapshot<br/>streamed from packs"]
  D --> E["ENTRY: the image's program"]
```

[`page/browser.mjs`](../page/browser.mjs) `boot()` →
[`page/runtime-worker.mjs`](../page/runtime-worker.mjs) →
[`page/worker-image.mjs`](../page/worker-image.mjs).
An image boots from its sealed snapshot; nothing is compiled.

## A system call

```mermaid
sequenceDiagram
  participant P as Program
  participant W as Its Worker
  participant S as Supervisor
  participant K as Kernel
  P->>W: read(fd, buf, n) via libc
  W->>K: copy packet to its mailbox, ring the doorbell
  S->>K: dolly_process_dispatch
  K-->>W: reply (or park until ready)
  W-->>P: bytes, or -errno
```

One import, bounded packets, no pointers across memories
([`process.h`](../include/dolly/process.h)).

## Where things live

| Directory | |
| --- | --- |
| `kernel/` | The Wasm kernel |
| `libc/` | What every program links: musl with Dolly's port (system calls as process operations, signals, mmap) |
| `host/NAME/` | A host module: manifest, JS provider, contract, header, kernel C, client |
| `page/` | Trusted page and Worker code `boot()` loads |
| `site/` | The site's own: routes, image builder, sessions |
| `programs/` | Slop, core commands, the compiler driver, the Dollyfile engine |
| `abi/` | Exact Wasm contracts ([abi](../abi/README.md)) |
| `Dollyfile*` | Core recipes ([Dollyfile](dollyfile.md)) |
| `demos/` | Everything else; the core never depends on it |

Rules: [AGENTS.md](../AGENTS.md).
