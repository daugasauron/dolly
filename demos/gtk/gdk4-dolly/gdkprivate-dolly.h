/* GDK 4's backend on Dolly's display@0, input@0 and clipboard@0: one page,
 * one monitor, the program's surfaces composed on it by this backend.
 * SPDX-License-Identifier: LGPL-2.1-or-later
 */
#pragma once

#include "gdkcairocontextprivate.h"
#include "gdkclipboardprivate.h"
#include "gdkdeviceprivate.h"
#include "gdkdisplayprivate.h"
#include "gdkeventsprivate.h"
#include "gdkkeysprivate.h"
#include "gdkmonitorprivate.h"
#include "gdkseatprivate.h"
#include "gdksurfaceprivate.h"

#include <dolly/display.h>
#include <dolly/input.h>

/* A floating toplevel's frame when GTK does not draw its own: a title above it and a line around. */
#define GDK_DOLLY_TITLE_HEIGHT 24
#define GDK_DOLLY_BORDER 1

typedef struct _GdkDollyDisplay GdkDollyDisplay;
typedef struct _GdkDollySurface GdkDollySurface;

struct _GdkDollyDisplay
{
  GdkDisplay parent_instance;

  GdkMonitor *monitor;
  GListStore *monitors;
  GdkKeymap *keymap;
  GdkSeat *seat;
  GdkDevice *pointer;
  GdkDevice *keyboard;
  GSource *source;
  GAsyncQueue *records;

  dolly_display_surface lease;
  uint64_t input;

  /* The mapped surfaces, the lowest first, and the toplevel with the keys. */
  GList *stack;
  GdkSurface *focus;
  gboolean page_focused;

  /* The pointer: where it is on the page, the buttons and modifiers held,
   * the surface it is over and the one that has its events. That is the one
   * a button was pressed in while one is held; else the seat's grab (a
   * popup's) takes what would go to no surface of the program. */
  int x, y;
  GdkModifierType state;
  gboolean present;
  GdkSurface *pointer_real;
  GdkSurface *pointer_surface;
  GdkSurface *pressed;

  /* A toplevel being moved, by its title or for GTK's own (its header bar):
   * it follows the pointer until the release. A press on the title's box
   * closes it at a release there. */
  GdkSurface *moving;
  gboolean closing;
  int move_dx, move_dy;

  /* The frame the page shows, RGBA, and what of it changed since it was
   * handed over; stale while the page may show something else (before the
   * first frame, after another program had the page). */
  guint32 *frame;
  cairo_region_t *damage;
  guint present_id;
  gboolean stale;
  guint32 cursor_shape;
};

struct _GdkDollySurface
{
  GdkSurface parent_instance;

  /* A toplevel's place on the page; a popup's is its parent's and its own offset. */
  int x, y;
  cairo_surface_t *buffer;
  cairo_surface_t *title_surface;
  char *title;
  GdkSurface *transient_for;
  GdkCursor *cursor;
  GdkGeometry geometry;
  GdkSurfaceHints geometry_mask;
  int shadow_left, shadow_right, shadow_top, shadow_bottom;
  GdkRectangle restore;
  guint mapped : 1;
  guint painted : 1;
  guint placed : 1;
  guint filling : 1;
  guint fullscreen : 1;
  guint decorated : 1;
  guint resizable : 1;
  guint layout_dirty : 1;
  guint grabbed : 1;
};

#define GDK_DOLLY_DISPLAY(object) ((GdkDollyDisplay *) (object))
#define GDK_DOLLY_SURFACE(object) ((GdkDollySurface *) (object))

GType gdk_dolly_display_get_type (void);
GType gdk_dolly_toplevel_get_type (void);
GType gdk_dolly_popup_get_type (void);
GType gdk_dolly_cairo_context_get_type (void);
GType gdk_dolly_clipboard_get_type (void);

/* The one display: the page has one display lease. */
extern GdkDollyDisplay *_gdk_dolly;

GdkDisplay *_gdk_dolly_display_open (const char *display_name);
guint32 _gdk_dolly_time (void);
void _gdk_dolly_deliver (GdkEvent *event);
void _gdk_dolly_page_resized (guint width, guint height);

/* gdksurface-dolly.c */
gboolean _gdk_dolly_surface_decorated (GdkSurface *surface);
void _gdk_dolly_surface_origin (GdkSurface *surface, int *x, int *y);
void _gdk_dolly_surface_frame (GdkSurface *surface, GdkRectangle *frame);
GdkSurface *_gdk_dolly_surface_at (int x, int y, gboolean *in_title);
void _gdk_dolly_surface_raise (GdkSurface *surface);
void _gdk_dolly_surface_move (GdkSurface *surface, int x, int y);
void _gdk_dolly_surface_fit_page (GdkSurface *surface);
void _gdk_dolly_set_focus (GdkSurface *surface);
void _gdk_dolly_damage (const GdkRectangle *rectangle);
void _gdk_dolly_damage_all (void);

/* gdkevents-dolly.c */
void _gdk_dolly_devices_init (GdkDisplay *display);
gboolean _gdk_dolly_events_init (GdkDisplay *display);
void _gdk_dolly_display_queue_events (GdkDisplay *display);
void _gdk_dolly_pointer_changed (GdkCrossingMode mode);
void _gdk_dolly_surface_gone (GdkSurface *surface);
void _gdk_dolly_update_cursor (void);
void _gdk_dolly_send_focus (GdkSurface *surface, gboolean in);

/* gdkkeys-dolly.c */
GdkKeymap *_gdk_dolly_display_get_keymap (GdkDisplay *display);
gboolean _gdk_dolly_keymap_translate (const dolly_input_event *record, guint *keyval, guint *keycode,
                                      gboolean *is_modifier);
void _gdk_dolly_keymap_translated (guint keycode, guint keyval, GdkModifierType state, GdkTranslatedKey *translated,
                                   GdkTranslatedKey *no_lock);
GdkModifierType _gdk_dolly_modifiers (guint32 record_modifiers);

/* gdkclipboard-dolly.c */
GdkClipboard *_gdk_dolly_clipboard_new (GdkDisplay *display);
void _gdk_dolly_clipboard_sync (GdkClipboard *clipboard);
void _gdk_dolly_clipboard_finish (GdkClipboard *clipboard);
