/* Cursors: the page has its own, chosen by name; it takes no picture for one.
 * SPDX-License-Identifier: LGPL-2.1-or-later
 */
#include "config.h"

#include "gdkprivate-dolly.h"

#include <string.h>

typedef struct
{
  GdkCursor parent;
  guint32 shape;
} GdkDollyCursor;
typedef GdkCursorClass GdkDollyCursorClass;

GType gdk_dolly_cursor_get_type (void);
G_DEFINE_TYPE (GdkDollyCursor, gdk_dolly_cursor, GDK_TYPE_CURSOR)

static void gdk_dolly_cursor_init (GdkDollyCursor *cursor) {}

static cairo_surface_t *
cursor_get_surface (GdkCursor *cursor, gdouble *x_hot, gdouble *y_hot)
{
  return NULL;
}

static void
gdk_dolly_cursor_class_init (GdkDollyCursorClass *class)
{
  class->get_surface = cursor_get_surface;
}

static const struct { GdkCursorType type; guint32 shape; } typed[] = {
  { GDK_XTERM, DOLLY_DISPLAY_CURSOR_TEXT }, { GDK_HAND1, DOLLY_DISPLAY_CURSOR_POINTER },
  { GDK_HAND2, DOLLY_DISPLAY_CURSOR_POINTER }, { GDK_CROSSHAIR, DOLLY_DISPLAY_CURSOR_CROSSHAIR },
  { GDK_CROSS, DOLLY_DISPLAY_CURSOR_CROSSHAIR }, { GDK_TCROSS, DOLLY_DISPLAY_CURSOR_CROSSHAIR },
  { GDK_WATCH, DOLLY_DISPLAY_CURSOR_WAIT }, { GDK_FLEUR, DOLLY_DISPLAY_CURSOR_MOVE },
  { GDK_QUESTION_ARROW, DOLLY_DISPLAY_CURSOR_HELP }, { GDK_BLANK_CURSOR, DOLLY_DISPLAY_CURSOR_HIDDEN },
  { GDK_SB_H_DOUBLE_ARROW, DOLLY_DISPLAY_CURSOR_EW_RESIZE }, { GDK_LEFT_SIDE, DOLLY_DISPLAY_CURSOR_EW_RESIZE },
  { GDK_RIGHT_SIDE, DOLLY_DISPLAY_CURSOR_EW_RESIZE }, { GDK_SB_V_DOUBLE_ARROW, DOLLY_DISPLAY_CURSOR_NS_RESIZE },
  { GDK_TOP_SIDE, DOLLY_DISPLAY_CURSOR_NS_RESIZE }, { GDK_BOTTOM_SIDE, DOLLY_DISPLAY_CURSOR_NS_RESIZE },
  { GDK_TOP_LEFT_CORNER, DOLLY_DISPLAY_CURSOR_NWSE_RESIZE }, { GDK_BOTTOM_RIGHT_CORNER, DOLLY_DISPLAY_CURSOR_NWSE_RESIZE },
  { GDK_TOP_RIGHT_CORNER, DOLLY_DISPLAY_CURSOR_NESW_RESIZE }, { GDK_BOTTOM_LEFT_CORNER, DOLLY_DISPLAY_CURSOR_NESW_RESIZE },
};

/* CSS's names, which GTK asks for. */
static const struct { const char *name; guint32 shape; } named[] = {
  { "default", DOLLY_DISPLAY_CURSOR_DEFAULT }, { "text", DOLLY_DISPLAY_CURSOR_TEXT },
  { "vertical-text", DOLLY_DISPLAY_CURSOR_TEXT }, { "pointer", DOLLY_DISPLAY_CURSOR_POINTER },
  { "crosshair", DOLLY_DISPLAY_CURSOR_CROSSHAIR }, { "cell", DOLLY_DISPLAY_CURSOR_CROSSHAIR },
  { "none", DOLLY_DISPLAY_CURSOR_HIDDEN }, { "wait", DOLLY_DISPLAY_CURSOR_WAIT },
  { "progress", DOLLY_DISPLAY_CURSOR_PROGRESS }, { "help", DOLLY_DISPLAY_CURSOR_HELP },
  { "move", DOLLY_DISPLAY_CURSOR_MOVE }, { "grab", DOLLY_DISPLAY_CURSOR_MOVE }, { "grabbing", DOLLY_DISPLAY_CURSOR_MOVE },
  { "all-scroll", DOLLY_DISPLAY_CURSOR_MOVE }, { "not-allowed", DOLLY_DISPLAY_CURSOR_NOT_ALLOWED },
  { "no-drop", DOLLY_DISPLAY_CURSOR_NOT_ALLOWED }, { "ns-resize", DOLLY_DISPLAY_CURSOR_NS_RESIZE },
  { "row-resize", DOLLY_DISPLAY_CURSOR_NS_RESIZE }, { "n-resize", DOLLY_DISPLAY_CURSOR_NS_RESIZE },
  { "s-resize", DOLLY_DISPLAY_CURSOR_NS_RESIZE }, { "ew-resize", DOLLY_DISPLAY_CURSOR_EW_RESIZE },
  { "col-resize", DOLLY_DISPLAY_CURSOR_EW_RESIZE }, { "e-resize", DOLLY_DISPLAY_CURSOR_EW_RESIZE },
  { "w-resize", DOLLY_DISPLAY_CURSOR_EW_RESIZE }, { "nwse-resize", DOLLY_DISPLAY_CURSOR_NWSE_RESIZE },
  { "nw-resize", DOLLY_DISPLAY_CURSOR_NWSE_RESIZE }, { "se-resize", DOLLY_DISPLAY_CURSOR_NWSE_RESIZE },
  { "nesw-resize", DOLLY_DISPLAY_CURSOR_NESW_RESIZE }, { "ne-resize", DOLLY_DISPLAY_CURSOR_NESW_RESIZE },
  { "sw-resize", DOLLY_DISPLAY_CURSOR_NESW_RESIZE },
};

static GdkCursor *
cursor_new (GdkDisplay *display, GdkCursorType type, guint32 shape)
{
  GdkDollyCursor *cursor = g_object_new (gdk_dolly_cursor_get_type (), "cursor-type", type, "display", display, NULL);

  cursor->shape = shape;
  return GDK_CURSOR (cursor);
}

GdkCursor *
_gdk_dolly_display_get_cursor_for_type (GdkDisplay *display, GdkCursorType type)
{
  guint32 shape = DOLLY_DISPLAY_CURSOR_DEFAULT;
  gsize i;

  for (i = 0; i < G_N_ELEMENTS (typed); i++)
    if (typed[i].type == type)
      shape = typed[i].shape;
  return cursor_new (display, type, shape);
}

GdkCursor *
_gdk_dolly_display_get_cursor_for_name (GdkDisplay *display, const gchar *name)
{
  gsize i;

  for (i = 0; i < G_N_ELEMENTS (named); i++)
    if (strcmp (named[i].name, name) == 0)
      return cursor_new (display, GDK_CURSOR_IS_PIXMAP, named[i].shape);
  return NULL;
}

GdkCursor *
_gdk_dolly_display_get_cursor_for_surface (GdkDisplay *display, cairo_surface_t *surface, gdouble x, gdouble y)
{
  return cursor_new (display, GDK_CURSOR_IS_PIXMAP, DOLLY_DISPLAY_CURSOR_DEFAULT);
}

guint32
_gdk_dolly_cursor_shape (GdkCursor *cursor)
{
  return ((GdkDollyCursor *) cursor)->shape;
}
