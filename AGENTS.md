# Goal

Define a minimal but useful POSIX-like interface for WebAssembly and a modular
userspace on it, and run real programs in a browser tab as natively as
possible, built from their upstream sources inside the sandbox itself: from
a compiler seed, Dolly builds the rest, its terminal included. The ported
programs (shells, compilers, editors, coding agents, Wine, games) are the
evidence: each one exercises the interface.

A secondary goal is to define the API programs operate against, so it can be
specialized independently of the backend (currently the browser).

# Thesis

Programs, agents among them, are effective through a shell, files and
conventional tools, but they may not need a complete operating system. Dolly
should provide the useful parts: programs, arguments, environment, files,
clocks, entropy, networking, and lifecycle operations, in one sandbox whose
only network edge is a broker the browser side controls.

The compile target for programs and runtimes inside the WebAssembly sandbox is
the interface. Its Wasm imports, exports, data layout, pointer width, filesystem
semantics, and lifecycle rules matter more than a high-level wrapper API.

# Zen

- **Every line of code is a maintenance burden**
- This includes documentation, tests and comments.
- Every line in this repo has to earn its right to be there
- Documentation rot
- Removing code is a win
- Never keep/add code that "might be useful in the future"
- Simple is better than easy
- Nothing is a fact until measured
- Good code documents itself, extract functions and use variable names
- Write grepable code
- Avoid feature flags
- **Development iteration speed is king. Long turnover kills projects.**

# Hard constraints

- Dolly runs in a browser WebAssembly sandbox and targets wasm64.
- Mutable userspace state lives in WebAssembly memory. This includes filesystem
  contents and metadata, file descriptors, working directories, environments,
  and process bookkeeping.
- Experimental GPU buffers/textures are explicit external device resources,
  brokered through the versioned GPU interface; CPU userspace state remains in Wasm.
- Queued PCM playback is an explicit external audio resource. Decoding, mixing
  and source buffers remain in Wasm; the sound interface grants no audio capture.
- Microphone capture is its own explicit external resource, `microphone@0`:
  mono PCM of the browser's default input, only for an image that declares
  the module or enables it with `nena@0`, only after the browser's own
  permission prompt.
- A page gives an image the host modules its recipe lists. Only the page adds
  to them (`snapshot@0` on a session route) or replaces them (an embedding's
  list); a build has its own Worker and modules. Only an image that declares
  `nena@0` may enable and disable modules while it runs; the page makes each
  switch, and without that module nothing in Wasm changes the set.
- The browser host is not Dolly's filesystem and cannot provide native
  subprocesses.
- Network access crosses one explicit, restrictable browser broker. Programs do
  not receive ambient `fetch`, socket, or browser capabilities.
- Assume total compromise of the in-Wasm userspace, the kernel included: every
  byte of Wasm memory, every argument of an import, every value a kernel export
  returns and every word of a module's mailbox is the attacker's. The security
  perimeter is the trusted JavaScript that takes those values: the outer
  imports of the main runtime (`abi/dolly-browser-0.wat`), the kernel exports
  its Workers call and the mailboxes they read (each module's WAT), and the
  messages those Workers post to the page. Internal command isolation is not
  required for host containment.
- The userspace causes a network request only while `http@0` is enabled, and
  only one the page's HTTP policy admitted: through `env.dolly_http_dispatch`,
  and through the two readers that act for it under the same policy and count,
  `packages@0` for a directory other than the page's own and a build for its
  `SOURCE` rows. Destination, credential, redirect, quota and approval policy
  belongs to the page and must remain enforceable after complete Wasm
  compromise.
- No value of the userspace reaches a browser sink that loads or runs code,
  markup or a URL. One exception, `href@0` on a page that allows it
  (`openLinks`): a web address a program gives is the link of the page's own
  note, which shows it whole and which only the user's click opens, in a new tab.
- The perimeter is the running image's. A build runs a recipe its user chose:
  `dolly-build`'s steps reach what the building machine reaches.
- Programs share the same in-memory filesystem regardless of their source
  language or runtime.
- The core interface must remain small, typed, inspectable, and versioned.
- Dolly is a clean experiment. Do not import architecture or implementation
  from Pyodide merely because it already exists.

# Interface layers

Keep these layers distinct:

1. The machine ABI defines shared memory64/table64, module relocation, command
   entry points, and exact Wasm import/export types.
2. The platform substrate defines the smallest useful operations for files and
   paths, clocks, entropy, networking, and command lifecycle.
3. libc, C++, language runtimes, shells, and tools compile above that substrate.
4. Agent-facing behavior emerges from ordinary commands and files rather than
   a large agent-specific host API.

The process contract sits below libc. Dolly's libc is upstream musl with a port
(`libc/`) whose system calls are the contract's operations: its table
(`syscalls.def`), what it leaves out (`omit.txt`) and its public names
(`interface.txt`) are its interface, which `test/dolly.artifacts.mjs` checks
against the `libc.a` the bootstrap builds. The resident Ghostty plugin has a
separate internal contract; programs must not compile against kernel libc.

# Runtime model

Ordinary commands run in fresh private Wasm memories. The Wasm kernel owns the
shared filesystem, descriptors, environments, spawn/wait, pipes and signals.
Private processes support lifecycle and recovery; the security boundary remains
between the complete Dolly userspace and the browser host.

Process exit, abort or forced Worker termination must preserve the kernel and
shell. Unsupported operations fail explicitly rather than escaping to the host.
Prefer simple serial semantics over multiprocessing or performance machinery.

# Development rules

- Use real upstream programs to discover requirements. Start with small C/C++
  programs, then exercise tools such as grep, Git, CPython, a practical
  Node-compatible JavaScript runtime, and compilers.
- Do not automatically allow every import emitted by a new program. Inspect the
  requirement, decide whether it belongs in the stable substrate, and evolve a
  versioned contract deliberately.
- The API's shape is a user-led design decision. Operation profiling is not an
  audit deliverable or a prerequisite for changing it.
- Prefer unchanged upstream source plus target/toolchain configuration over
  source forks and per-program compatibility patches.
- Keep the canonical machine contract in WAT/Wasm. JSON may be generated when a
  JavaScript or Emscripten tool requires it, but it is not an ABI source.
- Make browser capabilities explicit and enforce their exact allowlist in
  tests. Never add Node or native-host fallbacks to make a browser test pass.
- Keep browser authority decisions short and directly reviewable by a human;
  maintain the review map in `docs/browser-boundary.md` when they change.
- Verify changes in a real browser. Tests should prove shared in-Wasm state,
  module reload behavior, denied host access, and exact ABI compatibility.
- Choose verification by the changed behavior; keep image rebuilds and full
  distribution checks out of routine source-only iterations when unnecessary.
- Do not test implementation spelling, user-facing prose or the wording of other
  tests. Keep explicit ABI/capability checks and mocks that exercise real behavior.
- The core (runtime, host modules and minimal userspace) lives at the top level
  and never depends on `demos/`, the compiler's bootstrap aside (below). The
  rule is the runtime's and its userspace's: release, packaging and test tooling
  may name demos. Each demo owns its recipes, sources, staging hook, tests and
  docs in `demos/DEMO/`.

# Changing the core

The core should change less as it gets better. A change that reaches the seed (libc,
Slop, the commands, the Dollyfile engine, a host contract a seed source includes)
rebuilds every image, a round of hours. That is by design. A host module's page side
rebuilds nothing, but it is the contract every program builds against.

- An app that needs a core change for something simple shows an interface that is not
  generic enough. A loading bar needs no kernel patch on Linux: a program reads a
  stream and counts the bytes. Make the interface general (files, descriptors,
  streams, standard flags and metadata), so the next app needs nothing. Leave the
  app's case in the app.
- Weigh a core change's impact before making it: what it rebuilds, why it cannot
  live outside the core (in a package, a demo, a tool or an embedding page), and
  what it is batched with. Prefer outside.
- A feature, demo or video never changes the core for convenience. Closing a real
  gap in the core's contract is a deliberate design decision.
- Needing a core fix means something earlier failed. Find what, such as a missing
  test or an unclear contract, and fix that too.
- Core changes wait and land together, in a round that carries a large batch.
  Verify every change in the batch first with targeted builds and its own tests.
  The round confirms; it does not search.

# Porting rules

- Do not claim Linux or AMD64 to pass detection. Use upstream's portable paths
  and explicit unsupported results.
- Report unsupported capabilities accurately so upstream selects its fallbacks;
  an unimplemented operation cannot return success.
- Do not broaden browser authority merely to make a port pass. No native device
  passthrough or ambient JavaScript `GPUDevice`, no OpenAL-to-WebAudio glue, no
  WebSocket/WebRTC shortcut, no path around the HTTP broker.
- Count every new resource kind, such as textures, in its quotas; existing
  buffer quotas do not bound a new API.
- A browser cache may hold immutable distribution bytes; it must not become the
  mutable guest filesystem.

# Bootstrapping direction

The seed's compiler, bootstrap and kernel are the ones the previous seed built
inside Dolly, and the seed carries the C runtime as source, which the bootstrap
compiles first (`docs/sources.md`). The compiler's recipes stay in `demos/llvm`, since
building LLVM takes CMake and Python, which are demos: the one bootstrap
exception to a core that never depends on `demos/`. The core reads only the
compiler's pin and its runtimes' (`DOLLY_LLVM_RUNTIMES_*`, the same commit). That in-sandbox C/C++ compiler builds
ordinary programs into the shared filesystem. Keep bootstrap exceptions explicit
in `docs/sources.md` or the owning demo's README.

Keeping the Wasm runtime interface, filesystem substrate, lifecycle model, and
browser network broker small and well defined is the central design priority.

# Issue tracking

Project issues live in `tasks/<id>/TASK.md`; see [tasks/README.md](tasks/README.md).
Keep reproduction steps, findings, and completion criteria with the issue.
Close it only after verifying the result, recording the evidence or commit.
A task that goes with a release is tagged with its version (`0.1.7`); `tatr ls :0.1.7`
lists that release's scope.
