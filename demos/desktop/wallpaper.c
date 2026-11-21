// The desktop's wallpaper, drawn with cairo: a night sky in Dolly's colours,
// a small moon in its yellow and flat ridges that darken toward the viewer.
// Low in contrast, so that windows and their text stay what one reads.
// Usage: wallpaper WIDTH HEIGHT OUTPUT.png
#include <cairo.h>
#include <math.h>
#include <stdint.h>
#include <stdlib.h>

static uint32_t seed = 20261121;
static double chance(void) {
  seed = seed * 1664525u + 1013904223u;
  return (seed >> 8) / 16777216.0;
}

static void colour(cairo_t *cr, uint32_t rgb) {
  cairo_set_source_rgb(cr, (rgb >> 16) / 255.0, (rgb >> 8 & 255) / 255.0, (rgb & 255) / 255.0);
}

int main(int argc, char **argv) {
  if (argc != 4) return 2;
  const double w = atof(argv[1]), h = atof(argv[2]);
  cairo_surface_t *surface = cairo_image_surface_create(CAIRO_FORMAT_RGB24, (int)w, (int)h);
  cairo_t *cr = cairo_create(surface);
  colour(cr, 0x262626);
  cairo_paint(cr);
  // Sparse stars, a pixel or two each, most of them dim.
  cairo_set_antialias(cr, CAIRO_ANTIALIAS_NONE);
  for (int star = 0; star < 150; star++) {
    const double x = floor(chance() * w), y = floor(chance() * chance() * h * 0.62), size = chance() < 0.2 ? 2 : 1;
    colour(cr, chance() < 0.25 ? 0xb7b1a6 : 0x6f6a61);
    cairo_rectangle(cr, x, y, size, size);
    cairo_fill(cr);
  }
  cairo_set_antialias(cr, CAIRO_ANTIALIAS_DEFAULT);
  colour(cr, 0xf2d45c);
  cairo_arc(cr, w * 0.74, h * 0.27, h * 0.03, 0, 2 * M_PI);
  cairo_fill(cr);

  // Ridges, far to near: each a sum of sines with its own phases, one flat colour.
  static const uint32_t ridge[] = {0x45453f, 0x3a3a35, 0x30302c, 0x2a2a28, 0x1f1f1e};
  for (int layer = 0; layer < 5; layer++) {
    const double base = h * (0.62 + layer * 0.085), height = h * (0.1 + layer * 0.012);
    double phase[4], period[4];
    for (int wave = 0; wave < 4; wave++) {
      phase[wave] = chance() * 2 * M_PI;
      period[wave] = w / ((1.3 + chance()) * (1 << wave));
    }
    cairo_move_to(cr, 0, h);
    for (double x = 0; x <= w; x += 2) {
      double y = 0;
      for (int wave = 0; wave < 4; wave++) y += sin(x / period[wave] * 2 * M_PI + phase[wave]) / (1 << wave);
      cairo_line_to(cr, x, base - height * (0.5 + 0.5 * y / 1.875));
    }
    cairo_line_to(cr, w, h);
    cairo_close_path(cr);
    colour(cr, ridge[layer]);
    cairo_fill(cr);
  }
  return cairo_surface_write_to_png(surface, argv[3]) == CAIRO_STATUS_SUCCESS ? 0 : 1;
}
