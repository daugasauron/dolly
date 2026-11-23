# A WebAssembly object in Janis, so Chromium's Rollup runs

- STATUS: CLOSED
- PRIORITY: 180
- TAGS: javascript,chromium,0.1.9

Chromium's build bundles Lit and the error page's resources with Rollup, whose parser is a
WebAssembly module (`@rollup/wasm-node`), and QuickJS has no `WebAssembly`: every Chromium stage
above `//ui/base` waited on it (`tasks/20261123-131541-gfx` on `port/chromium-gfx`). Janis gets a
`WebAssembly` object backed by an interpreter, and upstream's Rollup rule stays as it is.

## State (2026-11-24)

Done on `feature/janis-wasm`: Janis has `WebAssembly`, on WAMR's fast interpreter, and
Chromium's own Rollup bundles Lit under it to the bytes it writes under Node. The javascript
demo's browser test proves it in Chromium and Firefox (`npm run test:demos -- javascript`, 3
tests passed in both):

- `lit-bundle.mjs` takes Rollup, Lit, TypeScript and `third_party/lit/v3_0` from Chromium's
  pinned archive, compiles `lit.ts` with the release's `tsc` as `ts_library.py` does, and bundles
  with Node; the session runs `janis rollup` with `bundle_js.py`'s arguments and
  `rollup.config.mjs`, and `cmp` finds `lit.rollup.js` (31,188 bytes) and its map equal.
- Rollup's time: **0.93 to 0.95 s under Janis in Chromium, 1.09 to 1.16 s in Firefox, 0.25 to
  0.43 s under Node** on this machine (Node's includes its start).
- The Node oracle has a `webAssembly` case: one module's calls, traps, thrown imports, memory
  growth, table and globals observed alike in Node and Janis.
- `janis` is 1,578 KB (1,390 KB before); its snapshot 2.45 MB (1.87 MB). `janis`, `janis-install`
  and `typescript` are rebuilt here; the 18 images built on Janis are repinned and not rebuilt.

Left for whoever needs it, none of it in Rollup's way: what "Does not work" lists. The
javascript demo's browser test now reads Chromium's archive (991 MB, a minute to take the
component out of it once; `build/generated/chromium-lit-source-*` afterwards).

## What the modules use

`third_party/node/node_modules` of Chromium 158.0.8127.36 holds one WebAssembly module that a
build tool runs: Rollup 4.21.0's parser, `@rollup/wasm-node/dist/wasm-node/bindings_wasm_bg.wasm`
(1.49 MB, wasm-bindgen's Node glue). MediaPipe's `vision_wasm_internal` is a page's resource, not
a tool's. Counted with `wasm-objdump`:

- 1,529 functions, 31 imported functions (all wasm-bindgen glue), one memory (18 pages, exported,
  not imported), one table of 753 functions (not exported), one global.
- The MVP's instructions and **sign extension** (`i32.extend8_s`, `i32.extend16_s`,
  `i64.extend16_s`). No bulk memory, no multi-value, no reference types, no SIMD, no exceptions,
  no tail calls, no threads.
- The JavaScript API it calls (traced under Node): `new WebAssembly.Module`,
  `new WebAssembly.Instance`, the exported functions and `exports.memory.buffer`. The glue caches
  typed arrays over `memory.buffer` and takes a `byteLength` of 0 as "the memory moved", so a
  grown memory's old buffer must be detached.
- Bundling Lit calls `parse` 17 times on 34,120 bytes of source; in Node (V8) those calls take
  30 ms of Rollup's 270 ms.

## The interpreter: WAMR's fast interpreter

Measured: Rollup's parser on the 17 sources of Lit's bundle, called from a C or C++ harness with
stand-ins for the glue (`build/janis-wasm-evidence/bench/`), natively and in a Dolly session
(Chrome, the in-sandbox compiler at `-O2`):

| Interpreter | Native: load, parse | In Dolly: load, parse | Program in Dolly |
|---|---|---|---|
| V8 (Node 22) | 30 ms parse | | |
| wasm3 `2b4a5fa` (C, 21,000 lines) | 40 ms, 60 ms | stack overflow | 226 KB |
| WAMR `68b8ed3`, fast interpreter (C) | | 112 to 135 ms, 119 to 122 ms | 204 KB |
| wabt 1.0.42's interpreter (C++) | 46 ms, 370 ms | 85 to 117 ms, 760 to 777 ms | 1,487 KB |

- **wasm3** is the smallest and the fastest natively, and does not run in Dolly: its operations
  call each other in tail position, which is a jump only where the compiler makes it one. Dolly's
  `cc` has no tail calls (`-mtail-call`: "unsupported option"), so each operation is a frame, and
  the parser ends in "Maximum call stack size exceeded". Tail calls in the compiler's target are
  the seed's matter, not this task's.
- **WAMR** is the smallest that runs, six times faster than wabt's and a seventh of its size. It is
  already a pinned source of the core, patched for a WebAssembly host and compiled by Dolly's `cc`
  (it runs `zig1.wasm` in `zig-build`), so Janis adds no pin: `config/upstreams.json`'s row names
  one more archive, `janis-wamr.tar`, WAMR's `core` with the core's platform layer
  (`programs/zig/wamr-platform.c`).
- wabt's is the complete one (SIMD, exceptions, an object model that is the JavaScript API's) and
  is C++, 1.3 MB more in every program linked with the runner.

Built for Janis with what its fast interpreter runs: bulk memory, reference types (tables of
functions, `call_indirect` with a long index), tail calls, extended constant expressions,
multi-value; sign extension and saturating conversions are always there. Not built: SIMD (the
fast interpreter needs the SIMDe library for it), exceptions and memory64 (the classic
interpreter's only), threads, GC. A module that uses one fails to compile with WAMR's reason
(`CompileError`).

## The JavaScript API

`quickjs-wasm.c` (C, in the runner library) and the `WebAssembly` namespace in `dolly-node.js`.

- `Module` (with `imports` and `exports`), `Instance`, `validate`, `compile`, `instantiate`,
  `CompileError`, `LinkError`, `RuntimeError`. Functions cross both ways with `i32`, `i64`
  (BigInt), `f32` and `f64`; an exported function with several results returns an array. What an
  imported function throws comes out of the export that was called, the same value; a trap is a
  `RuntimeError`. An import may call back into the instance.
- `exports.memory.buffer` is an `ArrayBuffer` over the interpreter's memory, no copy. Growth
  (`memory.grow` in the module or `Memory.grow`) detaches it before JavaScript runs again, and
  the next read of `buffer` is a new one.
- `Memory`, `Table` (`length`, `get`) and `Global` (`value`) are what an instance exports.
- WAMR's embedding interface binds imports by name through a registry and gives a raw native no
  type for its arguments. `quickjs-wasm.c` reads WAMR's own records instead
  (`wasm_runtime.h`): it sets each imported function of a loaded module to one C function with
  the import's index, and reads the import's type at the call. No change to WAMR.
- `wasm_table_get_func_inst` takes a null element for a function on a 64-bit host (elements are
  `uintptr_t` of all ones, compared with `0xFFFFFFFF`); `Table.get` compares the low half itself.

Beside it, in Janis: `import()` of a `file:` URL (Rollup loads its configuration so).

## Does not work

- Constructing `WebAssembly.Memory`, `Table` or `Global`, and importing one: `TypeError` and
  `LinkError`. WAMR without its multi-module mode makes an imported memory itself and takes it
  only from the module `env`; an imported global needs a value before instantiation.
- Reference and vector values as arguments or results of a function called across the boundary
  (`externref`, `funcref`, `v128`): `TypeError` at the call. wasm-bindgen's output for
  toolchains that default to reference types passes `externref`.
- An imported function with several results: `CompileError`.
- `Table.set` and `Table.grow`, `Module.customSections`, `compileStreaming`,
  `instantiateStreaming`: absent.
- Ctrl-C does not interrupt a loop inside a module. A module and an instance are never freed:
  they live until the process ends.
- SIMD, exceptions, memory64, threads and GC, as above.

## Evidence (this machine, `build/janis-wasm-evidence/`)

`bench/`: the three harnesses and the parser's inputs; `hook.cjs`: the trace of Rollup's
WebAssembly calls under Node; `bin/repl.mjs`, `r.sh`, `push.sh`: a session that builds the
runner as the recipe does and runs commands.

## Closed (2026-11-24)

`c3fc9c734` (Janis and its test) and `5255c4375` (the upstream row), on `feature/janis-wasm`:
`npm run test:demos -- javascript` passed in Chromium and Firefox with the Lit bundle equal to
Node's.
