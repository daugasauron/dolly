# LLVM 24 cannot select a narrowed unsigned multiply-high on Wasm SIMD (SIMDe's _mm_mulhi_epu16)

- STATUS: CLOSED
- PRIORITY: 80
- TAGS: llvm,compiler,wasm-sse

Found 16 December 2026 (lane A), building xonotic-engine with wasm-sse on SIMDe's portable
vectors: Clang 24 (Dolly's, and the emsdk container's) stops in WebAssembly instruction selection
with "Do not know how to widen the result of this operator!" in DarkPlaces' software rasterizer
(DPSOFTRAST_Draw_Span_MultiplyBuffersBGRA8, inlined into DPSOFTRAST_PixelShader_Generic).

Reduced (wasm-sse's headers, SIMDE_WASM_SIMD128_NO_NATIVE, without the workaround below):

```c
#include <emmintrin.h>
void multiply(unsigned char *out, const unsigned char *a, const unsigned char *b, int n)
{
	for (int x = 0; x + 2 <= n; x += 2) {
		__m128i pix1 = _mm_unpacklo_epi8(_mm_loadl_epi64((const __m128i *)&a[x*4]), _mm_setzero_si128());
		__m128i pix2 = _mm_unpacklo_epi8(_mm_setzero_si128(), _mm_loadl_epi64((const __m128i *)&b[x*4]));
		pix1 = _mm_mulhi_epu16(pix1, pix2);
		_mm_storel_epi64((__m128i *)&out[x*4], _mm_packus_epi16(pix1, pix1));
	}
}
```

`clang --target=wasm64 -O3 -msimd128 -D__SSE__ -D__SSE2__ -I<wasm-sse> -c` crashes; with
`-fno-slp-vectorize` it compiles: the SLP vectorizer narrows SIMDe's scalar multiply-high, whose
result the store uses only half of, and the type legalizer has no widening for that node.

Workaround (demos/tools/wasm-sse/wasm-sse-end.h): `_mm_mulhi_epu16` and `_mm_mulhi_epi16` by
Wasm's extended multiplies (`wasm_u32x4_extmul_low_u16x8` and its high half, then the high 16 bits
of each product), as SIMDe's Wasm-native path does. To close: an LLVM whose Wasm backend selects
the reduced case, then the workaround goes.

## Closed (18 December 2026, 18:59)

Not done: LLVM's; SIMDe's workaround stays until an LLVM selects the case.
