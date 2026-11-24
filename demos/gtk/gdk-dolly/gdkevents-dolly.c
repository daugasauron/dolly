/* The pointer and the keyboard: input@0's records become GDK's events for the
 * toplevel a server would send them to (the one under the pointer, the one
 * with the keys, the one that grabbed).
 * SPDX-License-Identifier: LGPL-2.1-or-later
 */
#include "config.h"

#include "gdkprivate-dolly.h"
#include "gdkseatdefaultprivate.h"
#include "gdkkeysyms.h"

#include <string.h>

#define BUTTONS (GDK_BUTTON1_MASK | GDK_BUTTON2_MASK | GDK_BUTTON3_MASK)
#define MODIFIERS (GDK_SHIFT_MASK | GDK_CONTROL_MASK | GDK_MOD1_MASK | GDK_MOD4_MASK | GDK_SUPER_MASK | \
                   GDK_LOCK_MASK | GDK_MOD2_MASK)

/* Devices. */

typedef GdkDevice GdkDollyDevice;
typedef GdkDeviceClass GdkDollyDeviceClass;
GType gdk_dolly_device_get_type (void);
G_DEFINE_TYPE (GdkDollyDevice, gdk_dolly_device, GDK_TYPE_DEVICE)

typedef GdkDeviceManager GdkDollyDeviceManager;
typedef GdkDeviceManagerClass GdkDollyDeviceManagerClass;
GType gdk_dolly_device_manager_get_type (void);
G_DEFINE_TYPE (GdkDollyDeviceManager, gdk_dolly_device_manager, GDK_TYPE_DEVICE_MANAGER)

static gboolean
is_keyboard (GdkDevice *device)
{
  return gdk_device_get_source (device) == GDK_SOURCE_KEYBOARD;
}

static void
set_devices (GdkEvent *event, GdkDevice *device)
{
  gdk_event_set_device (event, device);
  gdk_event_set_source_device (event, device);
  gdk_event_set_seat (event, gdk_device_get_seat (device));
}

/* The toplevel the pointer's events go to: the one it is over, unless a grab
 * takes them (all of them, or those over none of the program's windows). */
static GdkWindow *
pointer_target (GdkWindow *real)
{
  GdkDollyDisplay *display = _gdk_dolly;

  if (display->grab_window && (!display->grab_owner_events || real == NULL))
    return display->grab_window;
  return real;
}

static void
send_crossing (GdkEventType type, GdkWindow *window, GdkCrossingMode mode)
{
  GdkDollyDisplay *display = _gdk_dolly;
  GdkEvent *event;

  if (GDK_WINDOW_DESTROYED (window))
    return;
  event = gdk_event_new (type);
  event->crossing.window = g_object_ref (window);
  event->crossing.time = _gdk_dolly_time ();
  event->crossing.x = display->x - window->x;
  event->crossing.y = display->y - window->y;
  event->crossing.x_root = display->x;
  event->crossing.y_root = display->y;
  event->crossing.state = display->state;
  event->crossing.mode = mode;
  event->crossing.detail = GDK_NOTIFY_NONLINEAR;
  set_devices (event, display->pointer);
  _gdk_dolly_deliver (event);
}

void
_gdk_dolly_update_cursor (void)
{
  GdkDollyDisplay *display = _gdk_dolly;
  GdkCursor *cursor = NULL;
  guint32 shape = DOLLY_DISPLAY_CURSOR_DEFAULT;

  if (display->grab_window && display->grab_cursor)
    cursor = display->grab_cursor;
  else if (display->pointer_window)
    cursor = GDK_DOLLY_IMPL (display->pointer_window)->cursor;
  if (cursor)
    shape = _gdk_dolly_cursor_shape (cursor);
  if (shape != display->cursor_shape)
    {
      display->cursor_shape = shape;
      dolly_display_set_cursor (display->lease.generation, shape);
    }
}

/* The pointer moved, or the windows under it did, or a grab began or ended. */
void
_gdk_dolly_pointer_window_changed (GdkCrossingMode mode)
{
  GdkDollyDisplay *display = _gdk_dolly;
  gboolean in_title = FALSE;
  GdkWindow *real = display->present ? _gdk_dolly_window_at (display->x, display->y, &in_title) : NULL;
  GdkWindow *target, *old = display->pointer_window;

  /* A floating window's title is this backend's, not the program's. */
  if (in_title)
    real = NULL;
  display->pointer_real = real;
  target = pointer_target (real);
  if (target != old)
    {
      display->pointer_window = target;
      if (old)
        send_crossing (GDK_LEAVE_NOTIFY, old, mode);
      if (target)
        send_crossing (GDK_ENTER_NOTIFY, target, mode);
    }
  _gdk_dolly_update_cursor ();
}

/* A window left the screen: nothing of the pointer's is its any more. */
void
_gdk_dolly_window_gone (GdkWindow *window)
{
  GdkDollyDisplay *display = _gdk_dolly;

  if (display->grab_window == window)
    {
      display->grab_window = NULL;
      g_clear_object (&display->grab_cursor);
    }
  if (display->keyboard_grab == window)
    display->keyboard_grab = NULL;
  if (display->title_window == window)
    display->title_window = NULL;
  _gdk_dolly_pointer_window_changed (GDK_CROSSING_NORMAL);
}

void
_gdk_dolly_send_focus (GdkWindow *window, gboolean in)
{
  GdkEvent *event;

  if (GDK_WINDOW_DESTROYED (window))
    return;
  event = gdk_event_new (GDK_FOCUS_CHANGE);
  event->focus_change.window = g_object_ref (window);
  event->focus_change.in = in;
  set_devices (event, _gdk_dolly->keyboard);
  _gdk_dolly_deliver (event);
  gdk_synthesize_window_state (window, in ? 0 : GDK_WINDOW_STATE_FOCUSED, in ? GDK_WINDOW_STATE_FOCUSED : 0);
}

static gboolean
device_get_history (GdkDevice *device, GdkWindow *window, guint32 start, guint32 stop, GdkTimeCoord ***events,
                    gint *n_events)
{
  return FALSE;
}

static void
device_get_state (GdkDevice *device, GdkWindow *window, gdouble *axes, GdkModifierType *mask)
{
  gdouble x, y;

  gdk_window_get_device_position_double (window, device, &x, &y, mask);
  if (axes)
    {
      axes[0] = x;
      axes[1] = y;
    }
}

static void device_set_window_cursor (GdkDevice *device, GdkWindow *window, GdkCursor *cursor) {}
/* The page's pointer is the user's: it cannot be put elsewhere. */
static void device_warp (GdkDevice *device, GdkScreen *screen, gdouble x, gdouble y) {}
static void device_select_window_events (GdkDevice *device, GdkWindow *window, GdkEventMask mask) {}

static void
device_query_state (GdkDevice *device, GdkWindow *window, GdkWindow **root_window, GdkWindow **child_window,
                    gdouble *root_x, gdouble *root_y, gdouble *win_x, gdouble *win_y, GdkModifierType *mask)
{
  GdkDollyDisplay *display = _gdk_dolly;
  GdkWindow *toplevel = GDK_DOLLY_IMPL (window)->wrapper;

  if (is_keyboard (device))
    return;
  if (root_window)
    *root_window = gdk_screen_get_root_window (display->screen);
  if (root_x)
    *root_x = display->x;
  if (root_y)
    *root_y = display->y;
  if (win_x)
    *win_x = display->x - toplevel->x;
  if (win_y)
    *win_y = display->y - toplevel->y;
  if (mask)
    *mask = display->state;
  if (child_window)
    {
      /* Under the root the toplevel the pointer is over; a toplevel has no native child. */
      *child_window = toplevel;
      if (gdk_window_get_window_type (toplevel) == GDK_WINDOW_ROOT && display->pointer_real)
        *child_window = display->pointer_real;
    }
}

static GdkWindow *
device_window_at_position (GdkDevice *device, gdouble *win_x, gdouble *win_y, GdkModifierType *mask,
                           gboolean get_toplevel)
{
  GdkDollyDisplay *display = _gdk_dolly;
  GdkWindow *window = display->pointer_real;

  if (win_x)
    *win_x = window ? display->x - window->x : display->x;
  if (win_y)
    *win_y = window ? display->y - window->y : display->y;
  if (mask)
    *mask = display->state;
  return window;
}

static GdkGrabStatus
device_grab (GdkDevice *device, GdkWindow *window, gboolean owner_events, GdkEventMask event_mask,
             GdkWindow *confine_to, GdkCursor *cursor, guint32 time)
{
  GdkDollyDisplay *display = _gdk_dolly;

  if (is_keyboard (device))
    {
      display->keyboard_grab = window;
      display->keyboard_grab_owner_events = owner_events;
      return GDK_GRAB_SUCCESS;
    }
  display->grab_window = window;
  display->grab_owner_events = owner_events;
  display->grab_implicit = FALSE;
  g_set_object (&display->grab_cursor, cursor);
  _gdk_dolly_pointer_window_changed (GDK_CROSSING_GRAB);
  return GDK_GRAB_SUCCESS;
}

static void
device_ungrab (GdkDevice *device, guint32 time)
{
  GdkDollyDisplay *display = _gdk_dolly;
  GdkDisplay *gdk_display = GDK_DISPLAY (display);
  GdkDeviceGrabInfo *grab = _gdk_display_get_last_device_grab (gdk_display, device);

  if (grab)
    grab->serial_end = grab->serial_start;
  if (is_keyboard (device))
    {
      display->keyboard_grab = NULL;
      return;
    }
  display->grab_window = NULL;
  g_clear_object (&display->grab_cursor);
  _gdk_dolly_pointer_window_changed (GDK_CROSSING_UNGRAB);
  _gdk_display_device_grab_update (gdk_display, device, device, _gdk_display_get_next_serial (gdk_display));
}

static void
gdk_dolly_device_class_init (GdkDollyDeviceClass *class)
{
  class->get_history = device_get_history;
  class->get_state = device_get_state;
  class->set_window_cursor = device_set_window_cursor;
  class->warp = device_warp;
  class->query_state = device_query_state;
  class->grab = device_grab;
  class->ungrab = device_ungrab;
  class->window_at_position = device_window_at_position;
  class->select_window_events = device_select_window_events;
}

static void
gdk_dolly_device_init (GdkDollyDevice *device)
{
  _gdk_device_add_axis (device, GDK_NONE, GDK_AXIS_X, 0, 0, 1);
  _gdk_device_add_axis (device, GDK_NONE, GDK_AXIS_Y, 0, 0, 1);
}

static GList *
device_manager_list_devices (GdkDeviceManager *manager, GdkDeviceType type)
{
  GList *devices = NULL;

  if (type == GDK_DEVICE_TYPE_MASTER)
    {
      devices = g_list_prepend (devices, _gdk_dolly->keyboard);
      devices = g_list_prepend (devices, _gdk_dolly->pointer);
    }
  return devices;
}

static GdkDevice *
device_manager_get_client_pointer (GdkDeviceManager *manager)
{
  return _gdk_dolly->pointer;
}

static void
gdk_dolly_device_manager_class_init (GdkDollyDeviceManagerClass *class)
{
  class->list_devices = device_manager_list_devices;
  class->get_client_pointer = device_manager_get_client_pointer;
}

static void gdk_dolly_device_manager_init (GdkDollyDeviceManager *manager) {}

void
_gdk_dolly_devices_init (GdkDisplay *display)
{
  GdkDollyDisplay *dolly = GDK_DOLLY_DISPLAY (display);
  GdkSeat *seat;

  display->device_manager = g_object_new (gdk_dolly_device_manager_get_type (), "display", display, NULL);
  dolly->pointer = g_object_new (gdk_dolly_device_get_type (), "name", "Core Pointer",
                                 "type", GDK_DEVICE_TYPE_MASTER, "input-source", GDK_SOURCE_MOUSE,
                                 "input-mode", GDK_MODE_SCREEN, "has-cursor", TRUE, "display", display,
                                 "device-manager", display->device_manager, NULL);
  dolly->keyboard = g_object_new (gdk_dolly_device_get_type (), "name", "Core Keyboard",
                                  "type", GDK_DEVICE_TYPE_MASTER, "input-source", GDK_SOURCE_KEYBOARD,
                                  "input-mode", GDK_MODE_SCREEN, "has-cursor", FALSE, "display", display,
                                  "device-manager", display->device_manager, NULL);
  _gdk_device_set_associated_device (dolly->pointer, dolly->keyboard);
  _gdk_device_set_associated_device (dolly->keyboard, dolly->pointer);
  seat = gdk_seat_default_new_for_master_pair (dolly->pointer, dolly->keyboard);
  gdk_display_add_seat (display, seat);
  g_object_unref (seat);
}

/* Records to events. */

static void
send_button (GdkEventType type, GdkWindow *window, guint button)
{
  GdkDollyDisplay *display = _gdk_dolly;
  GdkEvent *event = gdk_event_new (type);

  event->button.window = g_object_ref (window);
  event->button.time = _gdk_dolly_time ();
  event->button.x = display->x - window->x;
  event->button.y = display->y - window->y;
  event->button.x_root = display->x;
  event->button.y_root = display->y;
  event->button.button = button;
  event->button.state = display->state;
  set_devices (event, display->pointer);
  _gdk_dolly_deliver (event);
}

static void
send_motion (GdkWindow *window)
{
  GdkDollyDisplay *display = _gdk_dolly;
  GdkEvent *event = gdk_event_new (GDK_MOTION_NOTIFY);

  event->motion.window = g_object_ref (window);
  event->motion.time = _gdk_dolly_time ();
  event->motion.x = display->x - window->x;
  event->motion.y = display->y - window->y;
  event->motion.x_root = display->x;
  event->motion.y_root = display->y;
  event->motion.state = display->state;
  set_devices (event, display->pointer);
  _gdk_dolly_deliver (event);
}

static void
send_scroll (GdkWindow *window, GdkScrollDirection direction, gdouble delta)
{
  GdkDollyDisplay *display = _gdk_dolly;
  GdkEvent *event = gdk_event_new (GDK_SCROLL);

  event->scroll.window = g_object_ref (window);
  event->scroll.time = _gdk_dolly_time ();
  event->scroll.x = display->x - window->x;
  event->scroll.y = display->y - window->y;
  event->scroll.x_root = display->x;
  event->scroll.y_root = display->y;
  event->scroll.state = display->state;
  event->scroll.direction = direction;
  event->scroll.delta_y = delta;
  set_devices (event, display->pointer);
  /* A widget that takes the smooth event does not take the steps made of it. */
  if (direction != GDK_SCROLL_SMOOTH)
    gdk_event_set_pointer_emulated (event, TRUE);
  _gdk_dolly_deliver (event);
}

static void
end_implicit_grab (void)
{
  GdkDollyDisplay *display = _gdk_dolly;

  if (display->grab_window && display->grab_implicit && !(display->state & BUTTONS))
    {
      display->grab_window = NULL;
      _gdk_dolly_pointer_window_changed (GDK_CROSSING_UNGRAB);
    }
}

/* The page stopped telling: a button whose release may be lost is let go. */
static void
release_buttons (void)
{
  GdkDollyDisplay *display = _gdk_dolly;
  guint button;

  display->title_window = NULL;
  for (button = 1; button <= 3; button++)
    if (display->state & (GDK_BUTTON1_MASK << (button - 1)))
      {
        GdkWindow *target = pointer_target (display->pointer_real);
        if (target)
          send_button (GDK_BUTTON_RELEASE, target, button);
        display->state &= ~(GDK_BUTTON1_MASK << (button - 1));
      }
  end_implicit_grab ();
}

/* A press on a floating window's title moves the window until the release;
 * one on its box closes it at a release there. */
static void
title_record (const dolly_input_event *record, guint mask)
{
  GdkDollyDisplay *display = _gdk_dolly;
  GdkWindow *window = display->title_window;
  GdkRectangle frame;

  if (record->action != DOLLY_POINTER_ACTION_RELEASE)
    {
      if (!display->title_close)
        _gdk_dolly_window_move (window, display->x - display->title_dx, display->y - display->title_dy);
      return;
    }
  display->state &= ~mask;
  display->title_window = NULL;
  _gdk_dolly_window_frame (window, &frame);
  if (display->title_close && display->y >= frame.y && display->y < frame.y + GDK_DOLLY_TITLE_HEIGHT &&
      display->x >= frame.x + frame.width - GDK_DOLLY_TITLE_HEIGHT && display->x < frame.x + frame.width)
    {
      GdkEvent *event = gdk_event_new (GDK_DELETE);
      event->any.window = g_object_ref (window);
      _gdk_dolly_deliver (event);
    }
  _gdk_dolly_pointer_window_changed (GDK_CROSSING_NORMAL);
}

static void
pointer_record (const dolly_input_event *record)
{
  static const guint buttons[] = { 1, 2, 3, 8, 9 };
  GdkDollyDisplay *display = _gdk_dolly;
  const guint index = (record->flags >> 8) & 7;
  const guint button = index < G_N_ELEMENTS (buttons) ? buttons[index] : 0;
  const guint mask = button >= 1 && button <= 3 ? GDK_BUTTON1_MASK << (button - 1) : 0;
  GdkWindow *target;

  display->state = (display->state & ~MODIFIERS) | _gdk_dolly_modifiers (record->modifiers);
  display->x = record->x;
  display->y = record->y;
  display->present = TRUE;
  if (display->title_window)
    {
      title_record (record, mask);
      return;
    }
  _gdk_dolly_pointer_window_changed (GDK_CROSSING_NORMAL);

  if (record->action == DOLLY_POINTER_ACTION_PRESS && button != 0)
    {
      gboolean in_title = FALSE;
      GdkWindow *hit = _gdk_dolly_window_at (display->x, display->y, &in_title);

      /* A press on a window brings it and its keys forward, unless a menu or
       * another grab is deciding what the press means. */
      if (hit && !display->grab_window && hit->window_type == GDK_WINDOW_TOPLEVEL)
        {
          _gdk_dolly_window_raise (hit);
          if (hit->accept_focus)
            _gdk_dolly_set_focus (hit);
        }
      if (in_title)
        {
          GdkRectangle frame;
          _gdk_dolly_window_frame (hit, &frame);
          if (button == 1 && !display->grab_window)
            {
              display->title_window = hit;
              display->title_close = display->x >= frame.x + frame.width - GDK_DOLLY_TITLE_HEIGHT;
              display->title_dx = display->x - hit->x;
              display->title_dy = display->y - hit->y;
              display->state |= mask;
              return;
            }
        }
      target = pointer_target (display->pointer_real);
      if (target)
        {
          if (!display->grab_window)
            {
              display->grab_window = target;
              display->grab_owner_events = FALSE;
              display->grab_implicit = TRUE;
            }
          send_button (GDK_BUTTON_PRESS, target, button);
        }
      display->state |= mask;
    }
  else if (record->action == DOLLY_POINTER_ACTION_RELEASE && button != 0)
    {
      target = pointer_target (display->pointer_real);
      if (target)
        send_button (GDK_BUTTON_RELEASE, target, button);
      display->state &= ~mask;
      end_implicit_grab ();
    }
  else
    {
      target = pointer_target (display->pointer_real);
      if (target)
        send_motion (target);
    }
}

/* A notch of a wheel is one step: 100 pixels as Chromium counts it, three
 * lines as Firefox does. */
static void
scroll_record (const dolly_input_event *record)
{
  GdkDollyDisplay *display = _gdk_dolly;
  GdkWindow *target = pointer_target (display->pointer_real);
  gdouble delta = record->y / 1000.0;

  if (target == NULL)
    return;
  if (record->action == DOLLY_SCROLL_UNIT_PIXEL)
    delta /= 100.0;
  else if (record->action == DOLLY_SCROLL_UNIT_LINE)
    delta /= 3.0;
  else
    delta *= 10.0;
  send_scroll (target, GDK_SCROLL_SMOOTH, delta);
  display->scroll_rest += delta;
  for (; display->scroll_rest >= 1.0; display->scroll_rest -= 1.0)
    send_scroll (target, GDK_SCROLL_DOWN, 0);
  for (; display->scroll_rest <= -1.0; display->scroll_rest += 1.0)
    send_scroll (target, GDK_SCROLL_UP, 0);
}

static GdkWindow *
key_target (void)
{
  GdkDollyDisplay *display = _gdk_dolly;

  if (display->keyboard_grab && (!display->keyboard_grab_owner_events || display->focus == NULL))
    return display->keyboard_grab;
  return display->focus;
}

static void
send_key (GdkEventType type, guint keyval, guint16 keycode, guint state, gboolean is_modifier)
{
  GdkWindow *window = key_target ();
  gunichar character = gdk_keyval_to_unicode (keyval);
  gchar text[7] = "";
  GdkEvent *event;

  if (window == NULL)
    return;
  event = gdk_event_new (type);
  event->key.window = g_object_ref (window);
  event->key.time = _gdk_dolly_time ();
  event->key.state = state;
  event->key.keyval = keyval;
  event->key.hardware_keycode = keycode;
  event->key.is_modifier = is_modifier;
  gdk_event_set_scancode (event, keycode);
  /* The text a program of GDK 2's time reads from the event. */
  if (keyval == GDK_KEY_Return || keyval == GDK_KEY_KP_Enter)
    text[0] = '\r';
  else if (character != 0 && !(state & (GDK_CONTROL_MASK | GDK_MOD1_MASK)))
    text[g_unichar_to_utf8 (character, text)] = 0;
  event->key.string = g_strdup (text);
  event->key.length = strlen (text);
  set_devices (event, _gdk_dolly->keyboard);
  _gdk_dolly_deliver (event);
}

static guint
modifier_of (guint keyval)
{
  switch (keyval)
    {
    case GDK_KEY_Shift_L: case GDK_KEY_Shift_R: return GDK_SHIFT_MASK;
    case GDK_KEY_Control_L: case GDK_KEY_Control_R: return GDK_CONTROL_MASK;
    case GDK_KEY_Alt_L: case GDK_KEY_Alt_R: return GDK_MOD1_MASK;
    case GDK_KEY_Super_L: case GDK_KEY_Super_R: return GDK_MOD4_MASK | GDK_SUPER_MASK;
    default: return 0;
    }
}

static void
key_record (const dolly_input_event *record)
{
  GdkDollyDisplay *display = _gdk_dolly;
  const gboolean release = record->action == DOLLY_KEY_ACTION_RELEASE;
  guint keyval, state;
  guint16 keycode;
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
  send_key (release ? GDK_KEY_RELEASE : GDK_KEY_PRESS, keyval, keycode, state, is_modifier);
}

/* Text that no key wrote, a composition's or a paste's: each character as a key of its own. */
static void
text_record (const dolly_input_event *record)
{
  const guint state = _gdk_dolly->state & (GDK_LOCK_MASK | GDK_MOD2_MASK);
  const gsize start = (gsize) record->key_length + record->code_length;
  gchar text[DOLLY_INPUT_EVENT_DATA_SIZE + 1];
  const gchar *p;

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
      _gdk_dolly_pointer_window_changed (GDK_CROSSING_NORMAL);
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
      _gdk_dolly_screen_resized (record->x, record->y);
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
source_prepare (GSource *source, gint *timeout)
{
  gboolean ready;

  gdk_threads_enter ();
  *timeout = -1;
  ready = source_ready ();
  gdk_threads_leave ();
  return ready;
}

static gboolean
source_check (GSource *source)
{
  gboolean ready;

  gdk_threads_enter ();
  ready = source_ready ();
  gdk_threads_leave ();
  return ready;
}

static gboolean
source_dispatch (GSource *source, GSourceFunc callback, gpointer data)
{
  GdkEvent *event;

  gdk_threads_enter ();
  event = gdk_display_get_event (GDK_DISPLAY (_gdk_dolly));
  if (event)
    {
      _gdk_event_emit (event);
      gdk_event_free (event);
    }
  gdk_threads_leave ();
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
  g_source_set_name (dolly->source, "GDK Dolly Event source");
  g_source_set_priority (dolly->source, GDK_PRIORITY_EVENTS);
  g_source_set_can_recurse (dolly->source, TRUE);
  g_source_attach (dolly->source, NULL);
  g_thread_unref (g_thread_new ("gdk-dolly-input", read_records, dolly));
  return TRUE;
}
