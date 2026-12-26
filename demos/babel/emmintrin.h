/* The SSE2 that Box3D 0.1.0 calls, on WebAssembly's 128-bit vectors. The same results lane by lane: nothing here is approximate. */
#pragma once
#include <string.h>
#include <wasm_simd128.h>
typedef float __m128 __attribute__((vector_size(16))); /* Of floats: Box3D writes constants as {0.5f, ...}, which as v128_t would be integers, all 0. */
#define SSE static inline __attribute__((always_inline, unused))
#define TWO(name, does) SSE __m128 name(__m128 a_, __m128 b_) { const v128_t a = (v128_t)a_, b = (v128_t)b_; return (__m128)(does); }
TWO(_mm_add_ps, wasm_f32x4_add(a, b))
TWO(_mm_sub_ps, wasm_f32x4_sub(a, b))
TWO(_mm_mul_ps, wasm_f32x4_mul(a, b))
TWO(_mm_div_ps, wasm_f32x4_div(a, b))
TWO(_mm_min_ps, wasm_f32x4_pmin(b, a)) /* B where neither is less, as SSE has it. */
TWO(_mm_max_ps, wasm_f32x4_pmax(b, a))
TWO(_mm_and_ps, wasm_v128_and(a, b))
TWO(_mm_andnot_ps, wasm_v128_andnot(b, a))
TWO(_mm_or_ps, wasm_v128_or(a, b))
TWO(_mm_xor_ps, wasm_v128_xor(a, b))
TWO(_mm_cmpeq_ps, wasm_f32x4_eq(a, b))
TWO(_mm_cmpge_ps, wasm_f32x4_ge(a, b))
TWO(_mm_cmpgt_ps, wasm_f32x4_gt(a, b))
TWO(_mm_cmple_ps, wasm_f32x4_le(a, b))
TWO(_mm_cmplt_ps, wasm_f32x4_lt(a, b))
TWO(_mm_movelh_ps, wasm_i32x4_shuffle(a, b, 0, 1, 4, 5))
TWO(_mm_unpacklo_ps, wasm_i32x4_shuffle(a, b, 0, 4, 1, 5))
TWO(_mm_unpackhi_ps, wasm_i32x4_shuffle(a, b, 2, 6, 3, 7))
#undef TWO
SSE __m128 _mm_sqrt_ps(__m128 a) { return (__m128)wasm_f32x4_sqrt((v128_t)a); }
SSE __m128 _mm_setzero_ps(void) { return (__m128)wasm_f32x4_splat(0); }
SSE __m128 _mm_set1_ps(float a) { return (__m128)wasm_f32x4_splat(a); }
SSE __m128 _mm_set_ps1(float a) { return (__m128)wasm_f32x4_splat(a); }
SSE __m128 _mm_setr_ps(float a, float b, float c, float d) { return (__m128)wasm_f32x4_make(a, b, c, d); }
SSE __m128 _mm_load_ps(const float *p) { return (__m128)wasm_v128_load(p); }
SSE __m128 _mm_loadu_ps(const float *p) { return (__m128)wasm_v128_load(p); }
SSE __m128 _mm_load_ss(const float *p) { return (__m128)wasm_v128_load32_zero(p); }
SSE __m128 _mm_load_sd(const double *p) { return (__m128)wasm_v128_load64_zero(p); }
SSE __m128 _mm_castpd_ps(__m128 a) { return a; }
SSE void _mm_store_ps(float *p, __m128 a) { wasm_v128_store(p, (v128_t)a); }
SSE void _mm_storeu_ps(float *p, __m128 a) { wasm_v128_store(p, (v128_t)a); }
SSE float _mm_cvtss_f32(__m128 a) { return wasm_f32x4_extract_lane((v128_t)a, 0); }
SSE int _mm_movemask_ps(__m128 a) { return (int)wasm_i32x4_bitmask((v128_t)a); }
SSE void _mm_pause(void) {}
#define _MM_SHUFFLE(d, c, b, a) ((d) << 6 | (c) << 4 | (b) << 2 | (a))
#define _mm_shuffle_ps(a, b, m) ((__m128)wasm_i32x4_shuffle((v128_t)(a), (v128_t)(b), (m) & 3, (m) >> 2 & 3, ((m) >> 4 & 3) + 4, ((m) >> 6 & 3) + 4))
#define _MM_HINT_T0 0
#define _mm_prefetch(p, hint) ((void)(p))
#undef SSE
