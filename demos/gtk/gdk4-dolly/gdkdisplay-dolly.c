/* The display and its one monitor: the frame display@0 leases.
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

static void
monitor_set_size (GdkMonitor *monitor, int width, int height)
{
  gdk_monitor_set_geometry (monitor, &(GdkRectangle) { 0, 0, width, height });
  gdk_monitor_set_physical_size (monitor, width * 25.4 / 96, height * 25.4 / 96);
}

/* The page resized its canvas: the frame, the monitor and the toplevels that fill it follow. */
void
_gdk_dolly_page_resized (guint width, guint height)
{
  GdkDollyDisplay *display = _gdk_dolly;
  dolly_display_surface lease;
  GList *surfaces, *l;

  if (width == 0 || height == 0 || (width == display->lease.width && height == display->lease.height))
    return;
  if (dolly_display_set_size (display->lease.generation, width, height, &lease) != 0)
    return;
  display->lease = lease;
  g_free (display->frame);
  display->frame = g_new0 (guint32, (gsize) lease.width * lease.height);
  display->stale = TRUE;
  monitor_set_size (display->monitor, lease.width, lease.height);

  surfaces = g_list_copy (display->stack);
  for (l = surfaces; l; l = l->next)
    _gdk_dolly_surface_fit_page (l->data);
  g_list_free (surfaces);
  _gdk_dolly_damage_all ();
}

GdkDisplay *
_gdk_dolly_display_open (const char *display_name)
{
  GdkDollyDisplay *display;
  dolly_display_surface lease;

  /* The page's one frame: a second display, or a process that is not the
   * terminal's foreground command, has none. */
  if (_gdk_dolly != NULL || dolly_display_acquire (&lease) != 0)
    return NULL;

  display = g_object_new (gdk_dolly_display_get_type (), NULL);
  _gdk_dolly = display;
  display->lease = lease;
  display->page_focused = TRUE;
  display->stale = TRUE;
  display->cursor_shape = DOLLY_DISPLAY_CURSOR_DEFAULT;
  display->frame = g_new0 (guint32, (gsize) lease.width * lease.height);
  display->damage = cairo_region_create ();
  display->monitor = g_object_new (GDK_TYPE_MONITOR, "display", display, NULL);
  gdk_monitor_set_manufacturer (display->monitor, "Dolly");
  gdk_monitor_set_model (display->monitor, "display@0");
  gdk_monitor_set_connector (display->monitor, "page");
  monitor_set_size (display->monitor, lease.width, lease.height);
  display->monitors = g_list_store_new (GDK_TYPE_MONITOR);
  g_list_store_append (display->monitors, display->monitor);
  /* GSK draws with cairo: the page takes pixels, and there is no GL here. */
  g_object_set_data (G_OBJECT (display), "gsk-renderer", (gpointer) "cairo");
  _gdk_dolly_devices_init (GDK_DISPLAY (display));
  if (!_gdk_dolly_events_init (GDK_DISPLAY (display)))
    {
      dolly_display_release (lease.generation);
      display->lease.generation = 0;
      g_object_unref (display);
      _gdk_dolly = NULL;
      return NULL;
    }
  GDK_DISPLAY (display)->clipboard = _gdk_dolly_clipboard_new (GDK_DISPLAY (display));
  terminal_keys_mine ();
  gdk_display_emit_opened (GDK_DISPLAY (display));
  return GDK_DISPLAY (display);
}

static void
gdk_dolly_display_dispose (GObject *object)
{
  GdkDollyDisplay *display = GDK_DOLLY_DISPLAY (object);

  if (display->source)
    {
      g_source_destroy (display->source);
      g_clear_pointer (&display->source, g_source_unref);
    }
  g_clear_handle_id (&display->present_id, g_source_remove);
  /* The terminal has its frame and its keys back. */
  terminal_keys_back ();
  if (GDK_DISPLAY (display)->clipboard)
    _gdk_dolly_clipboard_finish (GDK_DISPLAY (display)->clipboard);
  if (display->input)
    dolly_input_release (display->input);
  if (display->lease.generation)
    dolly_display_release (display->lease.generation);
  display->input = 0;
  display->lease.generation = 0;
  if (display->monitors)
    g_list_store_remove_all (display->monitors);
  g_clear_object (&display->monitors);
  G_OBJECT_CLASS (gdk_dolly_display_parent_class)->dispose (object);
}

static void
gdk_dolly_display_finalize (GObject *object)
{
  GdkDollyDisplay *display = GDK_DOLLY_DISPLAY (object);

  g_clear_object (&display->keymap);
  g_clear_object (&display->monitor);
  g_clear_pointer (&display->damage, cairo_region_destroy);
  g_free (display->frame);
  if (_gdk_dolly == display)
    _gdk_dolly = NULL;
  G_OBJECT_CLASS (gdk_dolly_display_parent_class)->finalize (object);
}

static const char *display_get_name (GdkDisplay *display) { return "dolly"; }
static void display_nothing (GdkDisplay *display) {}
static gulong display_get_next_serial (GdkDisplay *display) { static gulong serial; return ++serial; }
static void display_notify_startup_complete (GdkDisplay *display, const char *startup_id) {}
static GListModel *display_get_monitors (GdkDisplay *display) { return G_LIST_MODEL (GDK_DOLLY_DISPLAY (display)->monitors); }

/* GTK's settings are its settings.ini files, here as on Dolly's X server, where no daemon gives others,
 * but for the cursor's blink: GTK 4 fades it in and out on every frame, and each frame here is a whole
 * present to the page. A key in Ladybird's address bar was followed by 18 33 36 27 32 37 26 32 37 27
 * frames in each second, then none; without the blink, 13 in the first second and none after. */
static gboolean
display_get_setting (GdkDisplay *display, const char *name, GValue *value)
{
  if (strcmp (name, "gtk-cursor-blink") != 0)
    return FALSE;
  g_value_set_boolean (value, FALSE);
  return TRUE;
}

static void
gdk_dolly_display_class_init (GdkDollyDisplayClass *class)
{
  G_OBJECT_CLASS (class)->dispose = gdk_dolly_display_dispose;
  G_OBJECT_CLASS (class)->finalize = gdk_dolly_display_finalize;

  class->toplevel_type = gdk_dolly_toplevel_get_type ();
  class->popup_type = gdk_dolly_popup_get_type ();
  class->cairo_context_type = gdk_dolly_cairo_context_get_type ();
  class->get_name = display_get_name;
  class->beep = display_nothing;
  class->sync = display_nothing;
  class->flush = display_nothing;
  class->queue_events = _gdk_dolly_display_queue_events;
  class->get_next_serial = display_get_next_serial;
  class->notify_startup_complete = display_notify_startup_complete;
  class->get_keymap = _gdk_dolly_display_get_keymap;
  class->get_monitors = display_get_monitors;
  class->get_setting = display_get_setting;
}
