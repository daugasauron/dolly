# The browser stack

A Wasm call takes a frame on the Worker's own stack, which a page cannot size
and is far smaller than a native one. Deep recursion, compilers above all,
meets it first; the process then traps and exits with status 126.

```mermaid
flowchart LR
  P["program"] --> Q{"deep?"}
  Q -- "the compiler:<br/>dolly.process.stack" --> J["entered through<br/>WebAssembly.promising<br/>(Chrome: 1.9× deeper)"]
  Q -- "stack-wrap rewrote it" --> S["stack@0: continue<br/>on a fresh stack"]
  Q -- "otherwise" --> D["entered directly"]
```

| Entered | Chrome | Firefox |
| --- | --- | --- |
| Directly, in a Worker | ~500 KB | ~5,900 nested calls of the probe |
| Through `WebAssembly.promising` | ~950 KB | the same as directly |

- The supervisor measures both entries when it starts and uses `promising`
  only where it is half again as deep; no browser is named in the code
  ([`page/process-supervisor.mjs`](../page/process-supervisor.mjs),
  [`page/process-worker.mjs`](../page/process-worker.mjs)).
- Only the compiler asks for it ([`programs/compiler-main.c`](../programs/compiler-main.c)).
- `stack-wrap` rewrites a program to count its own frames and, when nearly
  out of room, continue on a fresh stack through `stack@0`
  ([`host/stack/`](../host/stack/module.json)). Emacs and Donna use it.

## Limits met

- Clang fails on ~770 chained member calls in one expression, and on a few
  thousand `case` labels under `-Wimplicit-fallthrough`. Ordinary source is
  far from both ([`test/cpp-browser.mjs`](../test/cpp-browser.mjs)).
- LLVM's own `SemaARM.cpp` needs more than either Chrome stack for that
  warning, so the LLVM recipe builds with warnings off. Building LLVM inside
  Dolly runs in Chrome; the compiler it builds runs in both browsers.

The memory stack of a C program (8 MiB, `RLIMIT_STACK`) is a different
stack, in the process's own memory.
