// The desktop's wallpaper, drawn with cairo: a night sky in the session's
// palette, a moon and ridges that darken toward the viewer.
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

static void colour(cairo_pattern_t *pattern, double stop, uint32_t rgb, double alpha) {
  cairo_pattern_add_color_stop_rgba(pattern, stop, (rgb >> 16) / 255.0, (rgb >> 8 & 255) / 255.0, (rgb & 255) / 255.0, alpha);
}

int main(int argc, char **argv) {
  if (argc != 4) return 2;
  const double w = atof(argv[1]), h = atof(argv[2]);
  cairo_surface_t *surface = cairo_image_surface_create(CAIRO_FORMAT_RGB24, (int)w, (int)h);
  cairo_t *cr = cairo_create(surface);

  cairo_pattern_t *sky = cairo_pattern_create_linear(0, 0, 0, h);
  colour(sky, 0, 0x16161e, 1);
  colour(sky, 0.55, 0x24283b, 1);
  colour(sky, 0.8, 0x414868, 1);
  colour(sky, 1, 0xbb9af7, 1);
  cairo_set_source(cr, sky);
  cairo_paint(cr);

  for (int star = 0; star < 420; star++) {
    const double x = chance() * w, y = chance() * chance() * h * 0.7, size = 0.4 + chance() * chance() * 1.6;
    cairo_set_source_rgba(cr, 0.75, 0.79, 0.96, 0.25 + chance() * 0.6);
    cairo_arc(cr, x, y, size, 0, 2 * M_PI);
    cairo_fill(cr);
  }

  const double mx = w * 0.72, my = h * 0.3, mr = h * 0.085;
  cairo_pattern_t *glow = cairo_pattern_create_radial(mx, my, mr * 0.9, mx, my, mr * 5);
  colour(glow, 0, 0x7aa2f7, 0.35);
  colour(glow, 0.4, 0xbb9af7, 0.1);
  colour(glow, 1, 0xbb9af7, 0);
  cairo_set_source(cr, glow);
  cairo_paint(cr);
  cairo_pattern_t *moon = cairo_pattern_create_radial(mx - mr * 0.3, my - mr * 0.3, mr * 0.1, mx, my, mr);
  colour(moon, 0, 0xffffff, 1);
  colour(moon, 1, 0xc0caf5, 1);
  cairo_set_source(cr, moon);
  cairo_arc(cr, mx, my, mr, 0, 2 * M_PI);
  cairo_fill(cr);

  // Ridges, far to near: each a sum of sines with its own phases.
  static const uint32_t ridge[] = {0x565f89, 0x414868, 0x2f3549, 0x24283b, 0x1a1b26, 0x15161e};
  for (int layer = 0; layer < 6; layer++) {
    const double base = h * (0.56 + layer * 0.075), height = h * (0.1 + layer * 0.012);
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
    cairo_set_source_rgb(cr, (ridge[layer] >> 16) / 255.0, (ridge[layer] >> 8 & 255) / 255.0, (ridge[layer] & 255) / 255.0);
    cairo_fill(cr);
  }
  return cairo_surface_write_to_png(surface, argv[3]) == CAIRO_STATUS_SUCCESS ? 0 : 1;
}
