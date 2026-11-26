/* Toplevels on the page's one frame: where each is, which is above which and
 * which has the keys, and the frame made of them, of which only what changed
 * is drawn again.
 * SPDX-License-Identifier: LGPL-2.1-or-later
 */
#include "config.h"

#include "gdkprivate-dolly.h"

#include <errno.h>
#include <string.h>

/* The page behind the windows, a floating window's line and its title. */
#define BACKGROUND 0x101010
#define BORDER 0x5c5c5c
#define TITLE_FOCUSED 0x3a3a3a
#define TITLE_UNFOCUSED 0x242424
#define TITLE_TEXT 0xe6e6e6

typedef GdkWindow GdkDollyWindow;
typedef GdkWindowClass GdkDollyWindowClass;
typedef GdkWindowImplClass GdkWindowImplDollyClass;

G_DEFINE_TYPE (GdkDollyWindow, gdk_dolly_window, GDK_TYPE_WINDOW)
G_DEFINE_TYPE (GdkWindowImplDolly, gdk_window_impl_dolly, GDK_TYPE_WINDOW_IMPL)

static void gdk_dolly_window_class_init (GdkDollyWindowClass *class) {}
static void gdk_dolly_window_init (GdkDollyWindow *window) {}
static void gdk_window_impl_dolly_init (GdkWindowImplDolly *impl) {}

static gint screen_width (void) { return _gdk_dolly->lease.width; }
static gint screen_height (void) { return _gdk_dolly->lease.height; }

static gboolean
is_toplevel (GdkWindow *window)
{
  return window->window_type == GDK_WINDOW_TOPLEVEL;
}

static gboolean
on_screen (GdkWindow *window)
{
  return window->window_type == GDK_WINDOW_TOPLEVEL || window->window_type == GDK_WINDOW_TEMP;
}

GdkWindow *
_gdk_dolly_root_window_new (GdkScreen *screen, gint width, gint height)
{
  GdkWindow *window = g_object_new (GDK_TYPE_DOLLY_WINDOW, NULL);
  GdkWindowImplDolly *impl = g_object_new (GDK_TYPE_WINDOW_IMPL_DOLLY, NULL);

  window->impl = GDK_WINDOW_IMPL (impl);
  window->impl_window = window;
  window->visual = gdk_screen_get_system_visual (screen);
  window->window_type = GDK_WINDOW_ROOT;
  window->depth = 24;
  window->width = width;
  window->height = height;
  window->viewable = TRUE;
  impl->wrapper = window;
  _gdk_window_update_size (window);
  return window;
}

void
_gdk_dolly_display_create_window_impl (GdkDisplay *display, GdkWindow *window, GdkWindow *real_parent,
                                       GdkScreen *screen, GdkEventMask event_mask,
                                       GdkWindowAttr *attributes, gint attributes_mask)
{
  GdkWindowImplDolly *impl = g_object_new (GDK_TYPE_WINDOW_IMPL_DOLLY, NULL);

  window->impl = GDK_WINDOW_IMPL (impl);
  impl->wrapper = window;
  impl->hint = GDK_WINDOW_TYPE_HINT_NORMAL;
  /* A child with a surface of its own is drawn nowhere: the frame is made of toplevels. */
  if (!on_screen (window))
    g_warning ("the dolly GDK backend shows no native child window");
}

/* The frame and what changed in it. */

gboolean
_gdk_dolly_window_decorated (GdkWindow *window)
{
  GdkWindowImplDolly *impl = GDK_DOLLY_IMPL (window);

  return is_toplevel (window) && !impl->filling && !impl->fullscreen && !impl->undecorated &&
         (impl->hint == GDK_WINDOW_TYPE_HINT_NORMAL || impl->hint == GDK_WINDOW_TYPE_HINT_DIALOG ||
          impl->hint == GDK_WINDOW_TYPE_HINT_UTILITY);
}

void
_gdk_dolly_window_frame (GdkWindow *window, GdkRectangle *frame)
{
  *frame = (GdkRectangle) { window->x, window->y, window->width, window->height };
  if (_gdk_dolly_window_decorated (window))
    {
      frame->x -= GDK_DOLLY_BORDER;
      frame->y -= GDK_DOLLY_TITLE_HEIGHT;
      frame->width += 2 * GDK_DOLLY_BORDER;
      frame->height += GDK_DOLLY_TITLE_HEIGHT + GDK_DOLLY_BORDER;
    }
}

/* Each of these writes the frame's pixels in the region and says whether any of them changed. */
static gboolean
blit (cairo_surface_t *surface, gint left, gint top, const cairo_region_t *region)
{
  const guchar *data;
  gint stride, width = screen_width (), count = cairo_region_num_rectangles (region), i, x, y;
  guint32 changed = 0;

  cairo_surface_flush (surface);
  data = cairo_image_surface_get_data (surface);
  stride = cairo_image_surface_get_stride (surface);
  for (i = 0; i < count; i++)
    {
      cairo_rectangle_int_t r;
      cairo_region_get_rectangle (region, i, &r);
      for (y = r.y; y < r.y + r.height; y++)
        {
          const guint32 *source = (const guint32 *) (gconstpointer) (data + (gsize) (y - top) * stride) + (r.x - left);
          guint32 *target = _gdk_dolly->frame + (gsize) y * width + r.x;
          /* cairo's pixel has blue lowest, the frame's red. */
          for (x = 0; x < r.width; x++)
            {
              const guint32 pixel = 0xff000000u | (source[x] & 0xff00) | ((source[x] >> 16) & 0xff) | ((source[x] & 0xff) << 16);
              changed |= target[x] ^ pixel;
              target[x] = pixel;
            }
        }
    }
  return changed != 0;
}

/* A window with alpha over what is under it; cairo's colours hold their alpha already. */
static gboolean
blend (cairo_surface_t *surface, gint left, gint top, const cairo_region_t *region)
{
  const guchar *data;
  gint stride, width = screen_width (), count = cairo_region_num_rectangles (region), i, x, y;
  guint32 changed = 0;

  cairo_surface_flush (surface);
  data = cairo_image_surface_get_data (surface);
  stride = cairo_image_surface_get_stride (surface);
  for (i = 0; i < count; i++)
    {
      cairo_rectangle_int_t r;
      cairo_region_get_rectangle (region, i, &r);
      for (y = r.y; y < r.y + r.height; y++)
        {
          const guint32 *source = (const guint32 *) (gconstpointer) (data + (gsize) (y - top) * stride) + (r.x - left);
          guint32 *target = _gdk_dolly->frame + (gsize) y * width + r.x;
          for (x = 0; x < r.width; x++)
            {
              const guint32 s = source[x], alpha = s >> 24, t = target[x];
              guint32 pixel = t;
              if (alpha == 0xff)
                pixel = 0xff000000u | (s & 0xff00) | ((s >> 16) & 0xff) | ((s & 0xff) << 16);
              else if (alpha != 0)
                {
                  const guint32 rest = 255 - alpha;
                  const guint32 red = ((s >> 16) & 0xff) + ((t & 0xff) * rest + 127) / 255;
                  const guint32 green = ((s >> 8) & 0xff) + (((t >> 8) & 0xff) * rest + 127) / 255;
                  const guint32 blue = (s & 0xff) + (((t >> 16) & 0xff) * rest + 127) / 255;
                  pixel = 0xff000000u | (MIN (blue, 255) << 16) | (MIN (green, 255) << 8) | MIN (red, 255);
                }
              changed |= t ^ pixel;
              target[x] = pixel;
            }
        }
    }
  return changed != 0;
}

static gboolean
has_alpha (GdkWindow *window)
{
  return window->visual != NULL && window->visual->depth == 32;
}

static gboolean
fill (guint32 rgb, const cairo_region_t *region)
{
  guint32 pixel = 0xff000000u | (rgb & 0xff00) | ((rgb >> 16) & 0xff) | ((rgb & 0xff) << 16), changed = 0;
  gint width = screen_width (), count = cairo_region_num_rectangles (region), i, x, y;

  for (i = 0; i < count; i++)
    {
      cairo_rectangle_int_t r;
      cairo_region_get_rectangle (region, i, &r);
      for (y = r.y; y < r.y + r.height; y++)
        {
          guint32 *target = _gdk_dolly->frame + (gsize) y * width + r.x;
          for (x = 0; x < r.width; x++)
            {
              changed |= target[x] ^ pixel;
              target[x] = pixel;
            }
        }
    }
  return changed != 0;
}

static void
set_source_rgb (cairo_t *cr, guint32 rgb)
{
  cairo_set_source_rgb (cr, ((rgb >> 16) & 0xff) / 255.0, ((rgb >> 8) & 0xff) / 255.0, (rgb & 0xff) / 255.0);
}

/* A floating window's title: its name and, at the right, the box that closes it. */
static cairo_surface_t *
title_surface (GdkWindow *window)
{
  GdkWindowImplDolly *impl = GDK_DOLLY_IMPL (window);
  const gint width = window->width + 2 * GDK_DOLLY_BORDER, height = GDK_DOLLY_TITLE_HEIGHT;
  const gdouble box = width - height / 2.0;
  cairo_t *cr;

  if (impl->title_surface)
    return impl->title_surface;
  impl->title_surface = cairo_image_surface_create (CAIRO_FORMAT_RGB24, width, height);
  cr = cairo_create (impl->title_surface);
  set_source_rgb (cr, BORDER);
  cairo_paint (cr);
  set_source_rgb (cr, _gdk_dolly->focus == window ? TITLE_FOCUSED : TITLE_UNFOCUSED);
  cairo_rectangle (cr, GDK_DOLLY_BORDER, GDK_DOLLY_BORDER, width - 2 * GDK_DOLLY_BORDER, height - GDK_DOLLY_BORDER);
  cairo_fill (cr);
  set_source_rgb (cr, TITLE_TEXT);
  cairo_set_line_width (cr, 1.5);
  cairo_move_to (cr, box - 4, height / 2.0 - 4);
  cairo_line_to (cr, box + 4, height / 2.0 + 4);
  cairo_move_to (cr, box + 4, height / 2.0 - 4);
  cairo_line_to (cr, box - 4, height / 2.0 + 4);
  cairo_stroke (cr);
  if (impl->title)
    {
      cairo_rectangle (cr, 0, 0, width - height, height);
      cairo_clip (cr);
      cairo_select_font_face (cr, "sans-serif", CAIRO_FONT_SLANT_NORMAL, CAIRO_FONT_WEIGHT_NORMAL);
      cairo_set_font_size (cr, 13);
      cairo_move_to (cr, 8, height - 7);
      cairo_show_text (cr, impl->title);
    }
  cairo_destroy (cr);
  return impl->title_surface;
}

static gboolean
present (gpointer data)
{
  GdkDollyDisplay *display = _gdk_dolly;
  const GdkRectangle screen = { 0, 0, screen_width (), screen_height () };
  cairo_region_t *rest;
  GSList *parts = NULL, *windows = NULL, *p, *w;
  dolly_display_frame frame;
  GList *l;
  gboolean changed = FALSE;
  int status;

  display->present_id = 0;
  /* The first frame is the first window's first paint, with the page behind it. */
  if (display->stale)
    cairo_region_union_rectangle (display->damage, &screen);
  cairo_region_intersect_rectangle (display->damage, &screen);
  if (cairo_region_is_empty (display->damage))
    return G_SOURCE_REMOVE;

  /* From the highest window down, each has what no opaque window above it
   * covers; then from the lowest up they are drawn, so that a window with
   * alpha finds under it what it is drawn over. */
  rest = cairo_region_copy (display->damage);
  for (l = g_list_last (display->stack); l && !cairo_region_is_empty (rest); l = l->prev)
    {
      GdkWindow *window = l->data;
      GdkWindowImplDolly *impl = GDK_DOLLY_IMPL (window);
      GdkRectangle bounds;
      cairo_region_t *part;

      /* A window is in the frame from its first paint on: until then it would be black. */
      if (window->input_only || !impl->painted || impl->surface == NULL)
        continue;
      _gdk_dolly_window_frame (window, &bounds);
      part = cairo_region_copy (rest);
      cairo_region_intersect_rectangle (part, &bounds);
      if (cairo_region_is_empty (part))
        {
          cairo_region_destroy (part);
          continue;
        }
      parts = g_slist_prepend (parts, part);
      windows = g_slist_prepend (windows, window);
      if (!has_alpha (window))
        cairo_region_subtract_rectangle (rest, &bounds);
    }
  changed |= fill (BACKGROUND, rest);
  cairo_region_destroy (rest);
  for (p = parts, w = windows; p; p = p->next, w = w->next)
    {
      GdkWindow *window = w->data;
      cairo_region_t *part = p->data;
      GdkRectangle bounds, client = { window->x, window->y, window->width, window->height };

      if (_gdk_dolly_window_decorated (window))
        {
          cairo_region_t *piece = cairo_region_copy (part);
          _gdk_dolly_window_frame (window, &bounds);
          bounds.height = GDK_DOLLY_TITLE_HEIGHT;
          cairo_region_intersect_rectangle (piece, &bounds);
          changed |= blit (title_surface (window), bounds.x, bounds.y, piece);
          cairo_region_destroy (piece);
          cairo_region_subtract_rectangle (part, &bounds);
          piece = cairo_region_copy (part);
          cairo_region_subtract_rectangle (piece, &client);
          changed |= fill (BORDER, piece);
          cairo_region_destroy (piece);
          cairo_region_intersect_rectangle (part, &client);
        }
      changed |= (has_alpha (window) ? blend : blit) (GDK_DOLLY_IMPL (window)->surface, window->x, window->y, part);
      cairo_region_destroy (part);
    }
  g_slist_free (parts);
  g_slist_free (windows);

  /* A paint that left every pixel as it was (a caret drawn where it was) is
   * not handed over. display@0 takes a whole frame. While a program this one
   * started has the page (EAGAIN), the change waits for the page to come back. */
  status = 0;
  if (changed || display->stale)
    {
      status = dolly_display_begin_frame (display->lease.generation, &frame);
      if (status == 0 && (frame.width != display->lease.width || frame.height != display->lease.height))
        status = -EINVAL;
      if (status == 0)
        {
          memcpy (frame.pixels, display->frame, (gsize) frame.width * frame.height * 4);
          status = dolly_display_present (display->lease.generation, frame.buffer_index);
        }
    }
  display->stale = status != 0;
  if (status == 0)
    {
      cairo_region_destroy (display->damage);
      display->damage = cairo_region_create ();
    }
  return G_SOURCE_REMOVE;
}

void
_gdk_dolly_damage (const GdkRectangle *rectangle)
{
  GdkDollyDisplay *display = _gdk_dolly;

  cairo_region_union_rectangle (display->damage, rectangle);
  /* After the paints of this turn of the loop, so that one frame holds them all. */
  if (display->present_id == 0)
    display->present_id = gdk_threads_add_idle_full (GDK_PRIORITY_REDRAW + 1, present, NULL, NULL);
}

void
_gdk_dolly_damage_all (void)
{
  const GdkRectangle screen = { 0, 0, screen_width (), screen_height () };

  _gdk_dolly->stale = TRUE;
  _gdk_dolly_damage (&screen);
}

static void
damage_window (GdkWindow *window)
{
  GdkRectangle bounds;

  if (!GDK_DOLLY_IMPL (window)->mapped)
    return;
  _gdk_dolly_window_frame (window, &bounds);
  _gdk_dolly_damage (&bounds);
}

static void
title_changed (GdkWindow *window)
{
  GdkWindowImplDolly *impl = GDK_DOLLY_IMPL (window);

  g_clear_pointer (&impl->title_surface, cairo_surface_destroy);
  if (impl->mapped && _gdk_dolly_window_decorated (window))
    {
      const GdkRectangle title = { window->x - GDK_DOLLY_BORDER, window->y - GDK_DOLLY_TITLE_HEIGHT,
                                   window->width + 2 * GDK_DOLLY_BORDER, GDK_DOLLY_TITLE_HEIGHT };
      _gdk_dolly_damage (&title);
    }
}

/* The toplevel whose frame has the point, the highest of them. */
GdkWindow *
_gdk_dolly_window_at (gint x, gint y, gboolean *in_title)
{
  GList *l;

  for (l = g_list_last (_gdk_dolly->stack); l; l = l->prev)
    {
      GdkWindow *window = l->data;
      GdkRectangle bounds;

      /* A point outside the shape a window takes input in (its shadow) goes through it. */
      if (window->input_only ||
          (window->input_shape && !cairo_region_contains_point (window->input_shape, x - window->x, y - window->y)))
        continue;
      _gdk_dolly_window_frame (window, &bounds);
      if (x >= bounds.x && x < bounds.x + bounds.width && y >= bounds.y && y < bounds.y + bounds.height)
        {
          if (in_title)
            *in_title = x < window->x || x >= window->x + window->width ||
                        y < window->y || y >= window->y + window->height;
          return window;
        }
    }
  return NULL;
}

/* Stacking and the keys. */

static gboolean
transient_of (GdkWindow *window, GdkWindow *ancestor)
{
  gint depth;

  for (depth = 0; window && depth < 16; depth++)
    {
      window = GDK_DOLLY_IMPL (window)->transient_for;
      if (window == ancestor)
        return TRUE;
    }
  return FALSE;
}

/* Three layers: the windows that fill the page, the ones that float over them
 * (a click on the main window does not bury its dialogs), and menus, tooltips
 * and other popups above all. */
static gint
layer_of (GdkWindow *window)
{
  GdkWindowImplDolly *impl = GDK_DOLLY_IMPL (window);

  return window->window_type == GDK_WINDOW_TEMP ? 2 : impl->filling || impl->fullscreen ? 0 : 1;
}

/* The window goes above the others of its layer, with the windows that are transient for it. */
void
_gdk_dolly_window_raise (GdkWindow *window)
{
  GdkDollyDisplay *display = _gdk_dolly;
  GList *order = NULL, *l, *o;
  gint layer, raised;

  if (!g_list_find (display->stack, window))
    return;
  for (layer = 0; layer < 3; layer++)
    for (raised = 0; raised < 2; raised++)
      for (l = display->stack; l; l = l->next)
        {
          GdkWindow *other = l->data;
          if (layer_of (other) == layer && (other == window || transient_of (other, window)) == raised)
            order = g_list_prepend (order, other);
        }
  order = g_list_reverse (order);
  for (l = display->stack, o = order; l; l = l->next, o = o->next)
    if (l->data != o->data)
      {
        damage_window (l->data);
        damage_window (o->data);
      }
  g_list_free (display->stack);
  display->stack = order;
}

static gboolean
takes_keys (GdkWindow *window)
{
  return is_toplevel (window) && window->accept_focus && !window->input_only && GDK_DOLLY_IMPL (window)->mapped;
}

void
_gdk_dolly_set_focus (GdkWindow *window)
{
  GdkDollyDisplay *display = _gdk_dolly;
  GdkWindow *old = display->focus;

  if (old == window)
    return;
  display->focus = window;
  if (old)
    {
      if (display->page_focused)
        _gdk_dolly_send_focus (old, FALSE);
      title_changed (old);
    }
  if (window)
    {
      if (display->page_focused)
        _gdk_dolly_send_focus (window, TRUE);
      title_changed (window);
    }
}

static void
focus_highest (void)
{
  GList *l;

  for (l = g_list_last (_gdk_dolly->stack); l; l = l->prev)
    if (takes_keys (l->data))
      break;
  _gdk_dolly_set_focus (l ? l->data : NULL);
}

/* Where a window is. */

static void
send_configure (GdkWindow *window)
{
  GdkEvent *event = gdk_event_new (GDK_CONFIGURE);

  event->configure.window = g_object_ref (window);
  event->configure.x = window->x;
  event->configure.y = window->y;
  event->configure.width = window->width;
  event->configure.height = window->height;
  _gdk_dolly_deliver (event);
}

/* The window is here from now on, and is told so as a server would tell it. */
static void
set_geometry (GdkWindow *window, gint x, gint y, gint width, gint height)
{
  GdkWindowImplDolly *impl = GDK_DOLLY_IMPL (window);

  damage_window (window);
  window->x = x;
  window->y = y;
  if (width != window->width || height != window->height)
    {
      window->width = width;
      window->height = height;
      if (impl->surface)
        {
          /* What was drawn stays in its corner until the program draws the new size. */
          cairo_surface_t *surface = cairo_image_surface_create (cairo_image_surface_get_format (impl->surface), width, height);
          cairo_t *cr = cairo_create (surface);
          cairo_set_source_surface (cr, impl->surface, 0, 0);
          cairo_set_operator (cr, CAIRO_OPERATOR_SOURCE);
          cairo_paint (cr);
          cairo_destroy (cr);
          cairo_surface_destroy (impl->surface);
          impl->surface = surface;
        }
      g_clear_pointer (&impl->title_surface, cairo_surface_destroy);
      _gdk_window_update_size (window);
      gdk_window_invalidate_rect (window, NULL, TRUE);
    }
  damage_window (window);
  if (impl->mapped)
    _gdk_dolly_pointer_window_changed (GDK_CROSSING_NORMAL);
  send_configure (window);
}

/* A program's main window is the page: a normal window that is no other's and
 * may have the screen's size fills it. */
static gboolean
fills_screen (GdkWindow *window)
{
  GdkWindowImplDolly *impl = GDK_DOLLY_IMPL (window);

  if (!is_toplevel (window) || impl->hint != GDK_WINDOW_TYPE_HINT_NORMAL || impl->transient_for || impl->undecorated)
    return FALSE;
  return !(impl->geometry_mask & GDK_HINT_MAX_SIZE) ||
         (impl->geometry.max_width >= screen_width () && impl->geometry.max_height >= screen_height ());
}

/* What a window manager decides: the main window fills the page; a dialog
 * floats, whole on the screen, over its parent unless its program placed it. */
static void
place (GdkWindow *window)
{
  GdkWindowImplDolly *impl = GDK_DOLLY_IMPL (window);
  const gint sw = screen_width (), sh = screen_height ();
  gint x = window->x, y = window->y, width = window->width, height = window->height, top, side;

  if (!is_toplevel (window))
    return;
  if (impl->fullscreen || impl->filling || fills_screen (window))
    {
      if (!impl->fullscreen && !impl->filling)
        {
          impl->restore = (GdkRectangle) { x, y, width, height };
          impl->filling = TRUE;
          gdk_synthesize_window_state (window, 0, GDK_WINDOW_STATE_MAXIMIZED);
        }
      if (x != 0 || y != 0 || width != sw || height != sh)
        set_geometry (window, 0, 0, sw, sh);
      return;
    }
  top = _gdk_dolly_window_decorated (window) ? GDK_DOLLY_TITLE_HEIGHT : 0;
  side = top ? GDK_DOLLY_BORDER : 0;
  width = MAX (MIN (width, sw - 2 * side + window->shadow_left + window->shadow_right), 1);
  height = MAX (MIN (height, sh - top - side + window->shadow_top + window->shadow_bottom), 1);
  if (!impl->placed)
    {
      GdkWindow *parent = impl->transient_for;
      if (parent && GDK_DOLLY_IMPL (parent)->mapped)
        {
          x = parent->x + (parent->width - width) / 2;
          y = parent->y + (parent->height - height) / 2;
        }
      else
        {
          x = (sw - width) / 2;
          y = (sh - height) / 2;
        }
    }
  /* A window that draws its own frame has a shadow around it, which may leave the screen. */
  x = CLAMP (x, side - window->shadow_left, MAX (sw - width - side + window->shadow_right, side - window->shadow_left));
  y = CLAMP (y, top - window->shadow_top, MAX (sh - height - side + window->shadow_bottom, top - window->shadow_top));
  if (x != window->x || y != window->y || width != window->width || height != window->height)
    set_geometry (window, x, y, width, height);
}

void
_gdk_dolly_window_fit_screen (GdkWindow *window)
{
  place (window);
}

/* The user moves a floating window by its title. */
void
_gdk_dolly_window_move (GdkWindow *window, gint x, gint y)
{
  GDK_DOLLY_IMPL (window)->placed = TRUE;
  x = CLAMP (x, GDK_DOLLY_TITLE_HEIGHT - window->width, screen_width () - GDK_DOLLY_TITLE_HEIGHT);
  y = CLAMP (y, GDK_DOLLY_TITLE_HEIGHT, screen_height () - 1);
  if (x != window->x || y != window->y)
    set_geometry (window, x, y, window->width, window->height);
}

/* GdkWindowImpl. */

static cairo_surface_t *
gdk_dolly_window_ref_cairo_surface (GdkWindow *window)
{
  GdkWindowImplDolly *impl = GDK_DOLLY_IMPL (window);

  if (GDK_WINDOW_DESTROYED (window))
    return NULL;
  if (impl->surface == NULL)
    impl->surface = cairo_image_surface_create (has_alpha (window) ? CAIRO_FORMAT_ARGB32 : CAIRO_FORMAT_RGB24,
                                                MAX (window->width, 1), MAX (window->height, 1));
  return cairo_surface_reference (impl->surface);
}

static void
gdk_dolly_window_show (GdkWindow *window, gboolean already_mapped)
{
  GdkDollyDisplay *display = _gdk_dolly;
  GdkWindowImplDolly *impl = GDK_DOLLY_IMPL (window);

  if (!on_screen (window))
    return;
  if (!impl->mapped)
    {
      impl->mapped = TRUE;
      impl->painted = FALSE;
      place (window);
      display->stack = g_list_append (display->stack, window);
      if (window->event_mask & GDK_STRUCTURE_MASK)
        _gdk_make_event (window, GDK_MAP, NULL, FALSE);
    }
  _gdk_dolly_window_raise (window);
  if (takes_keys (window) && window->focus_on_map)
    _gdk_dolly_set_focus (window);
  _gdk_dolly_pointer_window_changed (GDK_CROSSING_NORMAL);
}

static void
gdk_dolly_window_hide (GdkWindow *window)
{
  GdkDollyDisplay *display = _gdk_dolly;
  GdkWindowImplDolly *impl = GDK_DOLLY_IMPL (window);
  GdkDisplay *gdk_display = GDK_DISPLAY (display);

  if (!impl->mapped)
    return;
  damage_window (window);
  impl->mapped = FALSE;
  display->stack = g_list_remove (display->stack, window);
  if (window->event_mask & GDK_STRUCTURE_MASK)
    _gdk_make_event (window, GDK_UNMAP, NULL, FALSE);
  _gdk_display_end_device_grab (gdk_display, display->pointer, _gdk_display_get_next_serial (gdk_display), window, TRUE);
  _gdk_display_end_device_grab (gdk_display, display->keyboard, _gdk_display_get_next_serial (gdk_display), window, TRUE);
  _gdk_dolly_window_gone (window);
  if (display->focus == window)
    {
      GdkWindow *parent = impl->transient_for;
      if (parent && takes_keys (parent))
        _gdk_dolly_set_focus (parent);
      else
        focus_highest ();
    }
  _gdk_window_clear_update_area (window);
}

static void
gdk_dolly_window_move_resize (GdkWindow *window, gboolean with_move, gint x, gint y, gint width, gint height)
{
  GdkWindowImplDolly *impl = GDK_DOLLY_IMPL (window);

  if (!with_move)
    {
      x = window->x;
      y = window->y;
    }
  else if (is_toplevel (window))
    impl->placed = TRUE;
  if (width <= 0)
    width = window->width;
  if (height <= 0)
    height = window->height;
  if (!on_screen (window))
    {
      window->x = x;
      window->y = y;
      window->width = width;
      window->height = height;
      _gdk_window_update_size (window);
      return;
    }
  /* A window that fills the page keeps its place; its program hears where it is. */
  if (impl->mapped && is_toplevel (window) && (impl->filling || impl->fullscreen))
    {
      send_configure (window);
      return;
    }
  set_geometry (window, x, y, width, height);
  if (impl->mapped)
    place (window);
}

static void
gdk_dolly_window_raise (GdkWindow *window)
{
  _gdk_dolly_window_raise (window);
  _gdk_dolly_pointer_window_changed (GDK_CROSSING_NORMAL);
}

static void
gdk_dolly_window_lower (GdkWindow *window)
{
  GdkDollyDisplay *display = _gdk_dolly;

  if (!g_list_find (display->stack, window) || display->stack->data == window)
    return;
  display->stack = g_list_prepend (g_list_remove (display->stack, window), window);
  damage_window (window);
  _gdk_dolly_pointer_window_changed (GDK_CROSSING_NORMAL);
}

static void
gdk_dolly_window_restack_under (GdkWindow *window, GList *native_siblings) {}

static void
gdk_dolly_window_restack_toplevel (GdkWindow *window, GdkWindow *sibling, gboolean above)
{
  if (above)
    gdk_dolly_window_raise (window);
}

static void
gdk_dolly_window_focus (GdkWindow *window, guint32 timestamp)
{
  if (GDK_WINDOW_DESTROYED (window) || !takes_keys (window))
    return;
  gdk_dolly_window_raise (window);
  _gdk_dolly_set_focus (window);
}

static void
gdk_dolly_window_set_type_hint (GdkWindow *window, GdkWindowTypeHint hint)
{
  GDK_DOLLY_IMPL (window)->hint = hint;
}

static GdkWindowTypeHint
gdk_dolly_window_get_type_hint (GdkWindow *window)
{
  return GDK_DOLLY_IMPL (window)->hint;
}

static void
gdk_dolly_window_set_geometry_hints (GdkWindow *window, const GdkGeometry *geometry, GdkWindowHints mask)
{
  GdkWindowImplDolly *impl = GDK_DOLLY_IMPL (window);

  impl->geometry = *geometry;
  impl->geometry_mask = mask;
}

static void
gdk_dolly_window_set_title (GdkWindow *window, const gchar *title)
{
  GdkWindowImplDolly *impl = GDK_DOLLY_IMPL (window);

  g_free (impl->title);
  impl->title = g_strdup (title);
  title_changed (window);
}

static void
gdk_dolly_window_set_transient_for (GdkWindow *window, GdkWindow *parent)
{
  GDK_DOLLY_IMPL (window)->transient_for = parent;
}

static void
gdk_dolly_window_set_decorations (GdkWindow *window, GdkWMDecoration decorations)
{
  GdkWindowImplDolly *impl = GDK_DOLLY_IMPL (window);

  if (impl->undecorated == (decorations == 0))
    return;
  damage_window (window);
  impl->undecorated = decorations == 0;
  damage_window (window);
}

static gboolean
gdk_dolly_window_get_decorations (GdkWindow *window, GdkWMDecoration *decorations)
{
  if (decorations)
    *decorations = _gdk_dolly_window_decorated (window) ? GDK_DECOR_BORDER | GDK_DECOR_TITLE : 0;
  return TRUE;
}

static void
gdk_dolly_window_get_frame_extents (GdkWindow *window, GdkRectangle *rect)
{
  _gdk_dolly_window_frame (window, rect);
}

static void
gdk_dolly_window_set_accept_focus (GdkWindow *window, gboolean accept_focus)
{
  window->accept_focus = accept_focus != FALSE;
}

static void
gdk_dolly_window_set_focus_on_map (GdkWindow *window, gboolean focus_on_map)
{
  window->focus_on_map = focus_on_map != FALSE;
}

static void
gdk_dolly_window_maximize (GdkWindow *window)
{
  GdkWindowImplDolly *impl = GDK_DOLLY_IMPL (window);

  if (GDK_WINDOW_DESTROYED (window) || !is_toplevel (window) || impl->filling)
    return;
  damage_window (window);
  impl->restore = (GdkRectangle) { window->x, window->y, window->width, window->height };
  impl->filling = TRUE;
  gdk_synthesize_window_state (window, 0, GDK_WINDOW_STATE_MAXIMIZED);
  if (impl->mapped)
    {
      place (window);
      _gdk_dolly_window_raise (window);
    }
}

static void
restore (GdkWindow *window)
{
  GdkWindowImplDolly *impl = GDK_DOLLY_IMPL (window);

  if (impl->filling || impl->fullscreen)
    return;
  if (impl->restore.width > 0)
    set_geometry (window, impl->restore.x, impl->restore.y, impl->restore.width, impl->restore.height);
  if (impl->mapped)
    {
      place (window);
      _gdk_dolly_window_raise (window);
    }
}

static void
gdk_dolly_window_unmaximize (GdkWindow *window)
{
  GdkWindowImplDolly *impl = GDK_DOLLY_IMPL (window);

  /* The main window has no other size to go to. */
  if (GDK_WINDOW_DESTROYED (window) || !impl->filling || fills_screen (window))
    return;
  damage_window (window);
  impl->filling = FALSE;
  gdk_synthesize_window_state (window, GDK_WINDOW_STATE_MAXIMIZED, 0);
  restore (window);
}

static void
gdk_dolly_window_fullscreen (GdkWindow *window)
{
  GdkWindowImplDolly *impl = GDK_DOLLY_IMPL (window);

  if (GDK_WINDOW_DESTROYED (window) || !is_toplevel (window) || impl->fullscreen)
    return;
  damage_window (window);
  if (!impl->filling)
    impl->restore = (GdkRectangle) { window->x, window->y, window->width, window->height };
  impl->fullscreen = TRUE;
  gdk_synthesize_window_state (window, 0, GDK_WINDOW_STATE_FULLSCREEN);
  if (impl->mapped)
    {
      place (window);
      _gdk_dolly_window_raise (window);
    }
}

static void
gdk_dolly_window_unfullscreen (GdkWindow *window)
{
  GdkWindowImplDolly *impl = GDK_DOLLY_IMPL (window);

  if (GDK_WINDOW_DESTROYED (window) || !impl->fullscreen)
    return;
  damage_window (window);
  impl->fullscreen = FALSE;
  gdk_synthesize_window_state (window, GDK_WINDOW_STATE_FULLSCREEN, 0);
  restore (window);
}

static GdkWindow *
gdk_dolly_window_get_group (GdkWindow *window)
{
  return GDK_WINDOW_DESTROYED (window) || !is_toplevel (window) ? NULL : window;
}

static void
gdk_dolly_window_set_device_cursor (GdkWindow *window, GdkDevice *device, GdkCursor *cursor)
{
  g_set_object (&GDK_DOLLY_IMPL (window)->cursor, cursor);
  _gdk_dolly_update_cursor ();
}

static void
gdk_dolly_window_get_geometry (GdkWindow *window, gint *x, gint *y, gint *width, gint *height)
{
  if (x)
    *x = window->x;
  if (y)
    *y = window->y;
  if (width)
    *width = window->width;
  if (height)
    *height = window->height;
}

static void
gdk_dolly_window_get_root_coords (GdkWindow *window, gint x, gint y, gint *root_x, gint *root_y)
{
  if (root_x)
    *root_x = x + window->x;
  if (root_y)
    *root_y = y + window->y;
}

static gboolean
gdk_dolly_window_get_device_state (GdkWindow *window, GdkDevice *device, gdouble *x, gdouble *y, GdkModifierType *mask)
{
  GdkWindow *child;

  if (GDK_WINDOW_DESTROYED (window))
    return FALSE;
  GDK_DEVICE_GET_CLASS (device)->query_state (device, window, NULL, &child, NULL, NULL, x, y, mask);
  return child != NULL;
}

/* A program draws into its window's surface itself: the frame is made of the
 * surfaces after the paint, so no copy stands between them. */
static gboolean
gdk_dolly_window_begin_paint (GdkWindow *window)
{
  return FALSE;
}

static void
gdk_dolly_window_end_paint (GdkWindow *window)
{
  GdkWindowImplDolly *impl = GDK_DOLLY_IMPL (window);
  cairo_region_t *region;

  if (!impl->mapped)
    return;
  if (!impl->painted)
    {
      impl->painted = TRUE;
      damage_window (window);
      return;
    }
  region = cairo_region_copy (window->current_paint.region);
  cairo_region_translate (region, window->x, window->y);
  cairo_region_union (_gdk_dolly->damage, region);
  cairo_region_destroy (region);
  _gdk_dolly_damage (&(GdkRectangle) { 0, 0, 0, 0 });
}

static void
gdk_dolly_window_begin_move_drag (GdkWindow *window, GdkDevice *device, gint button, gint root_x, gint root_y,
                                  guint32 timestamp)
{
  GdkDollyDisplay *display = _gdk_dolly;
  GdkWindowImplDolly *impl = GDK_DOLLY_IMPL (window);

  if (GDK_WINDOW_DESTROYED (window) || !is_toplevel (window) || impl->filling || impl->fullscreen)
    return;
  display->title_window = window;
  display->title_close = FALSE;
  display->title_dx = root_x - window->x;
  display->title_dy = root_y - window->y;
}

static void
gdk_dolly_window_destroy (GdkWindow *window, gboolean recursing, gboolean foreign_destroy)
{
  GdkDollyDisplay *display = _gdk_dolly;
  GdkWindowImplDolly *impl = GDK_DOLLY_IMPL (window);
  GList *l;

  gdk_dolly_window_hide (window);
  _gdk_dolly_selection_window_gone (window);
  for (l = display->stack; l; l = l->next)
    {
      GdkWindow *other = l->data;
      if (GDK_DOLLY_IMPL (other)->transient_for == window)
        GDK_DOLLY_IMPL (other)->transient_for = NULL;
    }
  if (impl->surface)
    {
      cairo_surface_finish (impl->surface);
      g_clear_pointer (&impl->surface, cairo_surface_destroy);
    }
  g_clear_pointer (&impl->title_surface, cairo_surface_destroy);
}

static void
gdk_dolly_window_destroy_notify (GdkWindow *window)
{
  if (!GDK_WINDOW_DESTROYED (window))
    _gdk_window_destroy (window, TRUE);
  g_object_unref (window);
}

static void
gdk_window_impl_dolly_finalize (GObject *object)
{
  GdkWindowImplDolly *impl = GDK_WINDOW_IMPL_DOLLY (object);

  g_clear_object (&impl->cursor);
  g_clear_pointer (&impl->surface, cairo_surface_destroy);
  g_clear_pointer (&impl->title_surface, cairo_surface_destroy);
  g_free (impl->title);
  G_OBJECT_CLASS (gdk_window_impl_dolly_parent_class)->finalize (object);
}

/* What the page has no meaning for. */
static void window_nothing (GdkWindow *window) {}
static void window_no_flag (GdkWindow *window, gboolean flag) {}
static void window_no_string (GdkWindow *window, const gchar *string) {}
static void window_no_region (GdkWindow *window, const cairo_region_t *region, gint x, gint y) {}
static cairo_region_t *window_no_shape (GdkWindow *window) { return NULL; }
static void gdk_dolly_window_set_background (GdkWindow *window, cairo_pattern_t *pattern) {}
static GdkEventMask gdk_dolly_window_get_events (GdkWindow *window) { return 0; }
static void gdk_dolly_window_set_events (GdkWindow *window, GdkEventMask mask) {}
static gboolean gdk_dolly_window_reparent (GdkWindow *window, GdkWindow *parent, gint x, gint y) { return FALSE; }
static void gdk_dolly_window_set_icon_list (GdkWindow *window, GList *pixbufs) {}
static void gdk_dolly_window_set_group (GdkWindow *window, GdkWindow *leader) {}
static void gdk_dolly_window_set_functions (GdkWindow *window, GdkWMFunction functions) {}
static void gdk_dolly_window_set_opacity (GdkWindow *window, gdouble opacity) {}
static gboolean gdk_dolly_window_beep (GdkWindow *window) { return FALSE; }
static void gdk_dolly_window_register_dnd (GdkWindow *window) {}
static void gdk_dolly_window_sync_rendering (GdkWindow *window) {}

static void
gdk_dolly_window_begin_resize_drag (GdkWindow *window, GdkWindowEdge edge, GdkDevice *device, gint button,
                                    gint root_x, gint root_y, guint32 timestamp) {}

static GdkDragProtocol
gdk_dolly_window_get_drag_protocol (GdkWindow *window, GdkWindow **target)
{
  return GDK_DRAG_PROTO_NONE;
}

static gboolean
gdk_dolly_window_simulate_key (GdkWindow *window, gint x, gint y, guint keyval, GdkModifierType modifiers,
                               GdkEventType type)
{
  return FALSE;
}

static gboolean
gdk_dolly_window_simulate_button (GdkWindow *window, gint x, gint y, guint button, GdkModifierType modifiers,
                                  GdkEventType type)
{
  return FALSE;
}

static gboolean
gdk_dolly_window_get_property (GdkWindow *window, GdkAtom property, GdkAtom type, gulong offset, gulong length,
                               gint pdelete, GdkAtom *actual_type, gint *actual_format, gint *actual_length,
                               guchar **data)
{
  return FALSE;
}

/* A window has no properties; the one GTK writes here is its answer to this backend's request for the clipboard's text. */
static void
gdk_dolly_window_change_property (GdkWindow *window, GdkAtom property, GdkAtom type, gint format, GdkPropMode mode,
                                  const guchar *data, gint n_elements)
{
  _gdk_dolly_selection_property_changed (property, type, format, data, n_elements);
}

static void gdk_dolly_window_delete_property (GdkWindow *window, GdkAtom property) {}

static void
gdk_window_impl_dolly_class_init (GdkWindowImplDollyClass *class)
{
  G_OBJECT_CLASS (class)->finalize = gdk_window_impl_dolly_finalize;

  class->ref_cairo_surface = gdk_dolly_window_ref_cairo_surface;
  class->show = gdk_dolly_window_show;
  class->hide = gdk_dolly_window_hide;
  class->withdraw = gdk_dolly_window_hide;
  class->set_events = gdk_dolly_window_set_events;
  class->get_events = gdk_dolly_window_get_events;
  class->raise = gdk_dolly_window_raise;
  class->lower = gdk_dolly_window_lower;
  class->restack_under = gdk_dolly_window_restack_under;
  class->restack_toplevel = gdk_dolly_window_restack_toplevel;
  class->move_resize = gdk_dolly_window_move_resize;
  class->set_background = gdk_dolly_window_set_background;
  class->reparent = gdk_dolly_window_reparent;
  class->set_device_cursor = gdk_dolly_window_set_device_cursor;
  class->get_geometry = gdk_dolly_window_get_geometry;
  class->get_root_coords = gdk_dolly_window_get_root_coords;
  class->get_device_state = gdk_dolly_window_get_device_state;
  class->begin_paint = gdk_dolly_window_begin_paint;
  class->end_paint = gdk_dolly_window_end_paint;
  class->shape_combine_region = window_no_region;
  class->input_shape_combine_region = window_no_region;
  class->get_shape = window_no_shape;
  class->get_input_shape = window_no_shape;
  class->destroy = gdk_dolly_window_destroy;
  class->destroy_foreign = window_nothing;
  class->destroy_notify = gdk_dolly_window_destroy_notify;
  class->beep = gdk_dolly_window_beep;
  class->focus = gdk_dolly_window_focus;
  class->set_type_hint = gdk_dolly_window_set_type_hint;
  class->get_type_hint = gdk_dolly_window_get_type_hint;
  class->set_modal_hint = window_no_flag;
  class->set_skip_taskbar_hint = window_no_flag;
  class->set_skip_pager_hint = window_no_flag;
  class->set_urgency_hint = window_no_flag;
  class->set_geometry_hints = gdk_dolly_window_set_geometry_hints;
  class->set_title = gdk_dolly_window_set_title;
  class->set_role = window_no_string;
  class->set_startup_id = window_no_string;
  class->set_transient_for = gdk_dolly_window_set_transient_for;
  class->get_frame_extents = gdk_dolly_window_get_frame_extents;
  class->set_override_redirect = window_no_flag;
  class->set_accept_focus = gdk_dolly_window_set_accept_focus;
  class->set_focus_on_map = gdk_dolly_window_set_focus_on_map;
  class->set_icon_list = gdk_dolly_window_set_icon_list;
  class->set_icon_name = window_no_string;
  class->iconify = window_nothing;
  class->deiconify = window_nothing;
  class->stick = window_nothing;
  class->unstick = window_nothing;
  class->maximize = gdk_dolly_window_maximize;
  class->unmaximize = gdk_dolly_window_unmaximize;
  class->fullscreen = gdk_dolly_window_fullscreen;
  class->unfullscreen = gdk_dolly_window_unfullscreen;
  class->set_keep_above = window_no_flag;
  class->set_keep_below = window_no_flag;
  class->get_group = gdk_dolly_window_get_group;
  class->set_group = gdk_dolly_window_set_group;
  class->set_decorations = gdk_dolly_window_set_decorations;
  class->get_decorations = gdk_dolly_window_get_decorations;
  class->set_functions = gdk_dolly_window_set_functions;
  class->begin_resize_drag = gdk_dolly_window_begin_resize_drag;
  class->begin_move_drag = gdk_dolly_window_begin_move_drag;
  class->set_opacity = gdk_dolly_window_set_opacity;
  class->set_composited = window_no_flag;
  class->register_dnd = gdk_dolly_window_register_dnd;
  class->drag_begin = _gdk_dolly_window_drag_begin;
  class->sync_rendering = gdk_dolly_window_sync_rendering;
  class->simulate_key = gdk_dolly_window_simulate_key;
  class->simulate_button = gdk_dolly_window_simulate_button;
  class->get_property = gdk_dolly_window_get_property;
  class->change_property = gdk_dolly_window_change_property;
  class->delete_property = gdk_dolly_window_delete_property;
  class->get_drag_protocol = gdk_dolly_window_get_drag_protocol;
}
