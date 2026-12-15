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
/* x86's types, as x86's headers and Emscripten's give them: __m128 a vector of floats, __m128i of
 * 64-bit integers (Skia builds and indexes them so), as SIMDe's portable vectors, which Clang makes
 * Wasm SIMD in a unit that enables it (-msimd128 or a target pragma), rather than Wasm's v128_t. */
#define SIMDE_WASM_SIMD128_NO_NATIVE
/* Wasm's own intrinsics, which Emscripten's SSE headers brought and Skia's SkVx uses beside them. */
#include <wasm_simd128.h>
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
