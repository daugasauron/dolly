# Chromium

An attempt to build Chromium inside Dolly from its release archive, a component at a time, and to
run it there. The plan, its measurements and what is done are in
`tasks/20261121-053435-chromium`; this page says what exists.

## Images

- `gn`: GN, which writes the Ninja files of Chromium's build and of other projects.
- `d8`: d8, V8's shell, which runs JavaScript: V8 for arm64 on its own simulator, interpreting.

## Sources

Every component comes out of one pinned archive, Chromium's release without its test data
([`source-pins.sh`](source-pins.sh)): 7.6 GB unpacked, so
[`prepare-component.sh`](prepare-component.sh) unpacks the directories a stage builds and applies
that component's patch.

## GN

[`Dollyfile-gn`](Dollyfile-gn) builds GN by its own build (`gen.py`, then Ninja).
[`gn-dolly.patch`](gn-dolly.patch) adds Dolly where GN lists the systems it knows, and starts the
program of `exec_script` with `posix_spawn`, since Dolly has no `fork`. `host_os` is `dolly` and
`host_cpu` is `wasm64`. [`test/amy-cases.json`](test/amy-cases.json) installs it in a session and builds a project with it.

## d8

[`Dollyfile-d8`](Dollyfile-d8) builds V8 the way upstream builds it alone: V8's tree as the root,
with Chromium's build files and the libraries V8's DEPS names beside it, all from the one archive;
`gn gen --root-pattern=//:d8` defines `d8`'s targets and no test's; Ninja builds Torque, the
generators, `mksnapshot` and `d8`.

V8 generates machine code, and has no generator for WebAssembly, where a program cannot run code
it writes. So this is V8 for arm64 on V8's own simulator of arm64, which is C++, with no compiler
tier (`v8_jitless`): Ignition interprets bytecode, and the builtins `mksnapshot` compiled for
arm64 are bytes the simulator reads.

[`build-dolly.patch`](build-dolly.patch) adds Dolly to Chromium's build files, as a system beside
AIX and z/OS:

- `//build/toolchain/dolly`: upstream's `gcc_toolchain` with Dolly's `cc`, `c++` and `ar`, the
  toolchain of host and target alike.
- Dolly's driver names the options it takes. Those of Chromium's Clang that it does not take are
  behind `current_os != "dolly"`; the others are switched off by upstream's arguments in the
  recipe.
- `//build/config/dolly`: a program has threads when its link says `-pthread`.

[`v8-dolly.patch`](v8-dolly.patch) is V8's part:

- `v8config.h`: the system (`V8_OS_DOLLY`, POSIX) and the host (`V8_HOST_ARCH_WASM64`), which is
  a host for a simulated target only.
- `platform-dolly.cc`, as each system has its own: a process is one WebAssembly memory without
  page tables, so pages are zeroed heap blocks, without protection, and no address space is
  reserved (hence no pointer compression and no sandbox).
- The simulator calls every C++ function of the runtime through one function type. WebAssembly
  traps on a call through another type than the function's own, so `d8` and `mksnapshot` are
  linked with `--dolly-cast-emulation`; and a function that returns one word is called as one,
  the path V8 has for Windows x64, where a pair is returned through memory too.
- The embedded builtins are written as two C arrays (`platform-embedded-file-writer-dolly`):
  Dolly has no assembler, and a WebAssembly code section holds no bytes of another machine.
- A conservative stack scan gets the frame's address in linear memory: WebAssembly's locals are
  in no memory and cannot be scanned. V8's heap does not need the scan.

### Speed

The simulator is the cost. Octane 2.0's first six programs at a fixed number of runs
(2026-11-21, one machine; `d8` in a session in Chrome, the others native):

| Program, ms a run | V8's interpreter, native | arm64 simulator, native | `d8` in Dolly |
|---|---|---|---|
| Richards | 2.5 | 805 | 1,089 |
| DeltaBlue | 4.4 | 1,500 | 1,878 |
| Crypto | 92 | 41,565 | 52,767 |
| RayTrace | 21 | 6,164 | 5,960 |
| Splay | 1.6 | 221 | 169 |

WebAssembly adds a third at most to the native simulator; the simulator runs JavaScript some
300 times slower than V8's interpreter does on the machine. About half of that is arm64's
pointer authentication, which the simulator computes in software: built natively with
`v8_control_flow_integrity=false`, the five programs take 376, 718, 19,933, 3,046 and 147 ms.
The package is not yet built so.

### Limits

- No compiler tier, no WebAssembly, no `Intl` (ICU is left out), no Temporal.
- Built in Chrome, which is what builds images: 87 minutes at four jobs, of which the 231
  generated initializers that only `mksnapshot` runs are the long part, and 5.0 GB at the peak.
- Recursion ends in a `RangeError` after some 12,800 frames.
