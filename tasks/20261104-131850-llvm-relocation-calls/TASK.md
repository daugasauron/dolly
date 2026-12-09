# LLVM's wasm object writer makes three kernel calls per relocation

- STATUS: CLOSED
- PRIORITY: 180
- TAGS: performance,llvm,kernel,iteration

## State, 5 December 2026

cc's half is done, on main since `fix/compiler-batch` (merged for 0.1.8): the driver gives Clang
an output backend of its own (`MemoryOutputBackend`, `programs/compiler.cpp:736`) whose files are
streams into memory, written to the file once when Clang keeps them, without a patch to LLVM.
Measured on 18 November (`cc -O2 -c big.c`, 4,000 functions; `build/agent/count-probe.mjs` of
`work/compiler`): the compiler process made 79,950 `FD_SEEK` and 40,357 `FD_WRITE` before, 2 and
95 after, in Chromium and Firefox; 11.3 to 16.9 s became 9.0 to 11.4 s in Chromium, 15.1 to
20.1 s became 10.1 to 15.5 s in Firefox. The object's bytes are the same: `llvm-cc`'s recipe
compares them, and every round since passed it (round 5's `round-seed5-images-1.log`).

Left: Zig's half. Its LLVM backend writes through Zig's own `raw_fd_ostream`
(`ZigLLVMTargetMachineEmitToFile`, `src/zig_llvm.cpp`); no patch in `demos/zig/` touches it.
A patch there (or to LLVM 22's `raw_fd_ostream`), proved by a `zig-llvm-build` and the zig demo's
`zig build` counted before and after in both browsers.

## Found (2026-11-16, the audit)

The build-time audit counts this among a compile's costs (`tasks/20261116-140603-buildtime-00`).

Found measuring `zig build` (`tasks/20261103-102041-zig017`, section "zig build's first run";
evidence under `build/zigperf-evidence/` of `work/zigperf`, 2026-11-04).

LLVM writes a WebAssembly object's sections, then patches every relocation into the file:
`WasmObjectWriter::applyRelocations` calls `raw_pwrite_stream::pwrite` once per relocation, and
`raw_fd_ostream::pwrite_impl` is `lseek`, `write`, `lseek` (`llvm/lib/Support/raw_ostream.cpp`).
Natively that is cheap; in Dolly each is a kernel call. Zig's LLVM backend writes its objects this
way (`ZigLLVMTargetMachineEmitToFile` hands LLVM a `raw_fd_ostream`), and natively so does Clang
behind `zig cc`.

- Calls per object, counted natively with `strace -c` (host Zig 0.17, LLVM 22): `zig build-obj
  hello.zig -target wasm64-emscripten` (the zig demo test's program, Debug): 63,294 `lseek` and
  31,970 `write`; Zig 0.17's maker for wasm64, ReleaseSafe: 190,946 and 96,801; SQLite's
  `sqlite3.c` (`zig cc -target wasm32-wasi -c`): 698,881 and 353,099 at `-O0`, 258,589 and
  130,259 at `-O2`.
- Cost per call in a `default` session (`bench.c`, 100,000 calls, `-O2`): `lseek` 10.7 µs and the
  writer's three calls 34 µs in Chromium 156; 21 µs and 63 µs in Firefox 155 (native: 0.06 µs and
  0.6 µs).
- Dolly's own `cc` does it too, so every image build pays it. Counted per process in a session
  (Chromium, 2026-11-05, a count by operation in `src/process-supervisor.mjs`'s message handler,
  printed at exit and not committed): `cc -O2 -c big.c` of a generated file of 4,000 small
  functions (`native/gen.sh`), 4.5 s, made 104,008 `FD_SEEK` and 52,371 `FD_WRITE` calls, about
  1.7 s of them at 10.7 µs; `zig cc -O2 -c big.c` (8.5 s, an object of 3.75 MB against `cc`'s
  1.48 MB) 284,044 and 142,774; `zig build-exe hello.zig`'s compiler 139,232 and 70,371. A Chrome
  trace of `zig cc` (Clang with names) puts 2.7 s of its 7.3 s under
  `raw_fd_ostream::pwrite_impl`. (The same count showed `amy install zig-llvm`'s installer making
  243,235 `PATH_STAT` and 59,120 `PATH_OPEN` calls for 19,660 files.)
- In Zig 0.16's first `zig build` (Chromium trace), the zig process spent 8.1 s of its 28 s
  compile of the build runner and compiler_rt in them (LLVM's codegen 14.1 s, Sema 2.2 s).

`tasks/20261101-074306-audit-kernel` measured the call (8-25 µs in Chromium, 11-35 µs in Firefox;
the `postMessage` and `Atomics.wait` hop 9.8 µs, 6.2 µs with `Atomics.waitAsync`) and left the
call path as it is because "no measured workload has shown" a gain: this is one.

Options, each to measure on `cc -O2 -c big.c` and the zig demo's `zig build`:
- LLVM writes the object into memory and the file once: `buffer_ostream`, which LLVM already uses
  for a stream that cannot seek, or `pwrite_impl` patching a buffer. A patch to LLVM (the seed's
  `llvm-cc` and `llvm22`), so a compiler round; or to Zig's `src/zig_llvm.cpp`
  (`ZigLLVMTargetMachineEmitToFile`'s `raw_fd_ostream`), for Zig alone.
- `pwrite_impl` as one `pwrite`: a third of the calls, the same patch's size.
- A cheaper call for every program (the audit's `waitAsync` hop): about 40% off each call.

Done when: `cc` and Zig make at most a few hundred kernel calls to write an object (`big.c`, the
demo's `zig build`), measured before and after in Chromium and Firefox.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 5 December. Build speed of LLVM's object writer; the owner's concern now is test time (tasks/20261209-125055-tests-audit).
