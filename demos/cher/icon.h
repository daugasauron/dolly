/* An icon's file as pixels: PNG through stb_image, SVG through nanosvg (ui.c, enya's icon.c). */
#ifndef CHER_ICON_H
#define CHER_ICON_H
#define STB_IMAGE_IMPLEMENTATION
#define STBI_ONLY_PNG
#define STBI_NO_STDIO
#include "stb_image.h"
#define NANOSVG_IMPLEMENTATION
#include "nanosvg.h"
#define NANOSVGRAST_IMPLEMENTATION
#include "nanosvgrast.h"

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* The file's bytes, their count in *size; NULL where it cannot be read. */
static unsigned char *file_bytes(const char *path, long *size) {
  FILE *file = fopen(path, "rb");
  if (file == NULL) return NULL;
  fseek(file, 0, SEEK_END);
  *size = ftell(file);
  fseek(file, 0, SEEK_SET);
  unsigned char *bytes = malloc((size_t)*size + 1);
  if (bytes != NULL && fread(bytes, 1, (size_t)*size, file) != (size_t)*size) free(bytes), bytes = NULL;
  fclose(file);
  if (bytes != NULL) bytes[*size] = 0;
  return bytes;
}

/* The PNG or SVG file's picture into size * size transparent pixels, RGBA words with straight alpha; -1
 * where it cannot be read. */
static int icon_read(const char *path, int size, uint32_t *pixels) {
  long length;
  unsigned char *bytes = file_bytes(path, &length);
  if (bytes == NULL) return -1;
  int status = -1;
  const char *dot = strrchr(path, '.');
  if (dot != NULL && strcmp(dot, ".svg") == 0) {
    /* nanosvg parses its text in place. */
    NSVGimage *image = nsvgParse((char *)bytes, "px", 96);
    NSVGrasterizer *rasterizer = nsvgCreateRasterizer();
    if (image != NULL && rasterizer != NULL && image->width > 0 && image->height > 0) {
      const float larger = image->width > image->height ? image->width : image->height;
      nsvgRasterize(rasterizer, image, 0, 0, (float)size / larger, (unsigned char *)pixels, size, size, size * 4);
      status = 0;
    }
    if (rasterizer != NULL) nsvgDeleteRasterizer(rasterizer);
    if (image != NULL) nsvgDelete(image);
  } else {
    int width, height, channels;
    unsigned char *decoded = stbi_load_from_memory(bytes, (int)length, &width, &height, &channels, 4);
    if (decoded != NULL) status = 0;
    /* Each of the icon's pixels the mean of the picture's it covers. */
    for (int y = 0; decoded != NULL && y < size; ++y) {
      for (int x = 0; x < size; ++x) {
        const int x0 = x * width / size, x1 = (x + 1) * width / size > x0 ? (x + 1) * width / size : x0 + 1;
        const int y0 = y * height / size, y1 = (y + 1) * height / size > y0 ? (y + 1) * height / size : y0 + 1;
        unsigned sum[4] = {0, 0, 0, 0}, count = 0, alpha = 0;
        for (int sy = y0; sy < y1 && sy < height; ++sy) {
          for (int sx = x0; sx < x1 && sx < width; ++sx) {
            const unsigned char *pixel = decoded + ((size_t)sy * width + sx) * 4;
            for (int channel = 0; channel < 3; ++channel) sum[channel] += pixel[channel] * pixel[3];
            alpha += pixel[3], ++count;
          }
        }
        if (count == 0 || alpha == 0) continue;
        pixels[y * size + x] = sum[0] / alpha | sum[1] / alpha << 8 | sum[2] / alpha << 16 | alpha / count << 24;
      }
    }
    stbi_image_free(decoded);
  }
  free(bytes);
  return status;
}
#endif
