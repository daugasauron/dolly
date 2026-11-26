/* The display, its one screen, visual and monitor: the frame display@0 leases.
 * SPDX-License-Identifier: LGPL-2.1-or-later
 */
#include "config.h"

#include "gdkprivate-dolly.h"

#include <fcntl.h>
#include <stdlib.h>
#include <string.h>
#include <termios.h>
#include <unistd.h>

GdkDollyDisplay *_gdk_dolly;

/* While the program has the page's keys, Ctrl+C is Copy, as in a window on a
 * desktop: its terminal makes no signal of the interrupt key (ISIG off) until
 * the page is the terminal's again. */
static int terminal = -1;
static struct termios terminal_modes;

static void
terminal_keys_back (void)
{
  if (terminal < 0)
    return;
  tcsetattr (terminal, TCSANOW, &terminal_modes);
  close (terminal);
  terminal = -1;
}

/* A program ends without closing its display, so its end gives the key back too. */
static void
terminal_keys_mine (void)
{
  static gboolean at_exit;
  struct termios modes;

  if ((terminal = open ("/dev/tty", O_RDWR | O_NOCTTY | O_CLOEXEC)) < 0)
    return;
  if (tcgetattr (terminal, &terminal_modes) == 0 && (terminal_modes.c_lflag & ISIG))
    {
      modes = terminal_modes;
      modes.c_lflag &= ~ISIG;
      if (tcsetattr (terminal, TCSANOW, &modes) == 0)
        {
          if (!at_exit)
            at_exit = atexit (terminal_keys_back) == 0;
          return;
        }
    }
  close (terminal);
  terminal = -1;
}

/* The screen. */

typedef struct
{
  GdkScreen parent;
  GdkDisplay *display;
  GdkWindow *root;
  GdkVisual *visual;
  GdkVisual *rgba_visual;
  gint width, height;
} GdkDollyScreen;
typedef GdkScreenClass GdkDollyScreenClass;
#define GDK_DOLLY_SCREEN(object) ((GdkDollyScreen *) (object))

typedef GdkVisual GdkDollyVisual;
typedef GObjectClass GdkDollyVisualClass;

GType gdk_dolly_screen_get_type (void);
GType gdk_dolly_visual_get_type (void);
G_DEFINE_TYPE (GdkDollyScreen, gdk_dolly_screen, GDK_TYPE_SCREEN)
G_DEFINE_TYPE (GdkDollyVisual, gdk_dolly_visual, GDK_TYPE_VISUAL)

static void gdk_dolly_visual_class_init (GdkDollyVisualClass *class) {}
static void gdk_dolly_visual_init (GdkDollyVisual *visual) {}
static void gdk_dolly_screen_init (GdkDollyScreen *screen) {}

static GdkDisplay *screen_get_display (GdkScreen *screen) { return GDK_DOLLY_SCREEN (screen)->display; }
static gint screen_get_width (GdkScreen *screen) { return GDK_DOLLY_SCREEN (screen)->width; }
static gint screen_get_height (GdkScreen *screen) { return GDK_DOLLY_SCREEN (screen)->height; }
static gint screen_get_width_mm (GdkScreen *screen) { return GDK_DOLLY_SCREEN (screen)->width * 25.4 / 96; }
static gint screen_get_height_mm (GdkScreen *screen) { return GDK_DOLLY_SCREEN (screen)->height * 25.4 / 96; }
static gint screen_get_number (GdkScreen *screen) { return 0; }
static GdkWindow *screen_get_root_window (GdkScreen *screen) { return GDK_DOLLY_SCREEN (screen)->root; }
static GdkVisual *screen_get_visual (GdkScreen *screen) { return GDK_DOLLY_SCREEN (screen)->visual; }
/* A window of the visual with alpha is drawn over what is under it: GTK gives
 * its menus and tooltips shadows and round corners so, as it does wherever
 * the display is not X. */
static GdkVisual *screen_get_rgba_visual (GdkScreen *screen) { return GDK_DOLLY_SCREEN (screen)->rgba_visual; }
static gboolean screen_is_composited (GdkScreen *screen) { return TRUE; }
static gchar *screen_make_display_name (GdkScreen *screen) { return g_strdup ("dolly"); }
static GdkWindow *screen_get_active_window (GdkScreen *screen) { return NULL; }
static GList *screen_get_window_stack (GdkScreen *screen) { return NULL; }
static void screen_broadcast_client_message (GdkScreen *screen, GdkEvent *event) {}
static gboolean screen_get_setting (GdkScreen *screen, const gchar *name, GValue *value) { return FALSE; }
static gint screen_visual_get_best_depth (GdkScreen *screen) { return 32; }
static GdkVisualType screen_visual_get_best_type (GdkScreen *screen) { return GDK_VISUAL_TRUE_COLOR; }

static GdkVisual *
screen_visual_get_best_with_depth (GdkScreen *screen, gint depth)
{
  return depth == 24 ? screen_get_visual (screen) : depth == 32 ? screen_get_rgba_visual (screen) : NULL;
}

static GdkVisual *
screen_visual_get_best_with_type (GdkScreen *screen, GdkVisualType type)
{
  return type == GDK_VISUAL_TRUE_COLOR ? screen_get_visual (screen) : NULL;
}

static GdkVisual *
screen_visual_get_best_with_both (GdkScreen *screen, gint depth, GdkVisualType type)
{
  return type == GDK_VISUAL_TRUE_COLOR ? screen_visual_get_best_with_depth (screen, depth) : NULL;
}

static void
screen_query_depths (GdkScreen *screen, gint **depths, gint *count)
{
  static gint depths_[] = { 32, 24 };
  *depths = depths_;
  *count = 2;
}

static void
screen_query_visual_types (GdkScreen *screen, GdkVisualType **types, gint *count)
{
  static GdkVisualType type = GDK_VISUAL_TRUE_COLOR;
  *types = &type;
  *count = 1;
}

static GList *
screen_list_visuals (GdkScreen *screen)
{
  return g_list_append (g_list_append (NULL, screen_get_visual (screen)), screen_get_rgba_visual (screen));
}

static void
gdk_dolly_screen_class_init (GdkDollyScreenClass *class)
{
  class->get_display = screen_get_display;
  class->get_width = screen_get_width;
  class->get_height = screen_get_height;
  class->get_width_mm = screen_get_width_mm;
  class->get_height_mm = screen_get_height_mm;
  class->get_number = screen_get_number;
  class->get_root_window = screen_get_root_window;
  class->is_composited = screen_is_composited;
  class->make_display_name = screen_make_display_name;
  class->get_active_window = screen_get_active_window;
  class->get_window_stack = screen_get_window_stack;
  class->broadcast_client_message = screen_broadcast_client_message;
  class->get_setting = screen_get_setting;
  class->get_rgba_visual = screen_get_rgba_visual;
  class->get_system_visual = screen_get_visual;
  class->visual_get_best_depth = screen_visual_get_best_depth;
  class->visual_get_best_type = screen_visual_get_best_type;
  class->visual_get_best = screen_get_rgba_visual;
  class->visual_get_best_with_depth = screen_visual_get_best_with_depth;
  class->visual_get_best_with_type = screen_visual_get_best_with_type;
  class->visual_get_best_with_both = screen_visual_get_best_with_both;
  class->query_depths = screen_query_depths;
  class->query_visual_types = screen_query_visual_types;
  class->list_visuals = screen_list_visuals;
}

/* A cairo pixel, RGB24 or ARGB32: the page's frame has red first, the compositor swaps. */
static GdkVisual *
visual_new (GdkScreen *screen, gint depth)
{
  GdkVisual *visual = g_object_new (gdk_dolly_visual_get_type (), NULL);

  visual->screen = screen;
  visual->type = GDK_VISUAL_TRUE_COLOR;
  visual->depth = depth;
  visual->byte_order = GDK_LSB_FIRST;
  visual->red_mask = 0xff0000;
  visual->green_mask = 0xff00;
  visual->blue_mask = 0xff;
  visual->colormap_size = 256;
  visual->bits_per_rgb = 8;
  return visual;
}

static GdkScreen *
screen_new (GdkDisplay *display, gint width, gint height)
{
  GdkDollyScreen *screen = g_object_new (gdk_dolly_screen_get_type (), NULL);

  screen->display = display;
  screen->width = width;
  screen->height = height;
  screen->visual = visual_new (GDK_SCREEN (screen), 24);
  screen->rgba_visual = visual_new (GDK_SCREEN (screen), 32);
  screen->root = _gdk_dolly_root_window_new (GDK_SCREEN (screen), width, height);
  return GDK_SCREEN (screen);
}

static void
monitor_set_size (GdkMonitor *monitor, gint width, gint height)
{
  gdk_monitor_set_size (monitor, width, height);
  gdk_monitor_set_physical_size (monitor, width * 25.4 / 96, height * 25.4 / 96);
}

/* The page resized its canvas: the frame, the screen and the windows that fill it follow. */
void
_gdk_dolly_screen_resized (guint width, guint height)
{
  GdkDollyDisplay *display = _gdk_dolly;
  GdkDollyScreen *screen = GDK_DOLLY_SCREEN (display->screen);
  dolly_display_surface lease;
  GList *windows, *l;

  if (width == 0 || height == 0 || (width == (guint) screen->width && height == (guint) screen->height))
    return;
  if (dolly_display_set_size (display->lease.generation, width, height, &lease) != 0)
    return;
  display->lease = lease;
  screen->width = lease.width;
  screen->height = lease.height;
  g_free (display->frame);
  display->frame = g_new0 (guint32, (gsize) lease.width * lease.height);
  screen->root->width = lease.width;
  screen->root->height = lease.height;
  _gdk_window_update_size (screen->root);
  monitor_set_size (display->monitor, lease.width, lease.height);
  g_signal_emit_by_name (screen, "size-changed");
  g_signal_emit_by_name (screen, "monitors-changed");

  windows = g_list_copy (display->stack);
  for (l = windows; l; l = l->next)
    _gdk_dolly_window_fit_screen (l->data);
  g_list_free (windows);
  _gdk_dolly_damage_all ();
}

/* The display. */

typedef GdkDisplayClass GdkDollyDisplayClass;
G_DEFINE_TYPE (GdkDollyDisplay, gdk_dolly_display, GDK_TYPE_DISPLAY)

static void gdk_dolly_display_init (GdkDollyDisplay *display) {}

guint32
_gdk_dolly_time (void)
{
  return (guint32) (g_get_monotonic_time () / 1000);
}

/* An event of this backend's making, queued as one read from the page is. */
void
_gdk_dolly_deliver (GdkEvent *event)
{
  GdkDisplay *display = GDK_DISPLAY (_gdk_dolly);
  GList *node = _gdk_event_queue_append (display, event);

  _gdk_windowing_got_event (display, node, event, _gdk_display_get_next_serial (display));
}

GdkDisplay *
_gdk_dolly_display_open (const gchar *display_name)
{
  GdkDollyDisplay *display;
  dolly_display_surface lease;

  /* The page's one frame: a second display, or a process that is not the
   * terminal's foreground command, has none. */
  if (_gdk_dolly != NULL || dolly_display_acquire (&lease) != 0)
    return NULL;

  display = g_object_new (GDK_TYPE_DOLLY_DISPLAY, NULL);
  _gdk_dolly = display;
  display->lease = lease;
  display->page_focused = TRUE;
  display->stale = TRUE;
  display->cursor_shape = DOLLY_DISPLAY_CURSOR_DEFAULT;
  display->frame = g_new0 (guint32, (gsize) lease.width * lease.height);
  display->damage = cairo_region_create ();
  display->screen = screen_new (GDK_DISPLAY (display), lease.width, lease.height);
  display->monitor = gdk_monitor_new (GDK_DISPLAY (display));
  gdk_monitor_set_manufacturer (display->monitor, "Dolly");
  gdk_monitor_set_model (display->monitor, "display@0");
  gdk_monitor_set_position (display->monitor, 0, 0);
  monitor_set_size (display->monitor, lease.width, lease.height);
  _gdk_dolly_devices_init (GDK_DISPLAY (display));
  if (!_gdk_dolly_events_init (GDK_DISPLAY (display)))
    {
      g_object_unref (display);
      _gdk_dolly = NULL;
      return NULL;
    }
  _gdk_dolly_selection_init ();
  terminal_keys_mine ();
  g_signal_emit_by_name (display, "opened");
  return GDK_DISPLAY (display);
}

static void
gdk_dolly_display_dispose (GObject *object)
{
  GdkDollyDisplay *display = GDK_DOLLY_DISPLAY (object);

  if (display->screen)
    _gdk_screen_close (display->screen);
  if (display->source)
    {
      g_source_destroy (display->source);
      g_clear_pointer (&display->source, g_source_unref);
    }
  if (display->present_id)
    {
      g_source_remove (display->present_id);
      display->present_id = 0;
    }
  /* The terminal has its frame and its keys back. */
  terminal_keys_back ();
  _gdk_dolly_selection_finish ();
  if (display->input)
    dolly_input_release (display->input);
  if (display->lease.generation)
    dolly_display_release (display->lease.generation);
  display->input = 0;
  display->lease.generation = 0;
  G_OBJECT_CLASS (gdk_dolly_display_parent_class)->dispose (object);
}

static const gchar *display_get_name (GdkDisplay *display) { return "dolly"; }
static GdkScreen *display_get_default_screen (GdkDisplay *display) { return GDK_DOLLY_DISPLAY (display)->screen; }
static void display_nothing (GdkDisplay *display) {}
static gboolean display_no (GdkDisplay *display) { return FALSE; }
static gboolean display_yes (GdkDisplay *display) { return TRUE; }
static GdkWindow *display_get_default_group (GdkDisplay *display) { return NULL; }
static gulong display_get_next_serial (GdkDisplay *display) { return ++GDK_DOLLY_DISPLAY (display)->serial; }
static void display_notify_startup_complete (GdkDisplay *display, const gchar *startup_id) {}
static int display_get_n_monitors (GdkDisplay *display) { return 1; }
static GdkMonitor *display_get_primary_monitor (GdkDisplay *display) { return GDK_DOLLY_DISPLAY (display)->monitor; }

static GdkMonitor *
display_get_monitor (GdkDisplay *display, int index)
{
  return index == 0 ? GDK_DOLLY_DISPLAY (display)->monitor : NULL;
}

/* The page has its own cursors and takes no picture for one. */
static void
display_get_cursor_size (GdkDisplay *display, guint *width, guint *height)
{
  *width = *height = 24;
}

static void
gdk_dolly_display_class_init (GdkDollyDisplayClass *class)
{
  G_OBJECT_CLASS (class)->dispose = gdk_dolly_display_dispose;

  class->window_type = GDK_TYPE_DOLLY_WINDOW;
  class->get_name = display_get_name;
  class->get_default_screen = display_get_default_screen;
  class->beep = display_nothing;
  class->sync = display_nothing;
  class->flush = display_nothing;
  class->has_pending = display_no;
  class->queue_events = _gdk_dolly_display_queue_events;
  class->get_default_group = display_get_default_group;
  class->supports_shapes = display_no;
  class->supports_input_shapes = display_yes;
  class->supports_composite = display_no;
  class->supports_cursor_alpha = display_no;
  class->supports_cursor_color = display_no;
  class->get_cursor_for_type = _gdk_dolly_display_get_cursor_for_type;
  class->get_cursor_for_name = _gdk_dolly_display_get_cursor_for_name;
  class->get_cursor_for_surface = _gdk_dolly_display_get_cursor_for_surface;
  class->get_default_cursor_size = display_get_cursor_size;
  class->get_maximal_cursor_size = display_get_cursor_size;
  class->before_process_all_updates = display_nothing;
  class->after_process_all_updates = display_nothing;
  class->get_next_serial = display_get_next_serial;
  class->notify_startup_complete = display_notify_startup_complete;
  class->create_window_impl = _gdk_dolly_display_create_window_impl;
  class->get_keymap = _gdk_dolly_display_get_keymap;
  class->get_n_monitors = display_get_n_monitors;
  class->get_monitor = display_get_monitor;
  class->get_primary_monitor = display_get_primary_monitor;
  _gdk_dolly_selection_class_init (class);
}
