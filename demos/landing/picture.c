#include "picture.h"

#include <stdio.h>
#include <stdlib.h>
#include <webp/decode.h>

picture picture_read(const char *path, int width, int height) {
  picture made = {width, height, NULL};
  FILE *file = fopen(path, "rb");
  if (file == NULL || width <= 0 || height <= 0) return made;
  fseek(file, 0, SEEK_END);
  const size_t size = (size_t)ftell(file);
  rewind(file);
  uint8_t *bytes = malloc(size);
  made.pixels = malloc((size_t)width * height * 4);
  WebPDecoderConfig config;
  int good = bytes != NULL && made.pixels != NULL && fread(bytes, 1, size, file) == size && WebPInitDecoderConfig(&config);
  if (good) {
    config.options.use_scaling = 1;
    config.options.scaled_width = width, config.options.scaled_height = height;
    config.output.colorspace = MODE_RGBA;
    config.output.is_external_memory = 1;
    config.output.u.RGBA = (WebPRGBABuffer){(uint8_t *)made.pixels, width * 4, (size_t)width * height * 4};
    good = WebPDecode(bytes, size, &config) == VP8_STATUS_OK;
  }
  fclose(file);
  free(bytes);
  if (!good) free(made.pixels), made.pixels = NULL;
  return made;
}

void picture_draw(ui_frame *frame, int x, int y, const picture *shown) {
  if (shown->pixels == NULL) return;
  for (int row = 0; row < shown->height; ++row) {
    if (y + row < 0 || y + row >= (int)frame->rows) continue;
    uint32_t *to = frame->pixels + (size_t)(y + row) * frame->width;
    const uint32_t *from = shown->pixels + (size_t)row * shown->width;
    for (int column = x < 0 ? -x : 0; column < shown->width && x + column < (int)frame->width; ++column) {
      const uint32_t over = from[column], alpha = over >> 24, under = to[x + column];
      if (alpha == 255) { to[x + column] = over; continue; }
      uint32_t mixed = 0xff000000u;
      for (int shift = 0; shift < 24; shift += 8)
        mixed |= ((over >> shift & 255) * alpha + (under >> shift & 255) * (255 - alpha)) / 255 << shift;
      to[x + column] = mixed;
    }
  }
}
