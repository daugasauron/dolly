# Mojo's fma calls libc for every element, and exp and the polynomials stand on it

- STATUS: OPEN
- PRIORITY: 200
- TAGS: mojo,performance,unlock

## State

Found and measured by the unlock round, 25 December 2026; nothing changed.

WebAssembly has no fused multiply-add, so LLVM turns `llvm.fma` of four floats into four calls of libc's `fmaf`. Mojo's
`polynomial_evaluate` (`std/math/polynomial.mojo`) and `exp` use it; others that do weren't looked for. `sin` is no such case: it calls libc's
`sinf` for each element on every processor.

| ns an element, lists of 4,096 Float32, best of 7 | in Dolly | native (AVX-512) |
|---|---|---|
| `a * b + c`, 4 wide in Dolly, 16 native | 0.11 | 0.027 |
| `fma(a, b, c)`, the same | 1.4 to 2.0 | 0.028 |
| a polynomial of 8 steps, `fma` | 14.7 to 14.9 | 0.056 |
| the same, `llvm.fmuladd` | 0.46 | 0.056 |
| the same, `mojo build --target-features=+relaxed-simd` | 0.27 | - |
| `exp` and `sin` together | 21 to 22 | 2.7 to 3.1 |

Chrome 156 on this PC, load about 40, one run each: read the ratios.

## Ways

1. The standard library's own polynomials use `llvm.fmuladd` on this target (a line in `stdlib.patch`): 32 times faster here, two roundings in
   place of one, so last bits change. `fma` itself must stay exact: a program that calls it asks for one rounding. `exp` also reduces its argument
   by an `fma`, where the second rounding costs more for a large argument: measure its error before changing it.
2. `+relaxed-simd` with that, where the browser has it: the result then depends on the processor. A browser without it refuses the program.
   Which of Dolly's browsers have it isn't checked.

## Done when

`exp` over a list costs under a tenth of today, with its largest error against a Float64 result written down before and after.
