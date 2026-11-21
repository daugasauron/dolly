// amy-gui's icon, drawn with cairo: an arrow into a tray on a rounded square.
// Usage: amy-gui-icon SIZE OUTPUT.png
#include <cairo.h>
#include <math.h>
#include <stdlib.h>

int main(int argc, char **argv) {
  if (argc != 3) return 2;
  const int size = atoi(argv[1]);
  cairo_surface_t *surface = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, size, size);
  cairo_t *cr = cairo_create(surface);
  cairo_scale(cr, size, size);

  const double r = 0.22;
  cairo_new_sub_path(cr);
  cairo_arc(cr, 1 - r, r, r, -M_PI / 2, 0);
  cairo_arc(cr, 1 - r, 1 - r, r, 0, M_PI / 2);
  cairo_arc(cr, r, 1 - r, r, M_PI / 2, M_PI);
  cairo_arc(cr, r, r, r, M_PI, 3 * M_PI / 2);
  cairo_close_path(cr);
  cairo_set_source_rgb(cr, 0x7a / 255.0, 0xa2 / 255.0, 0xf7 / 255.0);
  cairo_fill(cr);

  cairo_set_source_rgb(cr, 0x16 / 255.0, 0x16 / 255.0, 0x1e / 255.0);
  cairo_set_line_width(cr, 0.11);
  cairo_set_line_cap(cr, CAIRO_LINE_CAP_ROUND);
  cairo_set_line_join(cr, CAIRO_LINE_JOIN_ROUND);
  cairo_move_to(cr, 0.5, 0.2);
  cairo_line_to(cr, 0.5, 0.58);
  cairo_move_to(cr, 0.33, 0.42);
  cairo_line_to(cr, 0.5, 0.59);
  cairo_line_to(cr, 0.67, 0.42);
  cairo_move_to(cr, 0.24, 0.62);
  cairo_line_to(cr, 0.24, 0.78);
  cairo_line_to(cr, 0.76, 0.78);
  cairo_line_to(cr, 0.76, 0.62);
  cairo_stroke(cr);
  return cairo_surface_write_to_png(surface, argv[2]) == CAIRO_STATUS_SUCCESS ? 0 : 1;
}
