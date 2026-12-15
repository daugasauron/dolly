/* wasm-sse: x86's SSE to SSE4.2 intrinsics on WebAssembly SIMD, by SIMDe (simde/, MIT), under x86's
 * header and function names; each of its headers includes SIMDe's between wasm-sse.h and
 * wasm-sse-end.h. SIMDe takes a unit's x86 macros (__SSE__, which Skia, Box3D and DarkPlaces define
 * for their SSE paths) for x86 itself unless told not to, and the __EMSCRIPTEN__ a unit defines for
 * its own Wasm paths (Box3D) for Emscripten's headers: hidden while SIMDe is read. */
#pragma push_macro("__EMSCRIPTEN__")
#undef __EMSCRIPTEN__
#ifndef DOLLY_WASM_SSE_H
#define DOLLY_WASM_SSE_H
#define SIMDE_ENABLE_NATIVE_ALIASES
/* Wasm SIMD itself, also for a unit that enables it by a target pragma rather than -msimd128: its
 * types are Wasm's v128_t. A unit that builds or indexes __m128 as a vector of floats, as x86's and
 * Emscripten's headers define it (Skia's F4{a}, __m128{n}[0]), defines SIMDE_WASM_SIMD128_NO_NATIVE
 * first: x86's types as SIMDe's portable vectors. Not for all: LLVM 24 cannot select DarkPlaces'
 * rasterizer on those ("Do not know how to widen the result of this operator"). */
#ifndef SIMDE_WASM_SIMD128_NO_NATIVE
#define SIMDE_WASM_SIMD128_NATIVE
#endif
/* Half floats as SIMDe's own type: Clang declares no _Float16 arithmetic for Wasm. */
#define SIMDE_FLOAT16_API 1
#define SIMDE_X86_SSE_NO_NATIVE
#define SIMDE_X86_SSE2_NO_NATIVE
#define SIMDE_X86_SSE3_NO_NATIVE
#define SIMDE_X86_SSSE3_NO_NATIVE
#define SIMDE_X86_SSE4_1_NO_NATIVE
#define SIMDE_X86_SSE4_2_NO_NATIVE
/* _mm_malloc and _mm_free, as x86's headers give them (DarkPlaces). */
#include <mm_malloc.h>
#endif
