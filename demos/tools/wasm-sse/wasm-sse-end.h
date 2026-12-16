/* The end of a wasm-sse header (wasm-sse.h). */
#pragma pop_macro("__EMSCRIPTEN__")
/* _mm_mulhi_epu16 and _mm_mulhi_epi16 by Wasm's extended multiplies: LLVM 24 cannot select SIMDe's
 * portable ones once the SLP vectorizer has narrowed them ("Do not know how to widen the result of
 * this operator", DarkPlaces' software rasterizer; tasks/20261216-070232-llvm-wasm-mulhi). */
#if defined(_mm_mulhi_epu16) && !defined(DOLLY_WASM_SSE_MULHI)
#define DOLLY_WASM_SSE_MULHI
#undef _mm_mulhi_epu16
#undef _mm_mulhi_epi16
#define _mm_mulhi_epu16(a, b) ({ v128_t a_ = (v128_t) (a), b_ = (v128_t) (b); (__m128i) wasm_i16x8_shuffle( \
    wasm_u32x4_extmul_low_u16x8(a_, b_), wasm_u32x4_extmul_high_u16x8(a_, b_), 1, 3, 5, 7, 9, 11, 13, 15); })
#define _mm_mulhi_epi16(a, b) ({ v128_t a_ = (v128_t) (a), b_ = (v128_t) (b); (__m128i) wasm_i16x8_shuffle( \
    wasm_i32x4_extmul_low_i16x8(a_, b_), wasm_i32x4_extmul_high_i16x8(a_, b_), 1, 3, 5, 7, 9, 11, 13, 15); })
#endif
