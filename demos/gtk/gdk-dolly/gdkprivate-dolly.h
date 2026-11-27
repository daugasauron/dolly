/* GDK's backend on Dolly's display@0 and input@0: one page, one screen.
 * SPDX-License-Identifier: LGPL-2.1-or-later
 */
#ifndef __GDK_PRIVATE_DOLLY_H__
#define __GDK_PRIVATE_DOLLY_H__

#include "gdkprivate.h"
#include "gdkinternals.h"
#include "gdkdisplayprivate.h"
#include "gdkscreenprivate.h"
#include "gdkvisualprivate.h"
#include "gdkwindowimpl.h"
#include "gdkdeviceprivate.h"
#include "gdkdevicemanagerprivate.h"
#include "gdkkeysprivate.h"
#include "gdkcursorprivate.h"
#include "gdkmonitorprivate.h"

#include <dolly/display.h>
#include <dolly/input.h>

/* A floating window's frame, drawn here: a title above it and a line around. */
#define GDK_DOLLY_TITLE_HEIGHT 24
#define GDK_DOLLY_BORDER 1

typedef struct _GdkDollyDisplay GdkDollyDisplay;
typedef struct _GdkWindowImplDolly GdkWindowImplDolly;

struct _GdkDollyDisplay
{
  GdkDisplay parent;

  GdkScreen *screen;
  GdkMonitor *monitor;
  GdkKeymap *keymap;
  GdkDevice *pointer;
  GdkDevice *keyboard;
  GSource *source;
  GAsyncQueue *records;

  dolly_display_surface lease;
  uint64_t input;

  /* The mapped toplevels, the lowest first. */
  GList *stack;
  GdkWindow *focus;
  gboolean page_focused;

  /* The pointer: where it is, the buttons and modifiers held, the toplevel
   * it is over and the one that gets its events (a grab changes that). */
  gint x, y;
  guint state;
  gboolean present;
  GdkWindow *pointer_real;
  GdkWindow *pointer_window;
  GdkWindow *grab_window;
  gboolean grab_owner_events;
  gboolean grab_implicit;
  GdkCursor *grab_cursor;
  GdkWindow *keyboard_grab;
  gboolean keyboard_grab_owner_events;
  gdouble scroll_rest;

  /* A press on a floating window's title: it moves, or closes at its box. */
  GdkWindow *title_window;
  gboolean title_close;
  gint title_dx, title_dy;

  /* The frame the page shows, RGBA, and what of it changed since it was
   * handed over; stale while the page may show something else (before the
   * first frame, after another program had the page). */
  guint32 *frame;
  cairo_region_t *damage;
  guint present_id;
  gboolean stale;
  guint32 cursor_shape;

  GHashTable *selections;
  gulong serial;
};

struct _GdkWindowImplDolly
{
  GdkWindowImpl parent;

  GdkWindow *wrapper;
  cairo_surface_t *surface;
  cairo_surface_t *title_surface;
  GdkCursor *cursor;
  GdkWindowTypeHint hint;
  GdkWindow *transient_for;
  GdkGeometry geometry;
  GdkWindowHints geometry_mask;
  gchar *title;
  GdkRectangle restore;
  guint mapped : 1;
  guint painted : 1;
  guint placed : 1;
  guint filling : 1;
  guint fullscreen : 1;
  guint undecorated : 1;
};

#define GDK_TYPE_DOLLY_DISPLAY (gdk_dolly_display_get_type ())
#define GDK_DOLLY_DISPLAY(object) ((GdkDollyDisplay *) (object))
#define GDK_TYPE_DOLLY_WINDOW (gdk_dolly_window_get_type ())
#define GDK_TYPE_WINDOW_IMPL_DOLLY (gdk_window_impl_dolly_get_type ())
#define GDK_WINDOW_IMPL_DOLLY(object) ((GdkWindowImplDolly *) (object))
#define GDK_DOLLY_IMPL(window) ((GdkWindowImplDolly *) (window)->impl)

GType gdk_dolly_display_get_type (void);
GType gdk_dolly_window_get_type (void);
GType gdk_window_impl_dolly_get_type (void);

/* The one display: the page has one display lease. */
extern GdkDollyDisplay *_gdk_dolly;

GdkDisplay *_gdk_dolly_display_open (const gchar *display_name);
void _gdk_dolly_deliver (GdkEvent *event);
guint32 _gdk_dolly_time (void);
void _gdk_dolly_screen_resized (guint width, guint height);

/* gdkwindow-dolly.c */
GdkWindow *_gdk_dolly_root_window_new (GdkScreen *screen, gint width, gint height);
void _gdk_dolly_display_create_window_impl (GdkDisplay *display, GdkWindow *window, GdkWindow *real_parent,
                                            GdkScreen *screen, GdkEventMask event_mask,
                                            GdkWindowAttr *attributes, gint attributes_mask);
gboolean _gdk_dolly_window_decorated (GdkWindow *window);
void _gdk_dolly_window_frame (GdkWindow *window, GdkRectangle *frame);
GdkWindow *_gdk_dolly_window_at (gint x, gint y, gboolean *in_title);
void _gdk_dolly_window_raise (GdkWindow *window);
void _gdk_dolly_window_move (GdkWindow *window, gint x, gint y);
void _gdk_dolly_window_fit_screen (GdkWindow *window);
void _gdk_dolly_set_focus (GdkWindow *window);
void _gdk_dolly_damage (const GdkRectangle *rectangle);
void _gdk_dolly_damage_all (void);

/* gdkevents-dolly.c */
void _gdk_dolly_devices_init (GdkDisplay *display);
gboolean _gdk_dolly_events_init (GdkDisplay *display);
void _gdk_dolly_display_queue_events (GdkDisplay *display);
void _gdk_dolly_pointer_window_changed (GdkCrossingMode mode);
void _gdk_dolly_window_gone (GdkWindow *window);
void _gdk_dolly_update_cursor (void);
void _gdk_dolly_send_focus (GdkWindow *window, gboolean in);

/* gdkkeys-dolly.c */
GdkKeymap *_gdk_dolly_display_get_keymap (GdkDisplay *display);
gboolean _gdk_dolly_keymap_translate (const dolly_input_event *record, guint *keyval, guint16 *keycode,
                                      gboolean *is_modifier);
guint _gdk_dolly_modifiers (guint32 record_modifiers);

/* gdkcursor-dolly.c */
GdkCursor *_gdk_dolly_display_get_cursor_for_type (GdkDisplay *display, GdkCursorType type);
GdkCursor *_gdk_dolly_display_get_cursor_for_name (GdkDisplay *display, const gchar *name);
GdkCursor *_gdk_dolly_display_get_cursor_for_surface (GdkDisplay *display, cairo_surface_t *surface,
                                                      gdouble x, gdouble y);
guint32 _gdk_dolly_cursor_shape (GdkCursor *cursor);

/* gdkselection-dolly.c */
void _gdk_dolly_selection_class_init (GdkDisplayClass *display_class);
void _gdk_dolly_selection_init (void);
void _gdk_dolly_selection_finish (void);
void _gdk_dolly_selection_window_gone (GdkWindow *window);
void _gdk_dolly_selection_property_changed (GdkAtom property, GdkAtom type, gint format, const guchar *data,
                                            gint n_elements);
GdkDragContext *_gdk_dolly_window_drag_begin (GdkWindow *window, GdkDevice *device, GList *targets,
                                              gint x_root, gint y_root);

#endif
