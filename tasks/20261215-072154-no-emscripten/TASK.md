# No Emscripten: the kernel built by Dolly's own compiler, with Dolly's own filesystem

- STATUS: CLOSED
- PRIORITY: 600
- TAGS: core,kernel,bootstrap,filesystem,0.1.11

## State (18 December 2026, 05:00)

Step 2 is in main: the core round's verdict passed on 8167f3756 (round/seed-10, every image rebuilt
on the kernel Dolly's own compiler built, with kernel/fs.c), merged --no-ff (ede63fca2). Left: step
3's Zig `-U__EMSCRIPTEN__` (after Zig 0.17.1's patches), then Emscripten's upstreams entry.

## State (17 December 2026, 05:05)

Step 2 (kernel/fs.c, sys.c, malloc.c, the kernel built without emcc) is in round/seed-10, not yet in
main; round 16 found one gap in it (a program's files were made 0777: zsh's build hung) and fixed it
there (fix/round16-source ee59be6fa, the umask WasmFS had). Round 16's third run (from 04:38) builds
every image on it; close the steps it covers on its verdict.

## State (16 December 2026, night): step 3 brought up; wasm-sse on SIMDe

Branch `bringup/kernel-11q-seeds` (work/lanea-kfs): round 11q's e95ce592b with steps 2 and 3
merged (host/runtime/module.json: window-system's windows.c kept beside fs.c, sys.c and malloc.c;
it uses only POSIX calls), 11q's recipe pins merged in, then:

- The kernel built by Dolly's own compiler: llvm-cc built cc with `--dolly-kernel` (475 s, 11q's
  llvm-build), and the kernel image linked the kernel with it (27 s). Against the container's
  build-kernel.sh of the same sources: the same 583 functions, imports and exports, code 3.2 KB
  larger (Clang 24 inside Dolly). Served by build.sh with no container, it passes the ABI checks,
  leaves the image build id as it was, and passed libc, core, process, shell, session-save,
  sockets, pty, slop, dso, stack, terminal, image and fs-growth, headless in both browsers.
  Fixed on the way: the kernel's staging took build/generated whole (a demo's libuv path did not
  fit tar), cc takes no -fsyntax-only (the contract check compiles to an object), README.md lacked
  the kernel image.
- The seeds, pinned by the round's own scripts: the compiler that has `--dolly-kernel`
  (.cache/dolly-seed-compiler-a67118aa...tar) and its kernel (.cache/dolly-seed-kernel-fc4949f1...
  wasm). A round's images stage needs that compiler to build the kernel image, so this is a seed
  change: the next round builds every image, and its compiler stage pins both until they hold.
- wasm-sse is SIMDe 0.8.2 under x86's header names, and `DOLLY_EMSCRIPTEN_*` is gone (the
  last reader). wasm-sse, slopyard-box3d and xonotic-engine build; left for after round 11q:
  Ladybird's Skia build, the three apps' GPU tests, and Skia's frame time against Emscripten's
  headers.
- Left of the task: Zig's `-U__EMSCRIPTEN__` (after upgrade step 5's Zig 0.17.1 patches), then
  Emscripten's upstreams entry goes.

## State (15 December 2026, evening): step 2 builds, boots and passes the tests below

Branch `proto/kernel-fs` (lane A's work/lanea-kfs, off proto/no-emscripten; local, not pushed).
The kernel no longer has Emscripten's libc, WasmFS, kernel/file-blocks.cpp or kernel/libc-host.c,
and no emcc builds it:

- `kernel/fs.c` (about 1,200 lines of C): the filesystem, as the file system calls of musl's port
  (`__dolly_sys_openat`, `getdents64`, `renameat2`, ...), with file-blocks.cpp's blocks, ENOSPC
  reserve and versions, its ordered, indexed directories, the input images, the devices and a
  descriptor table of its own; `dolly_fs_version`, `dolly_fs_block`, `dolly_fs_input_file` and
  `dolly_kernel_file_bytes` as before.
- `kernel/sys.c`: the clocks and entropy over the browser imports, the heap's break through
  `dolly_memory_grow`, stubs for what the linked libc reaches (locks never wait, no signals), and
  `_initialize` (TLS, `__init_libc`, the root, the constructors). `kernel/malloc.c`: dlmalloc
  with mallinfo for the files' memory check.
- The kernel's libc is the processes' libc.a built by the container's clang from
  build/libc-source (libc/config.mak), without src/dolly, its sbrk and its allocator.
  `scripts/build-kernel.sh` compiles and links with the container's clang and wasm-ld (still
  Emscripten's compiler-rt builtins); toolchain/CMakeLists.txt is gone.
- `emscripten_atomic_notify` is `dolly_kernel_notify` (process-kernel.h), a builtin.
- Workarounds gone from process-kernel.c, since fs.c does as Linux does: hard links (EPERM),
  rename of a dot, a trailing slash (a link and a slash remove or move no directory), O_TRUNC's
  modification time, creation through a dangling link, truncation through a read-only
  descriptor, and utimensat's change time (`dolly_fs_status_changed`). Kept: the socket node (an
  empty file with the sticky bit), since a session's capture and restore know no socket kind.
- test/fixtures/libc/directories.c and files.c check those cases.

The kernel is 263 KB (Emscripten's 256 KB), has exactly the browser contract's imports and
implements the plugin contract. The image build ID does not change (62f687b9...): every image is
reused, and the seed's bytes are the same (scripts/core-impact.sh says "two rounds" by its paths,
toolchain/ and build.sh; measured, nothing rebuilds).

Tested on round 11p's images, headless, Chrome and Firefox each (logs in
work/evidence-2026-12-15/no-emscripten/step2/):

- Without the workarounds (3f9a3bb5d and 27dd9f4c4): libc (with the new cases), core, process,
  shell, session-save, session-times, session-unsaved, snapshot-stream, sockets, pty, slop, image,
  image-input, dso, stack, ending, display, display-cursor, input-keys and terminal passed.
  terminal failed once in Firefox ("terminal selection reset" timed out) at a load average of
  about 240, then passed three times alone.
- On the final kernel (012cb5393, the processes' libc.a whole), at a load of 3: fs-growth (ENOSPC
  at 16 GiB), session-large-file, process-memory and image-inventory passed. Before, with the
  workarounds (a517d9d79), fs-growth had passed too; between, the host's OOM killer took it once
  at a load of 371.

For step 3 (the kernel linked inside Dolly): the kernel links the processes' libc.a as it is, so
the seed needs no second libc. Its process layer (src/dolly) stays out because the kernel defines
first what would pull it in: the system calls (fs.c, sys.c), the allocator (malloc.c) and exit and
_Exit, which musl's start names (an exit that traps; the kernel never exits). Checked with
wasm-ld's --why-extract: no src/dolly member, sbrk or dlmalloc member is extracted, the kernel
has exactly the browser contract's imports, and core and libc pass (scripts/build-kernel.sh now
links build/libc-source/lib/libc.a). Step 3 is then the compiler's `--dolly-kernel` link mode,
Dollyfile-kernel and the seed's kernel pin.
Not done from the design: process descriptors still hold
kernel descriptors and readdir still goes through a `DIR *`; fs.c's table makes that work as
WasmFS's did, and nothing measured asks for more.

Step 3 (proto/kernel-fs after proto/kernel-fs-step2), written, not built:

- cc's `--dolly-kernel` (b47ab9e78); Dollyfile-kernel and its staging, default/kernel.tar, which
  also carries build/process-abi-check.c: the recipe checks the libc's error numbers first.
- scripts/pin-seed-kernel.mjs: the kernel image's /usr/lib/dolly/kernel.wasm into
  .cache/dolly-seed-kernel-SHA256.wasm and `DOLLY_SEED_KERNEL_URL`/`_SHA256` in
  config/source-pins.sh, as pin-seed-compiler.mjs pins the compiler.
- scripts/build.sh serves the seed's kernel as dist/dolly.wasm and runs no container:
  scripts/build-kernel.sh and `DOLLY_EMSDK_IMAGE` go. scripts/round.sh's compiler stage pins the
  kernel with the compilers and fails when it changed (the fixed point); the release check
  requires its asset. docs/sources.md loses its last kernel row; AGENTS.md says the seed's kernel
  is built inside Dolly too.

To bring it up, once: in proto/kernel-fs-step2's tree (its build.sh still links the kernel in the
container), build the compiler with `--dolly-kernel` and the kernel image, then run
scripts/pin-seed-kernel.mjs with the two empty `DOLLY_SEED_KERNEL_*` lines this branch adds; from
then on this branch's build.sh serves that kernel. Check that kernel against step 2's tests and
against build-kernel.sh's (the same sources and libc: the same functions, maybe other bytes).

The last of Emscripten, after step 3 (lane A, 15 December 2026; read, not built):

1. Zig's LLVM build (demos/zig) installs 35 of Emscripten's API headers (emscripten.h,
   version.h, html5.h, ...) at /usr/include/wasm64-emscripten/emscripten, its libc.txt's
   `sys_include_dir`, staged as zig-llvm/emscripten-headers.tar from
   `.cache/emscripten/sysroot/include/emscripten`: the emsdk container's cache, which nothing
   fills once build.sh runs no container. Why (97dd2fa61): Zig compiles C for its
   `wasm64-emscripten` target, for which Clang defines `__EMSCRIPTEN__`, and Dear ImGui's
   imgui_demo.cpp, which Ghostty's GTK build fetches, includes `<emscripten/version.h>` under
   that macro for its About window. Nothing of Zig's own includes them (none of Zig 0.17.0's
   lib/ or src/), Zig bundles no Emscripten headers (lib/libc/include has wasm-wasi-musl only),
   and Dolly's musl cannot stand in: they are Emscripten's API, not a libc's. Fix: Zig's patch
   gives C compiled for that target `-U__EMSCRIPTEN__`, beside the `-fno-builtin-printf` flags it
   adds there already: Zig's C then sees what Dolly's cc gives (`__dolly__`, `__wasm__`) and no
   Emscripten, imgui's demo takes its generic path, and emscripten-headers.tar, its FOLDER and
   `sys_include_dir` go (libc.txt names /usr/include for both). Check: zig-llvm, ghostty-gtk,
   cyndi, amy-gui and system-monitor build and pass their tests (C keyed on `__EMSCRIPTEN__` in
   their dependencies, highway's and simdutf's among them, takes its generic path, which is what
   Dolly's libc serves).
2. wasm-sse (demos/tools): Emscripten's seven SSE-to-Wasm-SIMD headers (xmmintrin.h to
   immintrin.h) from the Emscripten source checkout, for Box3D (slopyard), DarkPlaces (xonotic)
   and Skia (ladybird): Emscripten's library code, not its toolchain, and the last reader of the
   `DOLLY_EMSCRIPTEN_*` pin. SIMDe (SIMD Everywhere, MIT) implements those intrinsics over Wasm
   SIMD; a wasm-sse of its headers, with an xmmintrin.h and its kin that include them
   (`SIMDE_ENABLE_NATIVE_ALIASES`), lets the pin and its upstreams entry go. Check: the three
   apps build and pass their tests.

Then `DOLLY_EMSCRIPTEN_*` and Emscripten's upstreams entry go. (`DOLLY_EMSCRIPTEN_SPARSE` named
libc++, libc++abi, libunwind and llvm-libc for llvm-runtimes, which is gone: it names only
wasm-sse's system/include/compat now, ee7f99280 on step 2's branch.) Both approved by the
coordinator as the task's last step, after step 3's bring-up; Zig's after upgrade step 5, which
renames its patches for Zig 0.17.1.

What is left of the word then (`git grep -i emscripten`, tasks and the changelog aside; read on
15 December): no toolchain, header or library of Emscripten's, only names.

- Zig's and Rust's target: Zig's OS tag `.emscripten` (`wasm64-emscripten`) and Rust's
  `wasm64-unknown-emscripten`, in their patches (config/zig-*-dolly-native.patch,
  demos/zig, demos/rust, config/ghostty-dolly.patch) and recipes: neither language has a Dolly
  OS, and the patches make that target Dolly's (musl's calls, cc's link). A Wasm object carries
  no triple (measured: an object Clang compiles for wasm64-unknown-emscripten holds no
  "emscripten" string; its producers and target_features sections name Clang and features) and cc stamps what it links as a
  Dolly program, so nothing built carries the name; it matters only as a name. Giving Zig and
  Rust an OS of Dolly's own would be ports of their own (std and the libc crate), not this task.
- `__EMSCRIPTEN__` (49 in demos), `emscripten_futex_*`, `emscripten_old_stat_abi`,
  `emscripten_return_address`: upstream code's own branches and Rust's libc crate, which the
  ports patch or answer (libffi's recipe turns `__EMSCRIPTEN__` into `__dolly__`).
- config/zig-0.17.0-dolly-native.patch says "WasmFS" in a comment (O_PATH): stale once step 2
  lands; to say with Zig 0.17.1's patch (step 5).

Step 1, before it: prototype step 1 is done on branch `proto/no-emscripten` (lane A's work/lanea-up3, local, not
pushed): `scripts/wat.mjs` (90652cd13) assembles the 29 contracts, the 8 test fixtures and the
19 dso cases byte for byte as the container's wasm-as did (compared against round 11p's
build/*.wasm), and build.sh and host/dso/fixtures.mjs no longer run the container for them. A
build:runtime with it (lane A's work/lanea-pkg-build) wrote 54 build/*.wasm identical to before
and the same image and runtime build IDs (62f687b9..., 28df1548...), in 21 s. The container
still compiles the kernel and checks build/process-abi-check.c.

## The owner (15 December 2026)

"I absolutely want to remove it completely so the part about writing our own filesystem and
compiling the kernel in itself goes in as a high priority item. I want emscripten gone."
Later that day: "boring stuff needs to get done also and things like removing emscripten is
important."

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

## Design note (lane A, 15 December 2026)

Facts are from main e863b0b69 and round 11p's kernel (`work/night-1201/dist/dolly.wasm`); the
inventory files are in `work/evidence-2026-12-15/no-emscripten/` (`functions.txt`, `sizes.jsonl`
from the kernel's name section; `undefined.txt`, `defined.txt`, `external.syms` from the 25
kernel sources compiled alone in the pinned container and read with llvm-nm).

### 1. What Emscripten gives the kernel today

The kernel imports only `env.*` (13 functions and the memory): libc-host.c already answers what
Emscripten's libc asks of a host. Its 523 defined functions, 205,054 code bytes:

| Origin | Functions | Code bytes | |
| --- | ---: | ---: | ---: |
| The kernel's own C (kernel/, host/*/kernel.c) | 198 | 94,876 | 46.3% |
| WasmFS (syscalls, paths, file table, memory backend, special files) | 122 | 53,897 | 26.3% |
| Emscripten's libc (stdio, printf, strings, POSIX file calls, env) | 104 | 30,365 | 14.8% |
| kernel/file-blocks.cpp (Dolly's WasmFS backend) | 55 | 12,609 | 6.1% |
| libc++abi, libc++ (WasmFS and the backend are C++) | 35 | 8,543 | 4.1% |
| dlmalloc, sbrk | 7 | 4,578 | 2.2% |
| compiler-rt | 2 | 186 | 0.1% |

Direct uses in the kernel's code:

- `emscripten_atomic_notify`, 9 sites in 8 files: an inline wrapper of
  `__builtin_wasm_memory_atomic_notify`, so a header change.
- libc-host.c: `__wrap_emscripten_resize_heap` (growth through `dolly_memory_grow`),
  `emscripten_notify_memory_growth`, `imported__wasi_fd_write`/`_read` (boot text), and the
  `__wasi_clock_*`, `__wasi_random_get`, `__wasi_environ_*` Emscripten's libc calls.
- file-blocks.cpp: the WasmFS C++ API (`wasmfs_create_root_dir`, `Backend`, `DataFile`,
  `Directory`, `FileTable`, `path::`), `mallinfo` and `sbrk` for its memory check.
- The link: `-sWASMFS -sSTANDALONE_WASM -sIMPORTED_MEMORY` (64 MiB to 16 GiB, shared),
  `-sSTACK_SIZE=16777216`, `--no-entry`, `--export-table --growable-table`,
  `--export=__stack_pointer`, `--wrap=emscripten_resize_heap`, the exports
  `scripts/dolly-abi.mjs emit-emscripten-exports` lists (`_initialize` among them).

Everything else goes through POSIX: the kernel calls 45 file functions, all of which end in
WasmFS (`open`, `openat`, `read`, `write`, `pread`, `pwrite`, `lseek`, `close`, `dup`, `dup2`,
`fcntl`, `fstat`, `fstatat`, `stat`, `lstat`, `mkdir`, `mkdirat`, `rmdir`, `unlink`,
`unlinkat`, `rename`, `renameat`, `linkat`, `symlink`, `symlinkat`, `readlink`, `readlinkat`,
`realpath`, `opendir`, `fdopendir`, `readdir`, `rewinddir`, `seekdir`, `telldir`, `closedir`,
`scandir`, `ftruncate`, `futimens`, `utimensat`, `fchmod`, `fsync`, `chdir`, `fchdir`,
`getcwd`, `mkstemp`; and it exports stdio's `fopen`, `fread`, `fseek`, `ftell`, `fclose` to the
display plugin), and the rest of its libc is pure: strings, `snprintf`/`fiprintf`, `qsort`,
`bsearch`, `strtol`, `strerror`, `getenv`/`setenv`/`environ`, `malloc` and its kin, `clock_gettime`/`getres`,
`getentropy`, `abort`, `__assert_fail`. Process descriptors hold kernel descriptors (WasmFS's
file table) and a `DIR *`; the display plugin's contract (abi/dolly-kernel-plugin-0.wat) imports
23 libc functions from the kernel by name.

The container does three more jobs in scripts/build.sh: Binaryen's `wasm-as` assembles the 29
WAT contracts, 7 process fixtures and the dso fixtures (the contracts and process fixtures use
494 `i32.const`, 75 `i64.const`, 26 `call`, 20 `local.get` and 19 other instructions once or a
few times: a small subset); clang checks
build/process-abi-check.c against the libc's headers; and `emcmake`/`cmake` drive the link.

process-kernel.c works around seven WasmFS behaviours that a filesystem of Dolly's own does as
POSIX does: no hard links (EMLINK, mapped to EPERM), `rename("dir/.")` allowed, `name/`
resolved as `name`, `O_TRUNC` and `ftruncate` keep the modification time, no creation through a
dangling symlink, truncation through a read-only descriptor, no socket node (an empty file with
the sticky bit, process-kernel.h).

### 2. The filesystem

`kernel/fs.c` (C, no C++): one tree in kernel memory, its operations shaped as the syscalls
musl's port names (`openat`, `newfstatat`, `getdents64`, `renameat2`, `linkat`, `utimensat`,
...), with Linux's semantics and errors. The parts:

- Nodes: directory, regular file, symbolic link, socket, device (`/dev/null`, `/dev/zero`,
  the terminal's `dolly-stdout`, `dolly-stderr`, `tty`), and a build's input image (bytes in
  the Worker, read a window at a time; today's `InputFile`). Each has an inode number, a link
  count, size, modification and change times (an image's files dated 1980-01-02 as now), and a
  bytes version (`dolly_fs_version`, renewed by every write and size change).
- File bytes in 1 MiB blocks, the last growing by doubling, `ENOSPC` with 128 MiB kept for the
  kernel: file-blocks.cpp's `BlockFile`, ported to C. `dolly_fs_block` keeps giving the
  supervisor an executable's blocks.
- Directories keep entries in creation order with an index by name, as file-blocks.cpp's
  `BlockDirectory` does: `readdir`, and the images and sessions made from it, list as today,
  and a lookup costs the same among 40,000 entries.
- Open file descriptions: node, offset, status flags, a count. Process descriptors point at
  them directly; the kernel's second descriptor table (WasmFS's) and the `DIR *` go.
- Paths: `*at` with a directory, `.` and `..`, symbolic links to a depth of 40 (`ELOOP`),
  trailing slashes, `O_NOFOLLOW`, `O_DIRECTORY`, `O_CREAT|O_EXCL`, `AT_SYMLINK_NOFOLLOW`,
  `AT_REMOVEDIR`, `RENAME_NOREPLACE`.
- No permission bits, as decided on 14 October: `stat` reports the modes it reports today,
  `chmod` changes nothing.
- Hard links: the seven workarounds go, but hard links stay refused (`EPERM`) in the first
  version: the snapshot records (fs-record.h) have no link kind, and a capture would split them.
  A link kind is a later, versioned change of abi/dolly-image-0.wat.
- Snapshots: system-snapshot.c (an image's records into the tree) and host/snapshot/kernel.c
  (a session's tree into records) keep the record format and may keep their POSIX calls through
  the libc, or call fs.c directly where that is shorter. `/proc/processes` and `/proc/memory`
  stay files whose opens the kernel answers.

Size: WasmFS and the backend are 66,506 code bytes plus 8,543 of C++ runtime; fs.c should be
1,500 to 2,000 lines of C. It is the largest part of the work.

### 3. The libc

Dolly's musl port, the one every process links, with a kernel layer in place of the process
contract's. musl's calls go to `__dolly_sys_NAME` (libc/musl/arch/dolly/syscall_arch.h, folded at
compile time); for processes those are libc/musl/src/dolly/, over `dolly_process_0.call`. For
the kernel, `kernel/sys.c` defines the ones the kernel's libc functions reach (about 35: the file
calls into fs.c, `clock_gettime`/`getres` over `dolly_clock_*`, `getrandom` over `dolly_entropy`,
writes to descriptors 1 and 2 over `dolly_bootstrap_write_bytes`), and a kernel `sbrk` grows
memory through `dolly_memory_grow`, never `memory.grow` (host/runtime/runtime.mjs says why).
The kernel's libc is the process libc.a without its src/dolly members, plus sys.c, a start
(`_initialize`: TLS, then constructors) and dlmalloc, which has `mallinfo` for the files'
memory check. One libc source for programs and kernel; the kernel keeps its POSIX code, the
display plugin its 23 imports. A freestanding subset was the other choice: less libc, but every
file call in process-kernel.c, system-snapshot.c and the snapshot module rewritten.

### 4. The build inside Dolly, and the bootstrap

- `Dollyfile-kernel` (core): compiles kernel/, host/*/kernel.c and fs.c with the image's cc and
  links `/usr/lib/dolly/kernel.wasm` (EXPORTS) from them and the kernel libc. Its inputs are
  sources and what build.sh generates on the host (build/include, build/generated, the export
  list).
- programs/compiler.cpp gains `--dolly-kernel`, as it has `--dolly-kernel-plugin`: a module with
  the memory imported and shared (64 MiB to 16 GiB), a 16 MiB stack, the table exported and
  growable, `__stack_pointer` exported, no entry, the given exports, and no process stamp. Its
  checks stay scripts/dolly-abi.mjs's (`validate-runtime`, `validate-browser`).
- scripts/build.sh runs no container: `scripts/wat.mjs`, a WAT assembler for the subset the
  contracts and fixtures use, replaces `wasm-as` (contract digests are over the parsed imports
  and exports, not bytes: a test compares both assemblers' interfaces once); the
  process-abi-check moves into the kernel recipe; the kernel comes from the seed or from the
  kernel image.
- The seed carries the kernel it was built with (`DOLLY_SEED_KERNEL_*`, in the release beside
  the compiler). A round boots the seed's kernel, builds `kernel` first, then serves that kernel
  for every later image and every test; at its end the new kernel is pinned as the next seed's.
  The kernel's bytes depend on the compiler, the libc and its source, not on the kernel the
  build ran on, so it is at its fixed point when the compiler is: the round compares the kernel
  it built with the seed's, as it compares the compiler.
- The image build ID keeps leaving the kernel out (docs/sources.md): the seed's kernel is
  pinned apart from what that ID covers, so a kernel-only change still reuses every image.
- Iteration: the kernel's recipe is about 25 C files and a link, in Chrome or in a Donna
  session (wasmtime); the prototype measures it against build:runtime's container build.
- docs/sources.md loses its first bootstrap exception; AGENTS.md's "Bootstrapping direction"
  drops "An external toolchain builds the kernel alone".

### 5. What rebuilds

- fs.c, sys.c and the kernel libc: the kernel alone. Images are reused; saved sessions need the
  new runtime build ID, as after any kernel change.
- `--dolly-kernel` in programs/compiler.cpp: the seed compiler, so every image, in two passes
  (the compiler's fixed point), as any driver change.
- The seed's new kernel pin: none of the images.
- Batched with upgrade steps 4 and 5 (every image, two passes for mimalloc): still two passes.

### 6. Test plan

- The filesystem's semantics: a C program run in Dolly (test/fixtures/fs-semantics.c, through
  core-browser) asserting each case of section 2, the seven workarounds' cases among them;
  the libc's cases, process, shell, fs-growth (ENOSPC, 16 GiB of appends), the session tests
  (save, restore, large file, times), snapshot-stream and image-inventory for the records.
- The kernel's contracts: dolly.artifacts.mjs and the exact import and export checks, unchanged.
- The build: the kernel built twice from one seed gives the same bytes.
- The round: every suite and the GPU stage, on the kernel the round built.

### 7. Prototype plan

1. `scripts/wat.mjs` and its interface test; build.sh assembles without the container. Lands
   alone: no image rebuilds.
2. fs.c, sys.c, the kernel start and libc, linked at first by the pinned container's clang and
   wasm-ld (no emcc, no WasmFS, no Emscripten libc): the fastest loop, the whole browser suite
   against it. process-kernel.c loses the workarounds and the `DIR *`. Done when core-browser,
   process, shell, fs-growth and the session tests pass in both browsers.
3. `--dolly-kernel` and `Dollyfile-kernel`; the seed kernel pin; build.sh without the
   container's link. Done when a kernel built inside Dolly passes step 2's tests.
4. The core round (two passes), alone or with steps 4 and 5.

## Closed (18 December 2026, 18:59)

Done in part: step 2 is in main (the kernel by Dolly's compiler, its own filesystem). Left, not planned now: Zig's -U__EMSCRIPTEN__ after Zig 0.17.1's patches, then Emscripten's upstreams entry.
