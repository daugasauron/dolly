/* aretha (abi.mojo): Dolly's display library, its CPU operations for C. A pixel is 32-bit RGBA, red in
 * the low byte and straight alpha in the high one. The target is `pixels`, `height` rows of `stride`
 * pixels; the rectangle (x, y, width, rows) lies in it. A source of the rectangle's size is `rows`
 * rows of `width` pixels (or coverage bytes). Link -laretha. */
#ifndef ARETHA_H
#define ARETHA_H
#include <stdint.h>

/* The rectangle in one colour. */
void aretha_fill(uint32_t *pixels, int32_t height, int32_t stride, int32_t x, int32_t y, int32_t width, int32_t rows,
                 uint32_t colour);
/* The source, source_height rows of source_width pixels, scaled into the rectangle (nearest). */
void aretha_blit(uint32_t *pixels, int32_t height, int32_t stride, int32_t x, int32_t y, int32_t width, int32_t rows,
                 const uint32_t *source, int32_t source_height, int32_t source_width);
/* The source, of the rectangle's size, over the target by its alpha. */
void aretha_over(uint32_t *pixels, int32_t height, int32_t stride, int32_t x, int32_t y, int32_t width, int32_t rows,
                 const uint32_t *source);
/* The colour over the target as far as each byte of coverage (a glyph, an edge) covers its pixel. */
void aretha_mask(uint32_t *pixels, int32_t height, int32_t stride, int32_t x, int32_t y, int32_t width, int32_t rows,
                 const uint8_t *coverage, uint32_t colour);

#endif
