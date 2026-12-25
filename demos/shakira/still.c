/* The pictures that hang in the house for programs that are not open yet. */
#include <stdint.h>
#define STBI_ONLY_PNG
#define STB_IMAGE_IMPLEMENTATION
#include "stb_image.h"

int still_size(const char *path, int *size) { return stbi_info(path, &size[0], &size[1], NULL); }

/* The picture as WIDTH by HEIGHT pixels, each between the four about it. */
int still_read(const char *path, uint8_t *out, int width, int height) {
  int w, h;
  uint8_t *in = stbi_load(path, &w, &h, NULL, 4);
  if (in == NULL) return 0;
  for (int y = 0; y < height; y++) for (int x = 0; x < width; x++, out += 4) {
    const float at_x = width > 1 ? (float)x * (float)(w - 1) / (float)(width - 1) : 0, at_y = height > 1 ? (float)y * (float)(h - 1) / (float)(height - 1) : 0;
    const int left = (int)at_x, top = (int)at_y, right = left + 1 < w ? left + 1 : left, low = top + 1 < h ? top + 1 : top;
    const float a = at_x - (float)left, b = at_y - (float)top;
    for (int c = 0; c < 4; c++)
      out[c] = (uint8_t)((1 - b) * ((1 - a) * in[(top * w + left) * 4 + c] + a * in[(top * w + right) * 4 + c]) +
                         b * ((1 - a) * in[(low * w + left) * 4 + c] + a * in[(low * w + right) * 4 + c]) + 0.5f);
  }
  stbi_image_free(in);
  return 1;
}
