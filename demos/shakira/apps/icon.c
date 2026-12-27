/* A picture file (PNG, JPEG, GIF, BMP, SVG) read at the size it is shown at, over what is in the pixels already. */
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#define STB_IMAGE_IMPLEMENTATION
#include "stb_image.h"
#define NANOSVG_IMPLEMENTATION
#include "nanosvg.h"
#define NANOSVGRAST_IMPLEMENTATION
#include "nanosvgrast.h"

/* The last picture stays: a view asks for it again at every size. */
static char *kept_name;
static uint8_t *kept;
static int kept_w, kept_h;

static uint8_t *load(const char *path, int *w, int *h) {
  if (kept_name != NULL && strcmp(kept_name, path) == 0) return *w = kept_w, *h = kept_h, kept;
  uint8_t *in = NULL;
  const char *end = strrchr(path, '.');
  if (end != NULL && strcasecmp(end, ".svg") == 0) {
    NSVGimage *svg = nsvgParseFromFile(path, "px", 96);
    if (svg == NULL || svg->width <= 0 || svg->height <= 0) return NULL;
    const float by = 1024 / fmaxf(svg->width, svg->height);
    *w = (int)ceilf(svg->width * by), *h = (int)ceilf(svg->height * by);
    NSVGrasterizer *raster = nsvgCreateRasterizer();
    in = calloc((size_t)*w * (size_t)*h, 4);
    if (raster != NULL && in != NULL) nsvgRasterize(raster, svg, 0, 0, by, in, *w, *h, *w * 4);
    if (raster != NULL) nsvgDeleteRasterizer(raster);
    nsvgDelete(svg);
  } else in = stbi_load(path, w, h, NULL, 4);
  if (in == NULL) return NULL;
  free(kept);
  free(kept_name);
  kept = in, kept_w = *w, kept_h = *h, kept_name = strdup(path);
  return in;
}

int icon_size(const char *path, int *size) { return load(path, &size[0], &size[1]) != NULL; }

/* Each pixel is the mean of what it covers, or lies between the four about it where the picture is made larger. */
int icon_read(const char *path, uint8_t *out, int width, int height) {
  int w, h;
  const uint8_t *in = load(path, &w, &h);
  if (in == NULL) return 0;
  const float step_x = (float)w / (float)width, step_y = (float)h / (float)height;
  for (int y = 0; y < height; y++) for (int x = 0; x < width; x++, out += 4) {
    float sum[4] = {0}, all = 0;
    const float x0 = step_x > 1 ? (float)x * step_x : ((float)x + 0.5f) * step_x - 0.5f, y0 = step_y > 1 ? (float)y * step_y : ((float)y + 0.5f) * step_y - 0.5f;
    const float x1 = x0 + fmaxf(step_x, 1), y1 = y0 + fmaxf(step_y, 1);
    for (int v = (int)floorf(y0); (float)v < y1; v++) for (int u = (int)floorf(x0); (float)u < x1; u++) {
      const float part = (fminf(x1, (float)u + 1) - fmaxf(x0, (float)u)) * (fminf(y1, (float)v + 1) - fmaxf(y0, (float)v));
      const int a = u < 0 ? 0 : u >= w ? w - 1 : u, b = v < 0 ? 0 : v >= h ? h - 1 : v;
      const uint8_t *p = in + ((size_t)b * (size_t)w + (size_t)a) * 4;
      for (int c = 0; c < 3; c++) sum[c] += part * (float)p[c] * (float)p[3];
      sum[3] += part * (float)p[3];
      all += part;
    }
    const float alpha = all > 0 ? sum[3] / all / 255 : 0;
    for (int c = 0; c < 3; c++) out[c] = (uint8_t)((sum[3] > 0 ? sum[c] / sum[3] : 0) * alpha + (float)out[c] * (1 - alpha) + 0.5f);
    out[3] = 255;
  }
  return 1;
}
