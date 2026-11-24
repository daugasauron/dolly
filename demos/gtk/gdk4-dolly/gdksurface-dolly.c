/* Surfaces on the page's one frame: where each is, which is above which and
 * which toplevel has the keys, and the frame made of them, of which only what
 * changed is composed again and only a change is handed over.
 * SPDX-License-Identifier: LGPL-2.1-or-later
 */
#include "config.h"

#include "gdkprivate-dolly.h"
#include "gdkframeclockidleprivate.h"
#include "gdkpopupprivate.h"
#include "gdktoplevelprivate.h"
#include "gdktoplevelsizeprivate.h"

#include <errno.h>
#include <string.h>

/* The page behind the surfaces, a floating toplevel's line and its title. */
#define BACKGROUND 0x101010
#define BORDER 0x5c5c5c
#define TITLE_FOCUSED 0x3a3a3a
#define TITLE_UNFOCUSED 0x242424
#define TITLE_TEXT 0xe6e6e6

typedef GdkSurfaceClass GdkDollySurfaceClass;
GType gdk_dolly_surface_get_type (void);
G_DEFINE_ABSTRACT_TYPE (GdkDollySurface, gdk_dolly_surface, GDK_TYPE_SURFACE)

static int page_width (void) { return _gdk_dolly->lease.width; }
static int page_height (void) { return _gdk_dolly->lease.height; }

void
_gdk_dolly_surface_origin (GdkSurface *surface, int *x, int *y)
{
  int depth;

  *x = *y = 0;
  for (depth = 0; surface->parent && depth < 32; depth++)
    {
      *x += surface->x;
      *y += surface->y;
      surface = surface->parent;
    }
  *x += GDK_DOLLY_SURFACE (surface)->x;
  *y += GDK_DOLLY_SURFACE (surface)->y;
}

/* The frame and what changed in it. */

gboolean
_gdk_dolly_surface_decorated (GdkSurface *surface)
{
  GdkDollySurface *impl = GDK_DOLLY_SURFACE (surface);

  return GDK_IS_TOPLEVEL (surface) && impl->decorated && !impl->filling && !impl->fullscreen;
}

void
_gdk_dolly_surface_frame (GdkSurface *surface, GdkRectangle *frame)
{
  int x, y;

  _gdk_dolly_surface_origin (surface, &x, &y);
  *frame = (GdkRectangle) { x, y, surface->width, surface->height };
  if (_gdk_dolly_surface_decorated (surface))
    {
      frame->x -= GDK_DOLLY_BORDER;
      frame->y -= GDK_DOLLY_TITLE_HEIGHT;
      frame->width += 2 * GDK_DOLLY_BORDER;
      frame->height += GDK_DOLLY_TITLE_HEIGHT + GDK_DOLLY_BORDER;
    }
}

static guint32
page_pixel (guint32 rgb)
{
  return 0xff000000u | (rgb & 0xff00) | ((rgb >> 16) & 0xff) | ((rgb & 0xff) << 16);
}

/* Each of these writes the frame's pixels in the region and says whether any of them changed. */

/* An opaque surface: cairo's pixel has blue lowest, the frame's red. */
static gboolean
blit (cairo_surface_t *source, int left, int top, const cairo_region_t *region)
{
  const guchar *data;
  int stride, width = page_width (), count = cairo_region_num_rectangles (region), i, x, y;
  guint32 changed = 0;

  cairo_surface_flush (source);
  data = cairo_image_surface_get_data (source);
  stride = cairo_image_surface_get_stride (source);
  for (i = 0; i < count; i++)
    {
      cairo_rectangle_int_t r;
      cairo_region_get_rectangle (region, i, &r);
      for (y = r.y; y < r.y + r.height; y++)
        {
          const guint32 *from = (const guint32 *) (gconstpointer) (data + (gsize) (y - top) * stride) + (r.x - left);
          guint32 *to = _gdk_dolly->frame + (gsize) y * width + r.x;
          for (x = 0; x < r.width; x++)
            {
              const guint32 pixel = page_pixel (from[x]);
              changed |= to[x] ^ pixel;
              to[x] = pixel;
            }
        }
    }
  return changed != 0;
}

/* A surface with alpha over what is under it; cairo's colours hold their alpha already. */
static gboolean
blend (cairo_surface_t *source, int left, int top, const cairo_region_t *region)
{
  const guchar *data;
  int stride, width = page_width (), count = cairo_region_num_rectangles (region), i, x, y;
  guint32 changed = 0;

  cairo_surface_flush (source);
  data = cairo_image_surface_get_data (source);
  stride = cairo_image_surface_get_stride (source);
  for (i = 0; i < count; i++)
    {
      cairo_rectangle_int_t r;
      cairo_region_get_rectangle (region, i, &r);
      for (y = r.y; y < r.y + r.height; y++)
        {
          const guint32 *from = (const guint32 *) (gconstpointer) (data + (gsize) (y - top) * stride) + (r.x - left);
          guint32 *to = _gdk_dolly->frame + (gsize) y * width + r.x;
          for (x = 0; x < r.width; x++)
            {
              const guint32 s = from[x], alpha = s >> 24, t = to[x];
              guint32 pixel = t;
              if (alpha == 0xff)
                pixel = page_pixel (s);
              else if (alpha != 0)
                {
                  const guint32 rest = 255 - alpha;
                  const guint32 red = ((s >> 16) & 0xff) + ((t & 0xff) * rest + 127) / 255;
                  const guint32 green = ((s >> 8) & 0xff) + (((t >> 8) & 0xff) * rest + 127) / 255;
                  const guint32 blue = (s & 0xff) + (((t >> 16) & 0xff) * rest + 127) / 255;
                  pixel = 0xff000000u | (MIN (blue, 255) << 16) | (MIN (green, 255) << 8) | MIN (red, 255);
                }
              changed |= t ^ pixel;
              to[x] = pixel;
            }
        }
    }
  return changed != 0;
}

static gboolean
fill (guint32 rgb, const cairo_region_t *region)
{
  const guint32 pixel = page_pixel (rgb);
  int width = page_width (), count = cairo_region_num_rectangles (region), i, x, y;
  guint32 changed = 0;

  for (i = 0; i < count; i++)
    {
      cairo_rectangle_int_t r;
      cairo_region_get_rectangle (region, i, &r);
      for (y = r.y; y < r.y + r.height; y++)
        {
          guint32 *to = _gdk_dolly->frame + (gsize) y * width + r.x;
          for (x = 0; x < r.width; x++)
            {
              changed |= to[x] ^ pixel;
              to[x] = pixel;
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

/* A floating toplevel's title, when GTK draws none: its name and, at the right, the box that closes it. */
static cairo_surface_t *
title_surface (GdkSurface *surface)
{
  GdkDollySurface *impl = GDK_DOLLY_SURFACE (surface);
  const int width = surface->width + 2 * GDK_DOLLY_BORDER, height = GDK_DOLLY_TITLE_HEIGHT;
  const double box = width - height / 2.0;
  cairo_t *cr;

  if (impl->title_surface)
    return impl->title_surface;
  impl->title_surface = cairo_image_surface_create (CAIRO_FORMAT_RGB24, width, height);
  cr = cairo_create (impl->title_surface);
  set_source_rgb (cr, BORDER);
  cairo_paint (cr);
  set_source_rgb (cr, _gdk_dolly->focus == surface ? TITLE_FOCUSED : TITLE_UNFOCUSED);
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
opaque (GdkSurface *surface)
{
  return gdk_surface_is_opaque (surface);
}

static gboolean
present (gpointer data)
{
  GdkDollyDisplay *display = _gdk_dolly;
  const GdkRectangle page = { 0, 0, page_width (), page_height () };
  cairo_region_t *rest;
  GSList *parts = NULL, *surfaces = NULL, *p, *s;
  dolly_display_frame frame;
  gboolean changed = FALSE;
  GList *l;
  int status;

  display->present_id = 0;
  /* The first frame is the first surface's first paint, with the page behind it. */
  if (display->stale)
    cairo_region_union_rectangle (display->damage, &page);
  cairo_region_intersect_rectangle (display->damage, &page);
  if (cairo_region_is_empty (display->damage))
    return G_SOURCE_REMOVE;

  /* From the highest surface down, each has what no opaque surface above it
   * covers; then from the lowest up they are drawn, so that a surface with
   * alpha finds under it what it is drawn over. */
  rest = cairo_region_copy (display->damage);
  for (l = g_list_last (display->stack); l && !cairo_region_is_empty (rest); l = l->prev)
    {
      GdkSurface *surface = l->data;
      GdkDollySurface *impl = GDK_DOLLY_SURFACE (surface);
      GdkRectangle bounds;
      cairo_region_t *part;

      /* A surface is in the frame from its first paint on: until then it would be empty. */
      if (!impl->painted || impl->buffer == NULL)
        continue;
      _gdk_dolly_surface_frame (surface, &bounds);
      part = cairo_region_copy (rest);
      cairo_region_intersect_rectangle (part, &bounds);
      if (cairo_region_is_empty (part))
        {
          cairo_region_destroy (part);
          continue;
        }
      parts = g_slist_prepend (parts, part);
      surfaces = g_slist_prepend (surfaces, surface);
      if (opaque (surface))
        cairo_region_subtract_rectangle (rest, &bounds);
    }
  changed |= fill (BACKGROUND, rest);
  cairo_region_destroy (rest);
  for (p = parts, s = surfaces; p; p = p->next, s = s->next)
    {
      GdkSurface *surface = s->data;
      cairo_region_t *part = p->data;
      GdkRectangle bounds, client;
      int x, y;

      _gdk_dolly_surface_origin (surface, &x, &y);
      client = (GdkRectangle) { x, y, surface->width, surface->height };
      if (_gdk_dolly_surface_decorated (surface))
        {
          cairo_region_t *piece = cairo_region_copy (part);
          _gdk_dolly_surface_frame (surface, &bounds);
          bounds.height = GDK_DOLLY_TITLE_HEIGHT;
          cairo_region_intersect_rectangle (piece, &bounds);
          changed |= blit (title_surface (surface), bounds.x, bounds.y, piece);
          cairo_region_destroy (piece);
          cairo_region_subtract_rectangle (part, &bounds);
          piece = cairo_region_copy (part);
          cairo_region_subtract_rectangle (piece, &client);
          changed |= fill (BORDER, piece);
          cairo_region_destroy (piece);
          cairo_region_intersect_rectangle (part, &client);
        }
      changed |= (opaque (surface) ? blit : blend) (GDK_DOLLY_SURFACE (surface)->buffer, x, y, part);
      cairo_region_destroy (part);
    }
  g_slist_free (parts);
  g_slist_free (surfaces);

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
    display->present_id = g_idle_add_full (GDK_PRIORITY_REDRAW + 1, present, NULL, NULL);
}

/* The page may show something else: all of the frame is handed over again. */
void
_gdk_dolly_damage_all (void)
{
  const GdkRectangle page = { 0, 0, page_width (), page_height () };

  _gdk_dolly->stale = TRUE;
  _gdk_dolly_damage (&page);
}

/* A surface and the popups on it: popups move with their parents. */
static void
damage_surface (GdkSurface *surface)
{
  GdkRectangle bounds;
  GList *l;

  if (!GDK_DOLLY_SURFACE (surface)->mapped)
    return;
  _gdk_dolly_surface_frame (surface, &bounds);
  _gdk_dolly_damage (&bounds);
  for (l = surface->children; l; l = l->next)
    damage_surface (l->data);
}

static void
title_changed (GdkSurface *surface)
{
  GdkDollySurface *impl = GDK_DOLLY_SURFACE (surface);

  g_clear_pointer (&impl->title_surface, cairo_surface_destroy);
  if (impl->mapped && _gdk_dolly_surface_decorated (surface))
    {
      GdkRectangle title;
      _gdk_dolly_surface_frame (surface, &title);
      title.height = GDK_DOLLY_TITLE_HEIGHT;
      _gdk_dolly_damage (&title);
    }
}

/* The surface whose frame has the point, the highest of them. */
GdkSurface *
_gdk_dolly_surface_at (int x, int y, gboolean *in_title)
{
  GList *l;

  for (l = g_list_last (_gdk_dolly->stack); l; l = l->prev)
    {
      GdkSurface *surface = l->data;
      GdkRectangle bounds;
      int left, top;

      _gdk_dolly_surface_origin (surface, &left, &top);
      /* A point outside the region a surface takes input in (its shadow) goes through it. */
      if (surface->input_region && x >= left && y >= top &&
          !cairo_region_contains_point (surface->input_region, x - left, y - top))
        continue;
      _gdk_dolly_surface_frame (surface, &bounds);
      if (x >= bounds.x && x < bounds.x + bounds.width && y >= bounds.y && y < bounds.y + bounds.height)
        {
          if (in_title)
            *in_title = x < left || x >= left + surface->width || y < top || y >= top + surface->height;
          return surface;
        }
    }
  return NULL;
}

/* Stacking and the keys. */

static GdkSurface *
toplevel_of (GdkSurface *surface)
{
  int depth;

  for (depth = 0; surface->parent && depth < 32; depth++)
    surface = surface->parent;
  return surface;
}

static gboolean
transient_of (GdkSurface *surface, GdkSurface *ancestor)
{
  int depth;

  surface = toplevel_of (surface);
  for (depth = 0; surface && depth < 16; depth++)
    {
      surface = GDK_DOLLY_SURFACE (surface)->transient_for;
      if (surface == ancestor)
        return TRUE;
    }
  return FALSE;
}

/* Three layers: the toplevels that fill the page, the ones that float over
 * them (a click on the main window does not bury its dialogs), and popups
 * (menus, popovers, tooltips) above all. */
static int
layer_of (GdkSurface *surface)
{
  GdkDollySurface *impl = GDK_DOLLY_SURFACE (surface);

  return GDK_IS_POPUP (surface) ? 2 : impl->filling || impl->fullscreen ? 0 : 1;
}

/* The surface goes above the others of its layer, with the toplevels that are transient for it. */
void
_gdk_dolly_surface_raise (GdkSurface *surface)
{
  GdkDollyDisplay *display = _gdk_dolly;
  GList *order = NULL, *l, *o;
  int layer, raised;

  if (!g_list_find (display->stack, surface))
    return;
  for (layer = 0; layer < 3; layer++)
    for (raised = 0; raised < 2; raised++)
      for (l = display->stack; l; l = l->next)
        {
          GdkSurface *other = l->data;
          if (layer_of (other) == layer && (other == surface || transient_of (other, surface)) == raised)
            order = g_list_prepend (order, other);
        }
  order = g_list_reverse (order);
  for (l = display->stack, o = order; l; l = l->next, o = o->next)
    if (l->data != o->data)
      {
        damage_surface (l->data);
        damage_surface (o->data);
      }
  g_list_free (display->stack);
  display->stack = order;
}

static gboolean
takes_keys (GdkSurface *surface)
{
  return GDK_IS_TOPLEVEL (surface) && GDK_DOLLY_SURFACE (surface)->mapped && !GDK_SURFACE_DESTROYED (surface);
}

void
_gdk_dolly_set_focus (GdkSurface *surface)
{
  GdkDollyDisplay *display = _gdk_dolly;
  GdkSurface *old = display->focus;

  if (old == surface)
    return;
  display->focus = surface;
  if (old)
    {
      if (display->page_focused)
        _gdk_dolly_send_focus (old, FALSE);
      title_changed (old);
    }
  if (surface)
    {
      if (display->page_focused)
        _gdk_dolly_send_focus (surface, TRUE);
      title_changed (surface);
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

/* Where a surface is and how large. */

/* A popup's place is relative to its parent; a toplevel's is on the page. */
static void
set_geometry (GdkSurface *surface, int x, int y, int width, int height)
{
  GdkDollySurface *impl = GDK_DOLLY_SURFACE (surface);
  const gboolean resized = width != surface->width || height != surface->height;

  damage_surface (surface);
  if (surface->parent)
    {
      surface->x = x;
      surface->y = y;
    }
  else
    {
      impl->x = x;
      impl->y = y;
    }
  if (resized)
    {
      surface->width = width;
      surface->height = height;
      if (impl->buffer)
        {
          /* What was painted stays in its corner until the program paints the new size. */
          cairo_surface_t *buffer = cairo_image_surface_create (CAIRO_FORMAT_ARGB32, MAX (width, 1), MAX (height, 1));
          cairo_t *cr = cairo_create (buffer);
          cairo_set_source_surface (cr, impl->buffer, 0, 0);
          cairo_set_operator (cr, CAIRO_OPERATOR_SOURCE);
          cairo_paint (cr);
          cairo_destroy (cr);
          cairo_surface_destroy (impl->buffer);
          impl->buffer = buffer;
        }
      g_clear_pointer (&impl->title_surface, cairo_surface_destroy);
      _gdk_surface_update_size (surface);
      gdk_surface_invalidate_rect (surface, NULL);
    }
  damage_surface (surface);
  if (impl->mapped)
    _gdk_dolly_pointer_changed (GDK_CROSSING_NORMAL);
}

/* What a window manager decides: a toplevel that is no other's and may take
 * any size is the program's main window, and the page; a dialog floats,
 * whole on the page, over its parent unless its program placed it. */
static gboolean
fills_page (GdkSurface *surface)
{
  GdkDollySurface *impl = GDK_DOLLY_SURFACE (surface);

  return !impl->transient_for && !surface->modal_hint && impl->resizable;
}

static void
set_filling (GdkSurface *surface, gboolean filling)
{
  GdkDollySurface *impl = GDK_DOLLY_SURFACE (surface);

  if (impl->filling == filling)
    return;
  damage_surface (surface);
  impl->filling = filling;
  if (filling)
    gdk_synthesize_surface_state (surface, 0, GDK_TOPLEVEL_STATE_MAXIMIZED);
  else
    gdk_synthesize_surface_state (surface, GDK_TOPLEVEL_STATE_MAXIMIZED, 0);
}

static void
compute_toplevel_size (GdkSurface *surface)
{
  GdkDollySurface *impl = GDK_DOLLY_SURFACE (surface);
  const int pw = page_width (), ph = page_height ();
  const gboolean covers = impl->filling || impl->fullscreen;
  const int top = covers || !impl->decorated ? 0 : GDK_DOLLY_TITLE_HEIGHT;
  const int side = top ? GDK_DOLLY_BORDER : 0;
  GdkToplevelSize size;
  int x = impl->x, y = impl->y, width, height;

  impl->layout_dirty = FALSE;
  gdk_toplevel_size_init (&size, pw - 2 * side, ph - top - side);
  gdk_toplevel_notify_compute_size (GDK_TOPLEVEL (surface), &size);
  if (size.shadow.is_valid)
    {
      impl->shadow_left = size.shadow.left;
      impl->shadow_right = size.shadow.right;
      impl->shadow_top = size.shadow.top;
      impl->shadow_bottom = size.shadow.bottom;
    }
  if (impl->resizable)
    {
      impl->geometry.min_width = size.min_width;
      impl->geometry.min_height = size.min_height;
      impl->geometry_mask = GDK_HINT_MIN_SIZE;
    }
  else
    {
      impl->geometry.min_width = impl->geometry.max_width = size.width;
      impl->geometry.min_height = impl->geometry.max_height = size.height;
      impl->geometry_mask = GDK_HINT_MIN_SIZE | GDK_HINT_MAX_SIZE;
    }

  if (covers)
    {
      /* A shadow GTK still draws is off the page. */
      x = -impl->shadow_left;
      y = -impl->shadow_top;
      width = pw + impl->shadow_left + impl->shadow_right;
      height = ph + impl->shadow_top + impl->shadow_bottom;
    }
  else
    {
      gdk_surface_constrain_size (&impl->geometry, impl->geometry_mask, size.width, size.height, &width, &height);
      width = MAX (MIN (width, pw - 2 * side + impl->shadow_left + impl->shadow_right), 1);
      height = MAX (MIN (height, ph - top - side + impl->shadow_top + impl->shadow_bottom), 1);
      if (!impl->placed)
        {
          GdkSurface *parent = impl->transient_for;
          if (parent && GDK_DOLLY_SURFACE (parent)->mapped)
            {
              x = GDK_DOLLY_SURFACE (parent)->x + (parent->width - width) / 2;
              y = GDK_DOLLY_SURFACE (parent)->y + (parent->height - height) / 2;
            }
          else
            {
              x = (pw - width) / 2;
              y = (ph - height) / 2;
            }
        }
      /* A shadow may leave the page; what it is around may not. */
      x = CLAMP (x, side - impl->shadow_left, MAX (pw - width - side + impl->shadow_right, side - impl->shadow_left));
      y = CLAMP (y, top - impl->shadow_top, MAX (ph - height - side + impl->shadow_bottom, top - impl->shadow_top));
    }
  if (x != impl->x || y != impl->y || width != surface->width || height != surface->height)
    set_geometry (surface, x, y, width, height);
}

void
_gdk_dolly_surface_fit_page (GdkSurface *surface)
{
  if (GDK_IS_TOPLEVEL (surface))
    {
      GDK_DOLLY_SURFACE (surface)->layout_dirty = TRUE;
      gdk_surface_request_layout (surface);
    }
}

/* The user moves a floating toplevel by its title, or by GTK's own. */
void
_gdk_dolly_surface_move (GdkSurface *surface, int x, int y)
{
  GdkDollySurface *impl = GDK_DOLLY_SURFACE (surface);

  impl->placed = TRUE;
  x = CLAMP (x, GDK_DOLLY_TITLE_HEIGHT - surface->width, page_width () - GDK_DOLLY_TITLE_HEIGHT);
  y = CLAMP (y, _gdk_dolly_surface_decorated (surface) ? GDK_DOLLY_TITLE_HEIGHT : -impl->shadow_top, page_height () - 1);
  if (x != impl->x || y != impl->y)
    set_geometry (surface, x, y, surface->width, surface->height);
}

static void
map (GdkSurface *surface)
{
  GdkDollyDisplay *display = _gdk_dolly;
  GdkDollySurface *impl = GDK_DOLLY_SURFACE (surface);

  if (impl->mapped)
    return;
  impl->mapped = TRUE;
  impl->painted = FALSE;
  display->stack = g_list_append (display->stack, surface);
  gdk_surface_set_is_mapped (surface, TRUE);
  gdk_surface_invalidate_rect (surface, NULL);
}

/* GdkSurface. */

static void gdk_dolly_surface_init (GdkDollySurface *impl) {}

static void
gdk_dolly_surface_hide (GdkSurface *surface)
{
  GdkDollyDisplay *display = _gdk_dolly;
  GdkDollySurface *impl = GDK_DOLLY_SURFACE (surface);
  GdkSeat *seat = gdk_display_get_default_seat (surface->display);

  if (!impl->mapped)
    return;
  damage_surface (surface);
  impl->mapped = FALSE;
  display->stack = g_list_remove (display->stack, surface);
  if (impl->grabbed)
    gdk_seat_ungrab (seat, surface);
  impl->grabbed = FALSE;
  _gdk_dolly_surface_gone (surface);
  if (display->focus == surface)
    {
      GdkSurface *parent = impl->transient_for;
      if (parent && takes_keys (parent))
        _gdk_dolly_set_focus (parent);
      else
        focus_highest ();
    }
}

static void
gdk_dolly_surface_get_geometry (GdkSurface *surface, int *x, int *y, int *width, int *height)
{
  int left, top;

  _gdk_dolly_surface_origin (surface, &left, &top);
  if (x)
    *x = surface->parent ? surface->x : left;
  if (y)
    *y = surface->parent ? surface->y : top;
  if (width)
    *width = surface->width;
  if (height)
    *height = surface->height;
}

static void
gdk_dolly_surface_get_root_coords (GdkSurface *surface, int x, int y, int *root_x, int *root_y)
{
  int left, top;

  _gdk_dolly_surface_origin (surface, &left, &top);
  if (root_x)
    *root_x = x + left;
  if (root_y)
    *root_y = y + top;
}

static gboolean
gdk_dolly_surface_get_device_state (GdkSurface *surface, GdkDevice *device, double *x, double *y,
                                    GdkModifierType *mask)
{
  int left, top;

  if (GDK_SURFACE_DESTROYED (surface))
    return FALSE;
  _gdk_dolly_surface_origin (surface, &left, &top);
  *x = _gdk_dolly->x - left;
  *y = _gdk_dolly->y - top;
  if (mask)
    *mask = _gdk_dolly->state;
  return *x >= 0 && *y >= 0 && *x < surface->width && *y < surface->height;
}

/* GdkSurface keeps the region; it is read where the pointer is decided. */
static void
gdk_dolly_surface_set_input_region (GdkSurface *surface, cairo_region_t *region)
{
  _gdk_dolly_pointer_changed (GDK_CROSSING_NORMAL);
}

static void
gdk_dolly_surface_destroy (GdkSurface *surface, gboolean foreign_destroy)
{
  GdkDollySurface *impl = GDK_DOLLY_SURFACE (surface);
  GList *l;

  gdk_dolly_surface_hide (surface);
  for (l = _gdk_dolly->stack; l; l = l->next)
    if (GDK_DOLLY_SURFACE (l->data)->transient_for == surface)
      GDK_DOLLY_SURFACE (l->data)->transient_for = NULL;
  impl->transient_for = NULL;
  if (impl->buffer)
    {
      cairo_surface_finish (impl->buffer);
      g_clear_pointer (&impl->buffer, cairo_surface_destroy);
    }
  g_clear_pointer (&impl->title_surface, cairo_surface_destroy);
}

static void
gdk_dolly_surface_destroy_notify (GdkSurface *surface)
{
  if (!GDK_SURFACE_DESTROYED (surface))
    _gdk_surface_destroy (surface, TRUE);
  g_object_unref (surface);
}

static gboolean gdk_dolly_surface_beep (GdkSurface *surface) { return FALSE; }

/* A drag has no other program's surface to go to; GTK is told none can begin. */
static GdkDrag *
gdk_dolly_surface_drag_begin (GdkSurface *surface, GdkDevice *device, GdkContentProvider *content,
                              GdkDragAction actions, double dx, double dy)
{
  return NULL;
}

static void
gdk_dolly_surface_request_layout (GdkSurface *surface)
{
  GDK_DOLLY_SURFACE (surface)->layout_dirty = TRUE;
}

static gboolean
gdk_dolly_surface_compute_size (GdkSurface *surface)
{
  if (GDK_IS_TOPLEVEL (surface) && GDK_DOLLY_SURFACE (surface)->layout_dirty)
    compute_toplevel_size (surface);
  return FALSE;
}

static void
gdk_dolly_surface_finalize (GObject *object)
{
  GdkDollySurface *impl = GDK_DOLLY_SURFACE (object);

  g_clear_object (&impl->cursor);
  g_clear_pointer (&impl->buffer, cairo_surface_destroy);
  g_clear_pointer (&impl->title_surface, cairo_surface_destroy);
  g_free (impl->title);
  G_OBJECT_CLASS (gdk_dolly_surface_parent_class)->finalize (object);
}

static void
gdk_dolly_surface_class_init (GdkDollySurfaceClass *class)
{
  G_OBJECT_CLASS (class)->finalize = gdk_dolly_surface_finalize;

  class->hide = gdk_dolly_surface_hide;
  class->get_geometry = gdk_dolly_surface_get_geometry;
  class->get_root_coords = gdk_dolly_surface_get_root_coords;
  class->get_device_state = gdk_dolly_surface_get_device_state;
  class->set_input_region = gdk_dolly_surface_set_input_region;
  class->destroy = gdk_dolly_surface_destroy;
  class->beep = gdk_dolly_surface_beep;
  class->destroy_notify = gdk_dolly_surface_destroy_notify;
  class->drag_begin = gdk_dolly_surface_drag_begin;
  class->request_layout = gdk_dolly_surface_request_layout;
  class->compute_size = gdk_dolly_surface_compute_size;
}

/* Toplevels. */

typedef GdkDollySurface GdkDollyToplevel;
typedef GdkDollySurfaceClass GdkDollyToplevelClass;
static void gdk_dolly_toplevel_iface_init (GdkToplevelInterface *iface);
G_DEFINE_TYPE_WITH_CODE (GdkDollyToplevel, gdk_dolly_toplevel, gdk_dolly_surface_get_type (),
                         G_IMPLEMENT_INTERFACE (GDK_TYPE_TOPLEVEL, gdk_dolly_toplevel_iface_init))

static void
gdk_dolly_toplevel_init (GdkDollyToplevel *impl)
{
  impl->decorated = TRUE;
  impl->resizable = TRUE;
}

static void
gdk_dolly_toplevel_constructed (GObject *object)
{
  GdkFrameClock *frame_clock = _gdk_frame_clock_idle_new ();

  gdk_surface_set_frame_clock (GDK_SURFACE (object), frame_clock);
  g_object_unref (frame_clock);
  G_OBJECT_CLASS (gdk_dolly_toplevel_parent_class)->constructed (object);
}

#define TOPLEVEL_PROP(name) (1 + GDK_TOPLEVEL_PROP_##name)

static void
gdk_dolly_toplevel_set_property (GObject *object, guint prop_id, const GValue *value, GParamSpec *pspec)
{
  GdkSurface *surface = GDK_SURFACE (object);
  GdkDollySurface *impl = GDK_DOLLY_SURFACE (object);

  switch (prop_id)
    {
    case TOPLEVEL_PROP (TITLE):
      g_free (impl->title);
      impl->title = g_value_dup_string (value);
      title_changed (surface);
      break;
    case TOPLEVEL_PROP (STARTUP_ID):
      break;
    case TOPLEVEL_PROP (TRANSIENT_FOR):
      impl->transient_for = g_value_get_object (value);
      break;
    case TOPLEVEL_PROP (MODAL):
      surface->modal_hint = g_value_get_boolean (value);
      break;
    case TOPLEVEL_PROP (ICON_LIST):
      break;
    case TOPLEVEL_PROP (DECORATED):
      if (impl->decorated != g_value_get_boolean (value))
        {
          damage_surface (surface);
          impl->decorated = g_value_get_boolean (value);
          _gdk_dolly_surface_fit_page (surface);
        }
      break;
    case TOPLEVEL_PROP (DELETABLE):
      break;
    case TOPLEVEL_PROP (FULLSCREEN_MODE):
      surface->fullscreen_mode = g_value_get_enum (value);
      break;
    case TOPLEVEL_PROP (SHORTCUTS_INHIBITED):
      break;
    case TOPLEVEL_PROP (GRAVITY):
      break;
    default:
      G_OBJECT_WARN_INVALID_PROPERTY_ID (object, prop_id, pspec);
      return;
    }
  g_object_notify_by_pspec (object, pspec);
}

static void
gdk_dolly_toplevel_get_property (GObject *object, guint prop_id, GValue *value, GParamSpec *pspec)
{
  GdkSurface *surface = GDK_SURFACE (object);
  GdkDollySurface *impl = GDK_DOLLY_SURFACE (object);

  switch (prop_id)
    {
    case TOPLEVEL_PROP (STATE):
      g_value_set_flags (value, surface->state);
      break;
    case TOPLEVEL_PROP (TITLE):
      g_value_set_string (value, impl->title);
      break;
    case TOPLEVEL_PROP (STARTUP_ID):
      g_value_set_static_string (value, "");
      break;
    case TOPLEVEL_PROP (TRANSIENT_FOR):
      g_value_set_object (value, impl->transient_for);
      break;
    case TOPLEVEL_PROP (MODAL):
      g_value_set_boolean (value, surface->modal_hint);
      break;
    case TOPLEVEL_PROP (ICON_LIST):
      g_value_set_pointer (value, NULL);
      break;
    case TOPLEVEL_PROP (DECORATED):
      g_value_set_boolean (value, impl->decorated);
      break;
    case TOPLEVEL_PROP (DELETABLE):
      g_value_set_boolean (value, TRUE);
      break;
    case TOPLEVEL_PROP (FULLSCREEN_MODE):
      g_value_set_enum (value, surface->fullscreen_mode);
      break;
    case TOPLEVEL_PROP (SHORTCUTS_INHIBITED):
      g_value_set_boolean (value, surface->shortcuts_inhibited);
      break;
    /* The page is the main window's whole size and cannot be minimized:
     * the window can only fill it, or be fullscreen. */
    case TOPLEVEL_PROP (CAPABILITIES):
      g_value_set_flags (value, GDK_TOPLEVEL_CAPABILITIES_FULLSCREEN);
      break;
    case TOPLEVEL_PROP (GRAVITY):
      g_value_set_enum (value, GDK_GRAVITY_NORTH_WEST);
      break;
    default:
      G_OBJECT_WARN_INVALID_PROPERTY_ID (object, prop_id, pspec);
      break;
    }
}

static void
gdk_dolly_toplevel_class_init (GdkDollyToplevelClass *class)
{
  GObjectClass *object_class = G_OBJECT_CLASS (class);

  object_class->constructed = gdk_dolly_toplevel_constructed;
  object_class->get_property = gdk_dolly_toplevel_get_property;
  object_class->set_property = gdk_dolly_toplevel_set_property;
  gdk_toplevel_install_properties (object_class, 1);
}

static void
gdk_dolly_toplevel_present (GdkToplevel *toplevel, GdkToplevelLayout *layout)
{
  GdkSurface *surface = GDK_SURFACE (toplevel);
  GdkDollySurface *impl = GDK_DOLLY_SURFACE (surface);
  gboolean maximize, fullscreen, fill;

  if (GDK_SURFACE_DESTROYED (surface))
    return;
  impl->resizable = gdk_toplevel_layout_get_resizable (layout);
  if (gdk_toplevel_layout_get_fullscreen (layout, &fullscreen) && fullscreen != impl->fullscreen)
    {
      damage_surface (surface);
      impl->fullscreen = fullscreen;
      if (fullscreen)
        gdk_synthesize_surface_state (surface, 0, GDK_TOPLEVEL_STATE_FULLSCREEN);
      else
        gdk_synthesize_surface_state (surface, GDK_TOPLEVEL_STATE_FULLSCREEN, 0);
    }
  /* The main window has no other size to go to than the page's. */
  fill = fills_page (surface);
  if (gdk_toplevel_layout_get_maximized (layout, &maximize) && maximize)
    fill = TRUE;
  set_filling (surface, fill);

  impl->layout_dirty = TRUE;
  compute_toplevel_size (surface);
  if (!impl->mapped)
    map (surface);
  _gdk_dolly_surface_raise (surface);
  if (takes_keys (surface))
    _gdk_dolly_set_focus (surface);
  _gdk_dolly_pointer_changed (GDK_CROSSING_NORMAL);
  gdk_surface_request_layout (surface);
}

static gboolean gdk_dolly_toplevel_minimize (GdkToplevel *toplevel) { return FALSE; }

static gboolean
gdk_dolly_toplevel_lower (GdkToplevel *toplevel)
{
  GdkDollyDisplay *display = _gdk_dolly;
  GdkSurface *surface = GDK_SURFACE (toplevel);

  if (!g_list_find (display->stack, surface) || display->stack->data == surface)
    return TRUE;
  display->stack = g_list_prepend (g_list_remove (display->stack, surface), surface);
  damage_surface (surface);
  _gdk_dolly_surface_raise (display->stack->next->data);
  _gdk_dolly_pointer_changed (GDK_CROSSING_NORMAL);
  return TRUE;
}

static void
gdk_dolly_toplevel_focus (GdkToplevel *toplevel, guint32 timestamp)
{
  GdkSurface *surface = GDK_SURFACE (toplevel);

  if (!takes_keys (surface))
    return;
  _gdk_dolly_surface_raise (surface);
  _gdk_dolly_set_focus (surface);
  _gdk_dolly_pointer_changed (GDK_CROSSING_NORMAL);
}

static gboolean
gdk_dolly_toplevel_show_window_menu (GdkToplevel *toplevel, GdkEvent *event)
{
  return FALSE;
}

/* GTK's header bar moves a floating toplevel as this backend's title does. */
static void
gdk_dolly_toplevel_begin_move (GdkToplevel *toplevel, GdkDevice *device, int button, double x, double y,
                               guint32 timestamp)
{
  GdkDollyDisplay *display = _gdk_dolly;
  GdkSurface *surface = GDK_SURFACE (toplevel);
  GdkDollySurface *impl = GDK_DOLLY_SURFACE (surface);

  if (GDK_SURFACE_DESTROYED (surface) || impl->filling || impl->fullscreen)
    return;
  display->moving = surface;
  display->closing = FALSE;
  display->move_dx = (int) x;
  display->move_dy = (int) y;
}

static void
gdk_dolly_toplevel_begin_resize (GdkToplevel *toplevel, GdkSurfaceEdge edge, GdkDevice *device, int button,
                                 double x, double y, guint32 timestamp)
{
}

static void
gdk_dolly_toplevel_iface_init (GdkToplevelInterface *iface)
{
  iface->present = gdk_dolly_toplevel_present;
  iface->minimize = gdk_dolly_toplevel_minimize;
  iface->lower = gdk_dolly_toplevel_lower;
  iface->focus = gdk_dolly_toplevel_focus;
  iface->show_window_menu = gdk_dolly_toplevel_show_window_menu;
  iface->begin_resize = gdk_dolly_toplevel_begin_resize;
  iface->begin_move = gdk_dolly_toplevel_begin_move;
}

/* Popups: menus, popovers and tooltips, where their layout puts them on their parent. */

typedef GdkDollySurface GdkDollyPopup;
typedef GdkDollySurfaceClass GdkDollyPopupClass;
static void gdk_dolly_popup_iface_init (GdkPopupInterface *iface);
G_DEFINE_TYPE_WITH_CODE (GdkDollyPopup, gdk_dolly_popup, gdk_dolly_surface_get_type (),
                         G_IMPLEMENT_INTERFACE (GDK_TYPE_POPUP, gdk_dolly_popup_iface_init))

static void gdk_dolly_popup_init (GdkDollyPopup *impl) {}

static void
gdk_dolly_popup_constructed (GObject *object)
{
  GdkSurface *surface = GDK_SURFACE (object);

  gdk_surface_set_frame_clock (surface, gdk_surface_get_frame_clock (surface->parent));
  G_OBJECT_CLASS (gdk_dolly_popup_parent_class)->constructed (object);
}

#define POPUP_PROP(name) (1 + GDK_POPUP_PROP_##name)

static void
gdk_dolly_popup_get_property (GObject *object, guint prop_id, GValue *value, GParamSpec *pspec)
{
  GdkSurface *surface = GDK_SURFACE (object);

  switch (prop_id)
    {
    case POPUP_PROP (PARENT):
      g_value_set_object (value, surface->parent);
      break;
    case POPUP_PROP (AUTOHIDE):
      g_value_set_boolean (value, surface->autohide);
      break;
    default:
      G_OBJECT_WARN_INVALID_PROPERTY_ID (object, prop_id, pspec);
      break;
    }
}

static void
gdk_dolly_popup_set_property (GObject *object, guint prop_id, const GValue *value, GParamSpec *pspec)
{
  GdkSurface *surface = GDK_SURFACE (object);

  switch (prop_id)
    {
    case POPUP_PROP (PARENT):
      surface->parent = g_value_dup_object (value);
      if (surface->parent)
        surface->parent->children = g_list_prepend (surface->parent->children, surface);
      break;
    case POPUP_PROP (AUTOHIDE):
      surface->autohide = g_value_get_boolean (value);
      break;
    default:
      G_OBJECT_WARN_INVALID_PROPERTY_ID (object, prop_id, pspec);
      break;
    }
}

static void
gdk_dolly_popup_class_init (GdkDollyPopupClass *class)
{
  GObjectClass *object_class = G_OBJECT_CLASS (class);

  object_class->constructed = gdk_dolly_popup_constructed;
  object_class->get_property = gdk_dolly_popup_get_property;
  object_class->set_property = gdk_dolly_popup_set_property;
  gdk_popup_install_properties (object_class, 1);
}

static gboolean
gdk_dolly_popup_present (GdkPopup *popup, int width, int height, GdkPopupLayout *layout)
{
  GdkSurface *surface = GDK_SURFACE (popup);
  GdkDollySurface *impl = GDK_DOLLY_SURFACE (surface);
  GdkRectangle bounds = { 0, 0, page_width (), page_height () }, placed;

  gdk_popup_layout_get_shadow_width (layout, &impl->shadow_left, &impl->shadow_right, &impl->shadow_top,
                                     &impl->shadow_bottom);
  gdk_surface_layout_popup_helper (surface, width, height, impl->shadow_left, impl->shadow_right, impl->shadow_top,
                                   impl->shadow_bottom, _gdk_dolly->monitor, &bounds, layout,
                                   GDK_SURFACE_LAYOUT_POPUP_HELPER_DEFAULT, &placed);
  set_geometry (surface, placed.x, placed.y, placed.width, placed.height);
  if (impl->mapped)
    return TRUE;
  map (surface);
  _gdk_dolly_surface_raise (surface);
  if (surface->autohide)
    impl->grabbed = gdk_seat_grab (gdk_display_get_default_seat (surface->display), surface) == GDK_GRAB_SUCCESS;
  _gdk_dolly_pointer_changed (GDK_CROSSING_NORMAL);
  return TRUE;
}

static GdkGravity gdk_dolly_popup_get_surface_anchor (GdkPopup *popup) { return GDK_SURFACE (popup)->popup.surface_anchor; }
static GdkGravity gdk_dolly_popup_get_rect_anchor (GdkPopup *popup) { return GDK_SURFACE (popup)->popup.rect_anchor; }
static int gdk_dolly_popup_get_position_x (GdkPopup *popup) { return GDK_SURFACE (popup)->x; }
static int gdk_dolly_popup_get_position_y (GdkPopup *popup) { return GDK_SURFACE (popup)->y; }

static void
gdk_dolly_popup_iface_init (GdkPopupInterface *iface)
{
  iface->present = gdk_dolly_popup_present;
  iface->get_surface_anchor = gdk_dolly_popup_get_surface_anchor;
  iface->get_rect_anchor = gdk_dolly_popup_get_rect_anchor;
  iface->get_position_x = gdk_dolly_popup_get_position_x;
  iface->get_position_y = gdk_dolly_popup_get_position_y;
}

/* GSK's cairo renderer paints into the surface's own buffer: the frame is
 * composed of the buffers after the paint, so no copy stands between. */

typedef struct
{
  GdkCairoContext parent_instance;
} GdkDollyCairoContext;
typedef GdkCairoContextClass GdkDollyCairoContextClass;
G_DEFINE_TYPE (GdkDollyCairoContext, gdk_dolly_cairo_context, GDK_TYPE_CAIRO_CONTEXT)

static void gdk_dolly_cairo_context_init (GdkDollyCairoContext *self) {}

static void
gdk_dolly_cairo_context_begin_frame (GdkDrawContext *context, gpointer context_data, cairo_region_t *region,
                                     GdkColorState **out_color_state, GdkMemoryDepth *out_depth)
{
  GdkSurface *surface = gdk_draw_context_get_surface (context);
  GdkDollySurface *impl = GDK_DOLLY_SURFACE (surface);
  cairo_t *cr;
  int i;

  if (impl->buffer == NULL || cairo_image_surface_get_width (impl->buffer) != MAX (surface->width, 1) ||
      cairo_image_surface_get_height (impl->buffer) != MAX (surface->height, 1))
    {
      g_clear_pointer (&impl->buffer, cairo_surface_destroy);
      impl->buffer = cairo_image_surface_create (CAIRO_FORMAT_ARGB32, MAX (surface->width, 1), MAX (surface->height, 1));
    }
  /* GSK paints over what is there: what it paints again starts clear. */
  cr = cairo_create (impl->buffer);
  for (i = 0; i < cairo_region_num_rectangles (region); i++)
    {
      cairo_rectangle_int_t r;
      cairo_region_get_rectangle (region, i, &r);
      cairo_rectangle (cr, r.x, r.y, r.width, r.height);
    }
  cairo_clip (cr);
  cairo_set_operator (cr, CAIRO_OPERATOR_CLEAR);
  cairo_paint (cr);
  cairo_destroy (cr);
  *out_color_state = GDK_COLOR_STATE_SRGB;
  *out_depth = gdk_color_state_get_depth (GDK_COLOR_STATE_SRGB);
}

static void
gdk_dolly_cairo_context_end_frame (GdkDrawContext *context, gpointer context_data, cairo_region_t *painted)
{
  GdkSurface *surface = gdk_draw_context_get_surface (context);
  GdkDollySurface *impl = GDK_DOLLY_SURFACE (surface);
  cairo_region_t *region;
  int x, y;

  if (!impl->mapped)
    return;
  if (!impl->painted)
    {
      impl->painted = TRUE;
      damage_surface (surface);
      return;
    }
  _gdk_dolly_surface_origin (surface, &x, &y);
  region = cairo_region_copy (painted);
  cairo_region_translate (region, x, y);
  cairo_region_union (_gdk_dolly->damage, region);
  cairo_region_destroy (region);
  _gdk_dolly_damage (&(GdkRectangle) { 0, 0, 0, 0 });
}

static void gdk_dolly_cairo_context_surface_resized (GdkDrawContext *context) {}

static cairo_t *
gdk_dolly_cairo_context_cairo_create (GdkCairoContext *context)
{
  GdkSurface *surface = gdk_draw_context_get_surface (GDK_DRAW_CONTEXT (context));

  return cairo_create (GDK_DOLLY_SURFACE (surface)->buffer);
}

static void
gdk_dolly_cairo_context_class_init (GdkDollyCairoContextClass *class)
{
  GdkDrawContextClass *draw_context_class = GDK_DRAW_CONTEXT_CLASS (class);

  draw_context_class->begin_frame = gdk_dolly_cairo_context_begin_frame;
  draw_context_class->end_frame = gdk_dolly_cairo_context_end_frame;
  draw_context_class->surface_resized = gdk_dolly_cairo_context_surface_resized;
  class->cairo_create = gdk_dolly_cairo_context_cairo_create;
}
