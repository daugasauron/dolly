# cc refuses -mtail-call, so an interpreter of tail-called operations cannot be built

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: compiler

## State (2026-11-24)

A measured finding from choosing Janis's WebAssembly interpreter
(`tasks/20261123-224208-janis-wasm`); nothing is changed. The compiler's options are the
owner's interface: whether to take the option is the decision that is left.

## Finding

Dolly's `cc` (clang 24, `wasm64-unknown-dolly`) ends with `cc: unsupported option: -mtail-call`
(`programs/compiler.cpp`, the last branch of its option list). Without the feature LLVM emits a
call and a return where C has a call in tail position, so a program that depends on those being
jumps uses a frame for each.

wasm3 (`2b4a5fa`, C, 21,000 lines) is such a program: every operation ends by calling the next.
Built in a Dolly session (Chrome) with `cc -O3`, it compiles in 9 s to 226 KB and, on Rollup's
parser over the 17 sources of Lit's bundle, ends in "Maximum call stack size exceeded". The same
harness built natively with GCC, which makes the calls jumps, parses them in 60 ms; WAMR's fast
interpreter in Dolly takes 120 ms and wabt's 770 ms (V8: 30 ms).

## What it would give

- wasm3 as a candidate again: natively it is twice as fast on this work as WAMR's fast
  interpreter is in Dolly, in the same size, with exceptions, memory64 and multiple memories
  that WAMR's fast interpreter lacks. **Not measured:** its time in Dolly with tail calls, which
  is the number that would decide anything.
- Other interpreters written this way (`[[clang::musttail]]` dispatch, as in recent CPython and
  Lua forks) build as their authors meant.

## The smallest contract

`-mtail-call` as `-msimd128` is taken today: the front end's `-target-feature +tail-call` for
that program alone, nothing by default. Chrome 112 and Firefox 121 run `return_call`. Not
looked at: whether the process loader, the import check after linking and `wasm-opt`
(`--dolly-cast-emulation`) accept a module that has the instructions.

## Reproduce

In a session with `cc`: `echo 'int f(int); int g(int x) { return f(x + 1); }' > t.c && cc -O2
-mtail-call -c t.c`. The harness is `build/janis-wasm-evidence/bench/bench-wasm3.c` on this
machine, with wasm3's `source/*.c`.

## What changing the driver takes (2026-11-26)

Not in the morning round (the integrator): a driver change rebuilds the whole catalog and needs a
seed fixed point.

- **The file:** `programs/compiler.cpp`, the option loop of the seed's driver. `-msimd128` is the
  precedent: it pushes `-target-feature +simd128` onto the front end's options for that unit alone.
  `-mtail-call` would push `-target-feature +tail-call` the same way; nothing changes by default.
- **What the refusal guards:** the loop's last branch refuses every `-` option the driver does not
  name (`cc: unsupported option: ...`), so that a build never has a flag silently ignored.
  `-mtail-call` falls there. It is not a decision against tail calls: `cc -Xclang -target-feature
  -Xclang +tail-call` passes through today, and Clang then emits `return_call` for
  `[[clang::musttail]]` (measured 2026-11-25 in a Dolly session with the round 019e compiler).
- **Why it matters beyond wasm3:** without the feature Clang ignores `[[clang::musttail]]` with only
  a warning ("unknown attribute 'clang::musttail' ignored"), so an interpreter dispatched that way
  nests a call per operation. Ladybird's LibWasm is one: a WebAssembly loop of about 100 steps ends
  Ladybird with "Maximum call stack size exceeded" (`20261125-092706-dolly-in-ladybird`, gap 10).
  Ladybird's own `wasm-opt --fpcast-emu` step is a further question for it (the integrator: it
  does not keep `return_call`; not measured here).
- **Browsers:** WebAssembly tail calls run in Chrome from 112 and Firefox from 121 (Safari from
  18.2), so in every browser Dolly supports; the page's process loader checks no target feature.
  Donna (wasmtime) is not checked here.
- **Rebuild:** the `cc` package and the seed, then every image compiled with them.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. No program needs `-mtail-call` now.
