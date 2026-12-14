# No Emscripten: the kernel built by Dolly's own compiler, with Dolly's own filesystem

- STATUS: OPEN
- PRIORITY: 600
- TAGS: core,kernel,bootstrap,filesystem,0.1.11

## The owner (15 December 2026)

"I absolutely want to remove it completely so the part about writing our own filesystem and
compiling the kernel in itself goes in as a high priority item. I want emscripten gone."

## Today

Emscripten builds only the kernel (`dist/dolly.wasm`, docs/sources.md's first row), in a
digest-pinned container (scripts/build.sh, toolchain/CMakeLists.txt). Inside the kernel are
Emscripten's libc and WasmFS: Dolly's shared in-memory filesystem is WasmFS, with
kernel/file-blocks.cpp as its backend. The kernel's own code is about 6,500 lines (kernel/), and it
calls emscripten_resize_heap, emscripten_notify_memory_growth, emscripten_atomic_notify and
wasmfs_create_root_dir directly, plus the link flags in toolchain/CMakeLists.txt (-sWASMFS,
-sSTANDALONE_WASM, -sIMPORTED_MEMORY, memory limits, exported functions).

## Goal

- The kernel compiled by Dolly's in-sandbox compiler (the seed's clang, wasm64), like every other
  program; no external toolchain left in the bootstrap (docs/sources.md and AGENTS.md's
  "Bootstrapping direction" updated).
- Dolly's own filesystem in the kernel in place of WasmFS: directories, files, links, metadata,
  descriptors, the file-blocks storage, snapshots (system-snapshot.c); small, typed, inspectable.
- The kernel's libc: Dolly's musl port or a minimal freestanding set, not Emscripten's.
- The machine ABI unchanged unless a change is a deliberate, versioned decision: the same imports and
  exports (abi/dolly-browser-0.wat), the same memory layout contract for the page.
- The bootstrap: the seed carries the kernel it was built with, as it carries the compiler; a round
  rebuilds the kernel inside Dolly and reaches a fixed point.

## Next

1. Design note here: what WasmFS and Emscripten's libc provide that the kernel uses (inventory from
   the link map and the code), the filesystem's shape, the libc choice, the build inside Dolly, the
   bootstrap and seed changes, the test plan (filesystem semantics, snapshots, every suite), what
   rebuilds and how many passes.
2. Prototype on a branch: the kernel built by Dolly's cc against the new filesystem, passing the core
   browser suite.
3. A core round of its own.

Step 5's Emscripten 7.0.4 upgrade is dropped: it fixes no known Dolly bug and this task removes
Emscripten.
