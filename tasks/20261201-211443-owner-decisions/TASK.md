# Owner decisions from the night of 1-2 December: arch-06's four (the libc) and arch-03's four (the perimeter)

- STATUS: OPEN
- PRIORITY: 400
- TAGS: libc,security,boundary

The work that waits on each is named. Each has the agent's recommendation; the evidence is in
the documents named. The branches are not on main.

## arch-06, Dolly's own libc

Design `work/libc-evidence/DESIGN.md` section 4; implementation on `feature/libc` in
`work/capture` (state in that branch's `tasks/20261201-093700-arch-06/TASK.md`).

1. The standard WebAssembly C ABI with musl's generic 64-bit layouts instead of Emscripten's.
   Recommended: yes. Rust's `libc` patch and Zig's layouts change in round 1.
2. A Dolly OS in LLVM's triple (`wasm64-unknown-dolly`), carried as a patch: 33 lines, built and
   tested on the host tonight (C++ exceptions, threads, thread-locals in loaded modules). Recommended:
   yes. Waiting on it: step 10 (the compiler image) and everything after.
3. Headers and functions for Linux facilities Dolly lacks are left out (`omit.txt`), so
   `configure` sees them missing. Recommended: yes, as today. Waiting on it: step 7.
4. Rust and Zig keep naming the platform Emscripten in their own sources until
   `20261201-145926-arch-06-01` and `-02`. Recommended: yes.

## arch-03, the perimeter

Plan `work/arch03-evidence/PLAN.md` section 5; audit on `audit/arch-03`, fixes on `fix/arch-03`
in `work/night-1201`.

1. D1, `amy server URL` without `http@0` (hole H1, task `20261201-143005-packages-network`): keep
   the feature, require `http@0`. Recommended. Waiting on it: step 1, which turns
   `test/perimeter-browser.mjs` green.
2. D2, what a `dolly-build` step may reach (hole H2, task `arch-03-01`): public hosts as today,
   private addresses only with a `--reach ORIGIN` flag. Recommended. Waiting on it: step 2.
3. D3, a rebuild route runs with `http@0` enabled, as AGENTS.md documents: run the built image
   with its declared modules instead. Recommended.
4. D4, the build browser's OS sandbox on by default with a flag to turn it off. Recommended; the
   owner said on 2026-11-12 that build security is not important, and the arch-03 brief counts the
   build machine as Tier 1.

## State, 2 December 2026

Waiting for the owner.
