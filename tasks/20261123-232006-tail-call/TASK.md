# cc refuses -mtail-call, so an interpreter of tail-called operations cannot be built

- STATUS: OPEN
- PRIORITY: 100
- TAGS: compiler,0.1.9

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
