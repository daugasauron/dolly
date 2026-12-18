/* Text for the window managers' titles and labels (text.c). Colours are RGBA words, red in the
 * low byte, as a frame's pixels are. */
#include <stdint.h>

/* The terminal's font; 0, or -1 where it cannot be read: then nothing is drawn. */
int text_open(void);
/* TEXT's width, SIZE pixels tall, in pixels; 0 without the font. */
int text_width(float size, const char *text);
/* TEXT, SIZE pixels tall, its top left at (x, y) of the coverage bytes, as far as each covers. */
void text_coverage(uint8_t *coverage, uint32_t width, uint32_t height, int x, int y, float size, const char *text);
/* TEXT, SIZE pixels tall, its top left at (x, y) of the pixels, over what they hold. */
void text_draw(uint32_t *pixels, uint32_t width, uint32_t height, int x, int y, float size, const char *text, uint32_t colour);
