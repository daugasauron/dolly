/* The pointer and the keyboard: input@0's records become GDK's events for the
 * surface a server would send them to (the one under the pointer, the one a
 * button was pressed in, the toplevel with the keys, a popup's grab).
 * SPDX-License-Identifier: LGPL-2.1-or-later
 */
#include "config.h"

#include "gdkprivate-dolly.h"
#include "gdkkeysyms.h"

#include <string.h>

#define BUTTONS (GDK_BUTTON1_MASK | GDK_BUTTON2_MASK | GDK_BUTTON3_MASK | GDK_BUTTON4_MASK | GDK_BUTTON5_MASK)
#define MODIFIERS (GDK_SHIFT_MASK | GDK_LOCK_MASK | GDK_CONTROL_MASK | GDK_ALT_MASK | GDK_SUPER_MASK)

/* The page's cursors, which it names. */
static const struct { const char *name; guint32 shape; } cursors[] = {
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

/* A cursor of the program's own picture is the page's arrow: the page takes no picture. */
static guint32
cursor_shape (GdkCursor *cursor)
{
  gsize i;

  for (; cursor; cursor = gdk_cursor_get_fallback (cursor))
    {
      const char *name = gdk_cursor_get_name (cursor);
      for (i = 0; name && i < G_N_ELEMENTS (cursors); i++)
        if (strcmp (cursors[i].name, name) == 0)
          return cursors[i].shape;
    }
  return DOLLY_DISPLAY_CURSOR_DEFAULT;
}

static GdkSurface *
seat_grab (void)
{
  return _gdk_dolly->seat ? gdk_seat_get_topmost_grab_surface (_gdk_dolly->seat) : NULL;
}

/* The surface the pointer is in for the program: the one it is over, or the
 * one a button was pressed in while one is held. */
static GdkSurface *
entered (void)
{
  return _gdk_dolly->pressed ? _gdk_dolly->pressed : _gdk_dolly->pointer_real;
}

/* The surface the pointer's events go to: a popup's grab takes those that
 * would go to no surface of the program. */
static GdkSurface *
pointer_target (void)
{
  GdkSurface *surface = entered ();

  return surface ? surface : seat_grab ();
}

static void
surface_point (GdkSurface *surface, double *x, double *y)
{
  int left, top;

  _gdk_dolly_surface_origin (surface, &left, &top);
  *x = _gdk_dolly->x - left;
  *y = _gdk_dolly->y - top;
}

static void
send_crossing (GdkEventType type, GdkSurface *surface)
{
  double x, y;

  if (GDK_SURFACE_DESTROYED (surface))
    return;
  surface_point (surface, &x, &y);
  _gdk_dolly_deliver (gdk_crossing_event_new (type, surface, _gdk_dolly->pointer, _gdk_dolly_time (),
                                              _gdk_dolly->state, x, y, GDK_CROSSING_NORMAL, GDK_NOTIFY_NONLINEAR));
}

void
_gdk_dolly_update_cursor (void)
{
  GdkDollyDisplay *display = _gdk_dolly;
  GdkSurface *surface = entered ();
  const guint32 shape = surface ? cursor_shape (GDK_DOLLY_SURFACE (surface)->cursor) : DOLLY_DISPLAY_CURSOR_DEFAULT;

  if (shape != display->cursor_shape)
    {
      display->cursor_shape = shape;
      dolly_display_set_cursor (display->lease.generation, shape);
    }
}

/* The pointer moved, or the surfaces under it did, or a button's hold ended. */
void
_gdk_dolly_pointer_changed (GdkCrossingMode mode)
{
  GdkDollyDisplay *display = _gdk_dolly;
  gboolean in_title = FALSE;
  GdkSurface *real = display->present ? _gdk_dolly_surface_at (display->x, display->y, &in_title) : NULL;
  GdkSurface *now, *old = display->pointer_surface;

  /* A floating toplevel's title is this backend's, not the program's. */
  display->pointer_real = in_title ? NULL : real;
  now = entered ();
  if (now != old)
    {
      display->pointer_surface = now;
      if (old)
        send_crossing (GDK_LEAVE_NOTIFY, old);
      if (now)
        send_crossing (GDK_ENTER_NOTIFY, now);
    }
  _gdk_dolly_update_cursor ();
}

/* A surface left the page: nothing of the pointer's is its any more. */
void
_gdk_dolly_surface_gone (GdkSurface *surface)
{
  GdkDollyDisplay *display = _gdk_dolly;

  if (display->pressed == surface)
    display->pressed = NULL;
  if (display->moving == surface)
    display->moving = NULL;
  if (display->pointer_surface == surface)
    display->pointer_surface = NULL;
  _gdk_dolly_pointer_changed (GDK_CROSSING_NORMAL);
}

void
_gdk_dolly_send_focus (GdkSurface *surface, gboolean in)
{
  if (GDK_SURFACE_DESTROYED (surface))
    return;
  _gdk_dolly_deliver (gdk_focus_event_new (surface, _gdk_dolly->keyboard, in));
  gdk_synthesize_surface_state (surface, in ? 0 : GDK_TOPLEVEL_STATE_FOCUSED, in ? GDK_TOPLEVEL_STATE_FOCUSED : 0);
}

/* Devices and the seat. */

typedef GdkDevice GdkDollyDevice;
typedef GdkDeviceClass GdkDollyDeviceClass;
GType gdk_dolly_device_get_type (void);
G_DEFINE_TYPE (GdkDollyDevice, gdk_dolly_device, GDK_TYPE_DEVICE)

static void
device_set_surface_cursor (GdkDevice *device, GdkSurface *surface, GdkCursor *cursor)
{
  g_set_object (&GDK_DOLLY_SURFACE (surface)->cursor, cursor);
  _gdk_dolly_update_cursor ();
}

static GdkSurface *
device_surface_at_position (GdkDevice *device, double *x, double *y, GdkModifierType *mask)
{
  GdkSurface *surface = _gdk_dolly->pointer_real;

  if (surface)
    surface_point (surface, x, y);
  else
    {
      *x = _gdk_dolly->x;
      *y = _gdk_dolly->y;
    }
  if (mask)
    *mask = _gdk_dolly->state;
  return surface;
}

static void
gdk_dolly_device_class_init (GdkDollyDeviceClass *class)
{
  class->set_surface_cursor = device_set_surface_cursor;
  class->surface_at_position = device_surface_at_position;
}

static void
gdk_dolly_device_init (GdkDollyDevice *device)
{
  _gdk_device_add_axis (device, GDK_AXIS_X, 0, 0, 1);
  _gdk_device_add_axis (device, GDK_AXIS_Y, 0, 0, 1);
}

typedef GdkSeat GdkDollySeat;
typedef GdkSeatClass GdkDollySeatClass;
GType gdk_dolly_seat_get_type (void);
G_DEFINE_TYPE (GdkDollySeat, gdk_dolly_seat, GDK_TYPE_SEAT)

static void gdk_dolly_seat_init (GdkDollySeat *seat) {}

static GdkSeatCapabilities
seat_get_capabilities (GdkSeat *seat)
{
  return GDK_SEAT_CAPABILITY_POINTER | GDK_SEAT_CAPABILITY_KEYBOARD;
}

/* GdkSeat keeps the grabs; the pointer's events read the topmost. */
static GdkGrabStatus
seat_class_grab (GdkSeat *seat, GdkSurface *surface)
{
  return GDK_GRAB_SUCCESS;
}

static void seat_class_ungrab (GdkSeat *seat, GdkSurface *surface) {}

static GdkDevice *
seat_get_logical_device (GdkSeat *seat, GdkSeatCapabilities capability)
{
  return capability == GDK_SEAT_CAPABILITY_KEYBOARD ? _gdk_dolly->keyboard
       : capability == GDK_SEAT_CAPABILITY_POINTER ? _gdk_dolly->pointer : NULL;
}

/* The page's pointer and keyboard are the logical ones; no other is known. */
static GList *
seat_get_devices (GdkSeat *seat, GdkSeatCapabilities capabilities)
{
  return NULL;
}

static GList *seat_get_tools (GdkSeat *seat) { return NULL; }

static void
gdk_dolly_seat_class_init (GdkDollySeatClass *class)
{
  class->get_capabilities = seat_get_capabilities;
  class->grab = seat_class_grab;
  class->ungrab = seat_class_ungrab;
  class->get_logical_device = seat_get_logical_device;
  class->get_devices = seat_get_devices;
  class->get_tools = seat_get_tools;
}

void
_gdk_dolly_devices_init (GdkDisplay *display)
{
  GdkDollyDisplay *dolly = GDK_DOLLY_DISPLAY (display);

  dolly->pointer = g_object_new (gdk_dolly_device_get_type (), "name", "Core Pointer", "source", GDK_SOURCE_MOUSE,
                                 "has-cursor", TRUE, "display", display, NULL);
  dolly->keyboard = g_object_new (gdk_dolly_device_get_type (), "name", "Core Keyboard",
                                  "source", GDK_SOURCE_KEYBOARD, "has-cursor", FALSE, "display", display, NULL);
  _gdk_device_set_associated_device (dolly->pointer, dolly->keyboard);
  _gdk_device_set_associated_device (dolly->keyboard, dolly->pointer);
  dolly->seat = g_object_new (gdk_dolly_seat_get_type (), "display", display, NULL);
  gdk_seat_device_added (dolly->seat, dolly->pointer);
  gdk_seat_device_added (dolly->seat, dolly->keyboard);
  gdk_display_add_seat (display, dolly->seat);
}

/* Records to events. */

static void
send_button (GdkEventType type, GdkSurface *surface, guint button)
{
  double x, y;

  surface_point (surface, &x, &y);
  _gdk_dolly_deliver (gdk_button_event_new (type, surface, _gdk_dolly->pointer, NULL, _gdk_dolly_time (),
                                            _gdk_dolly->state, button, x, y, NULL));
}

static void
send_motion (GdkSurface *surface)
{
  double x, y;

  surface_point (surface, &x, &y);
  _gdk_dolly_deliver (gdk_motion_event_new (surface, _gdk_dolly->pointer, NULL, _gdk_dolly_time (),
                                            _gdk_dolly->state, x, y, NULL));
}

/* The last button is let go: what the pointer is in may change. */
static void
buttons_released (void)
{
  GdkDollyDisplay *display = _gdk_dolly;

  if (display->state & BUTTONS)
    return;
  display->pressed = NULL;
  _gdk_dolly_pointer_changed (GDK_CROSSING_NORMAL);
}

/* The page stopped telling: a button whose release may be lost is let go. */
static void
release_buttons (void)
{
  GdkDollyDisplay *display = _gdk_dolly;
  guint button;

  display->moving = NULL;
  for (button = 1; button <= 5; button++)
    if (display->state & (GDK_BUTTON1_MASK << (button - 1)))
      {
        GdkSurface *target = pointer_target ();
        display->state &= ~(GDK_BUTTON1_MASK << (button - 1));
        if (target)
          send_button (GDK_BUTTON_RELEASE, target, button);
      }
  buttons_released ();
}

/* A toplevel being moved follows the pointer until the release; a press on
 * its title's box closes it at a release there. The release of a move GTK
 * began goes to GTK, which had the press. */
static void
moving_record (const dolly_input_event *record, guint button, GdkModifierType mask)
{
  GdkDollyDisplay *display = _gdk_dolly;
  GdkSurface *surface = display->moving;
  GdkRectangle frame;

  if (record->action != DOLLY_POINTER_ACTION_RELEASE)
    {
      if (!display->closing)
        _gdk_dolly_surface_move (surface, display->x - display->move_dx, display->y - display->move_dy);
      return;
    }
  if (!(display->state & mask))
    return;
  display->moving = NULL;
  _gdk_dolly_surface_frame (surface, &frame);
  if (display->closing && display->y >= frame.y && display->y < frame.y + GDK_DOLLY_TITLE_HEIGHT &&
      display->x >= frame.x + frame.width - GDK_DOLLY_TITLE_HEIGHT && display->x < frame.x + frame.width)
    _gdk_dolly_deliver (gdk_delete_event_new (surface));
  display->state &= ~mask;
  if (display->pressed)
    send_button (GDK_BUTTON_RELEASE, display->pressed, button);
  buttons_released ();
}

static void
pointer_record (const dolly_input_event *record)
{
  static const guint buttons[] = { 1, 2, 3, 8, 9 };
  GdkDollyDisplay *display = _gdk_dolly;
  const guint index = (record->flags >> 8) & 7;
  const guint button = index < G_N_ELEMENTS (buttons) ? buttons[index] : 0;
  const GdkModifierType mask = button >= 1 && button <= 3 ? GDK_BUTTON1_MASK << (button - 1) : 0;
  GdkSurface *target;

  display->state = (display->state & ~MODIFIERS) | _gdk_dolly_modifiers (record->modifiers);
  display->x = record->x;
  display->y = record->y;
  display->present = TRUE;
  if (display->moving)
    {
      moving_record (record, button, mask);
      return;
    }
  _gdk_dolly_pointer_changed (GDK_CROSSING_NORMAL);

  if (record->action == DOLLY_POINTER_ACTION_PRESS && button != 0)
    {
      gboolean in_title = FALSE;
      GdkSurface *hit = _gdk_dolly_surface_at (display->x, display->y, &in_title);

      /* A press on a toplevel brings it and its keys forward, unless a popup's grab decides what the press means. */
      if (hit && !seat_grab () && GDK_IS_TOPLEVEL (hit))
        {
          _gdk_dolly_surface_raise (hit);
          _gdk_dolly_set_focus (hit);
          _gdk_dolly_pointer_changed (GDK_CROSSING_NORMAL);
        }
      if (in_title && button == 1 && !seat_grab ())
        {
          int x, y;
          GdkRectangle frame;
          _gdk_dolly_surface_origin (hit, &x, &y);
          _gdk_dolly_surface_frame (hit, &frame);
          display->moving = hit;
          display->closing = display->x >= frame.x + frame.width - GDK_DOLLY_TITLE_HEIGHT;
          display->move_dx = display->x - x;
          display->move_dy = display->y - y;
          display->state |= mask;
          return;
        }
      target = pointer_target ();
      if (target && !display->pressed && display->pointer_real)
        display->pressed = target;
      if (target)
        send_button (GDK_BUTTON_PRESS, target, button);
      display->state |= mask;
    }
  else if (record->action == DOLLY_POINTER_ACTION_RELEASE && button != 0)
    {
      target = pointer_target ();
      if (target)
        send_button (GDK_BUTTON_RELEASE, target, button);
      display->state &= ~mask;
      buttons_released ();
    }
  else if ((target = pointer_target ()) != NULL)
    send_motion (target);
}

/* A notch of a wheel is one step: 100 pixels as Chromium counts it, three
 * lines as Firefox does, sent as a smooth scroll in steps of the wheel. */
static void
scroll_record (const dolly_input_event *record)
{
  GdkSurface *target = pointer_target ();
  double delta = record->y / 1000.0;

  if (target == NULL)
    return;
  if (record->action == DOLLY_SCROLL_UNIT_PIXEL)
    delta /= 100.0;
  else if (record->action == DOLLY_SCROLL_UNIT_LINE)
    delta /= 3.0;
  else
    delta *= 10.0;
  _gdk_dolly_deliver (gdk_scroll_event_new (target, _gdk_dolly->pointer, NULL, _gdk_dolly_time (), _gdk_dolly->state,
                                            0, delta, FALSE, GDK_SCROLL_UNIT_WHEEL,
                                            GDK_SCROLL_RELATIVE_DIRECTION_UNKNOWN));
}

static void
send_key (GdkEventType type, guint keyval, guint keycode, GdkModifierType state, gboolean is_modifier)
{
  GdkSurface *surface = _gdk_dolly->focus;
  GdkTranslatedKey translated, no_lock;

  if (surface == NULL || GDK_SURFACE_DESTROYED (surface))
    return;
  _gdk_dolly_keymap_translated (keycode, keyval, state, &translated, &no_lock);
  _gdk_dolly_deliver (gdk_key_event_new (type, surface, _gdk_dolly->keyboard, _gdk_dolly_time (), keycode, state,
                                         is_modifier, &translated, &no_lock, NULL));
}

static GdkModifierType
modifier_of (guint keyval)
{
  switch (keyval)
    {
    case GDK_KEY_Shift_L: case GDK_KEY_Shift_R: return GDK_SHIFT_MASK;
    case GDK_KEY_Control_L: case GDK_KEY_Control_R: return GDK_CONTROL_MASK;
    case GDK_KEY_Alt_L: case GDK_KEY_Alt_R: return GDK_ALT_MASK;
    case GDK_KEY_Super_L: case GDK_KEY_Super_R: return GDK_SUPER_MASK;
    default: return 0;
    }
}

static void
key_record (const dolly_input_event *record)
{
  GdkDollyDisplay *display = _gdk_dolly;
  const gboolean release = record->action == DOLLY_KEY_ACTION_RELEASE;
  GdkModifierType state;
  guint keyval, keycode;
  gboolean is_modifier;

  display->state = (display->state & ~MODIFIERS) | _gdk_dolly_modifiers (record->modifiers);
  /* What a composition writes comes as text when it ends. */
  if ((record->flags & DOLLY_INPUT_FLAG_COMPOSING) || !_gdk_dolly_keymap_translate (record, &keyval, &keycode, &is_modifier))
    return;
  /* An event's state is the one before it, as X has it: a modifier's own
   * press does not hold it yet, and its release still does. */
  state = display->state;
  if (release)
    state |= modifier_of (keyval);
  else
    state &= ~modifier_of (keyval);
  /* A paste is its chord's keys: the page's clipboard may hold what another program copied. */
  if (!release && ((state & GDK_CONTROL_MASK) || keyval == GDK_KEY_Insert))
    _gdk_dolly_clipboard_sync (GDK_DISPLAY (display)->clipboard);
  send_key (release ? GDK_KEY_RELEASE : GDK_KEY_PRESS, keyval, keycode, state, is_modifier);
}

/* Text that no key wrote, a composition's: each character as a key of its own. */
static void
text_record (const dolly_input_event *record)
{
  const GdkModifierType state = _gdk_dolly->state & GDK_LOCK_MASK;
  const gsize start = (gsize) record->key_length + record->code_length;
  char text[DOLLY_INPUT_EVENT_DATA_SIZE + 1];
  const char *p;

  if (start + record->text_length > sizeof (record->data))
    return;
  memcpy (text, record->data + start, record->text_length);
  text[record->text_length] = 0;
  if (!g_utf8_validate (text, -1, NULL))
    return;
  for (p = text; *p; p = g_utf8_next_char (p))
    {
      const gunichar character = g_utf8_get_char (p);
      const guint keyval = character == '\n' || character == '\r' ? GDK_KEY_Return
                           : character == '\t' ? GDK_KEY_Tab : gdk_unicode_to_keyval (character);
      send_key (GDK_KEY_PRESS, keyval, 0, state, FALSE);
      send_key (GDK_KEY_RELEASE, keyval, 0, state, FALSE);
    }
}

static void
translate (const dolly_input_event *record)
{
  GdkDollyDisplay *display = _gdk_dolly;

  switch (record->type)
    {
    case DOLLY_INPUT_EVENT_KEY:
      key_record (record);
      break;
    case DOLLY_INPUT_EVENT_TEXT:
      text_record (record);
      break;
    case DOLLY_INPUT_EVENT_POINTER:
      pointer_record (record);
      break;
    case DOLLY_INPUT_EVENT_SCROLL:
      scroll_record (record);
      break;
    case DOLLY_INPUT_EVENT_POINTER_PRESENCE:
      display->present = record->action != 0;
      _gdk_dolly_pointer_changed (GDK_CROSSING_NORMAL);
      break;
    case DOLLY_INPUT_EVENT_FOCUS:
      display->page_focused = record->action != 0;
      if (display->focus)
        _gdk_dolly_send_focus (display->focus, display->page_focused);
      if (!display->page_focused)
        release_buttons ();
      else
        /* The page may have been another program's meanwhile. */
        _gdk_dolly_damage_all ();
      break;
    case DOLLY_INPUT_EVENT_DROPPED:
      release_buttons ();
      break;
    case DOLLY_INPUT_EVENT_SURFACE:
      _gdk_dolly_page_resized (record->x, record->y);
      break;
    default:
      break;
    }
}

/* input@0 has a call that waits, not a descriptor: a thread waits in it and
 * wakes the main loop for each record. */
static gpointer
read_records (gpointer data)
{
  GdkDollyDisplay *display = data;
  const uint64_t generation = display->input;

  for (;;)
    {
      dolly_input_event *record = g_new (dolly_input_event, 1);
      const int status = dolly_input_next_event (generation, record, -1);
      if (status <= 0)
        {
          g_free (record);
          if (status < 0)
            return NULL;
          continue;
        }
      g_async_queue_push (display->records, record);
      g_main_context_wakeup (NULL);
    }
}

void
_gdk_dolly_display_queue_events (GdkDisplay *display)
{
  dolly_input_event *record;

  while ((record = g_async_queue_try_pop (GDK_DOLLY_DISPLAY (display)->records)) != NULL)
    {
      translate (record);
      g_free (record);
    }
}

static gboolean
source_ready (void)
{
  GdkDisplay *display = GDK_DISPLAY (_gdk_dolly);

  if (_gdk_event_queue_find_first (display) != NULL)
    return TRUE;
  return display->event_pause_count == 0 && g_async_queue_length (_gdk_dolly->records) > 0;
}

static gboolean
source_prepare (GSource *source, int *timeout)
{
  *timeout = -1;
  return source_ready ();
}

static gboolean
source_check (GSource *source)
{
  return source_ready ();
}

static gboolean
source_dispatch (GSource *source, GSourceFunc callback, gpointer data)
{
  GdkEvent *event = gdk_display_get_event (GDK_DISPLAY (_gdk_dolly));

  if (event)
    {
      _gdk_event_emit (event);
      gdk_event_unref (event);
    }
  return G_SOURCE_CONTINUE;
}

static GSourceFuncs source_funcs = { source_prepare, source_check, source_dispatch, NULL };

gboolean
_gdk_dolly_events_init (GdkDisplay *display)
{
  GdkDollyDisplay *dolly = GDK_DOLLY_DISPLAY (display);

  if (dolly_input_acquire (&dolly->input) != 0)
    return FALSE;
  dolly->records = g_async_queue_new ();
  dolly->source = g_source_new (&source_funcs, sizeof (GSource));
  g_source_set_name (dolly->source, "GDK Dolly event source");
  g_source_set_priority (dolly->source, GDK_PRIORITY_EVENTS);
  g_source_set_can_recurse (dolly->source, TRUE);
  g_source_attach (dolly->source, NULL);
  g_thread_unref (g_thread_new ("gdk-dolly-input", read_records, dolly));
  return TRUE;
}
