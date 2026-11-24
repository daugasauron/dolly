/* Selections and drags. A selection's owner is a window of this program; the
 * CLIPBOARD selection is also the page's clipboard (clipboard@0), as text:
 * what the program copies is written there, and what the user pastes from
 * elsewhere is read from there.
 * SPDX-License-Identifier: LGPL-2.1-or-later
 */
#include "config.h"

#include "gdkprivate-dolly.h"
#include "gdkdndprivate.h"
#include "gdkselection.h"
#include "gdkproperty.h"

#include <dolly/clipboard.h>
#include <string.h>

/* The page's clipboard, the text this program last wrote there, and the
 * answer to the last request for a selection, which its requestor reads. */
static uint64_t clipboard;
static gchar *exported;
static guchar *answer;
static gint answer_length, answer_format;
static GdkAtom answer_type;

static GdkAtom
atom (const gchar *name)
{
  return gdk_atom_intern_static_string (name);
}

/* Without the page's clipboard (a program this one was started by may hold
 * it) copies stay in the program and a paste arrives as typed text. */
void
_gdk_dolly_selection_init (void)
{
  _gdk_dolly->selections = g_hash_table_new (NULL, NULL);
  if (dolly_clipboard_acquire (&clipboard) != 0)
    clipboard = 0;
}

void
_gdk_dolly_selection_finish (void)
{
  if (clipboard != 0)
    dolly_clipboard_release (clipboard);
  clipboard = 0;
}

static GHashTable *
owners (void)
{
  return _gdk_dolly->selections;
}

/* The page's clipboard as it is now; NULL when it has none for this program. */
static gchar *
clipboard_text (void)
{
  gchar *text;
  gint64 length;

  if (clipboard == 0)
    return NULL;
  text = g_malloc (DOLLY_CLIPBOARD_CAPACITY + 1);
  length = dolly_clipboard_read (clipboard, text, DOLLY_CLIPBOARD_CAPACITY);
  if (length < 0)
    {
      g_free (text);
      return NULL;
    }
  text[MIN (length, DOLLY_CLIPBOARD_CAPACITY)] = 0;
  return text;
}

static void
selection_event (GdkEventType type, GdkWindow *window, GdkAtom selection, GdkAtom target, GdkAtom property, guint32 time)
{
  GdkEvent *event = gdk_event_new (type);

  event->selection.window = g_object_ref (window);
  event->selection.selection = selection;
  event->selection.target = target;
  event->selection.property = property;
  event->selection.time = time;
  if (type == GDK_SELECTION_REQUEST)
    event->selection.requestor = g_object_ref (window);
  _gdk_dolly_deliver (event);
}

static void
disown (GdkAtom selection)
{
  GdkWindow *old = g_hash_table_lookup (owners (), selection);

  g_hash_table_remove (owners (), selection);
  if (old && !GDK_WINDOW_DESTROYED (old))
    selection_event (GDK_SELECTION_CLEAR, old, selection, GDK_NONE, GDK_NONE, _gdk_dolly_time ());
}

static GdkWindow *
display_get_selection_owner (GdkDisplay *display, GdkAtom selection)
{
  /* The clipboard is this program's while the page still has the text it wrote. */
  if (selection == GDK_SELECTION_CLIPBOARD && exported && g_hash_table_lookup (owners (), selection))
    {
      gchar *text = clipboard_text ();
      if (text && strcmp (text, exported) != 0)
        {
          g_clear_pointer (&exported, g_free);
          disown (selection);
        }
      g_free (text);
    }
  return g_hash_table_lookup (owners (), selection);
}

static gboolean
display_set_selection_owner (GdkDisplay *display, GdkWindow *owner, GdkAtom selection, guint32 time, gboolean send_event)
{
  GdkWindow *old = g_hash_table_lookup (owners (), selection);

  if (owner)
    g_hash_table_insert (owners (), selection, owner);
  else
    g_hash_table_remove (owners (), selection);
  if (old && old != owner && !GDK_WINDOW_DESTROYED (old))
    selection_event (GDK_SELECTION_CLEAR, old, selection, GDK_NONE, GDK_NONE, time);
  /* The owner is asked for its text as another program would ask it; its
   * answer (the window's change_property) goes to the page's clipboard. */
  if (owner && selection == GDK_SELECTION_CLIPBOARD && clipboard != 0)
    selection_event (GDK_SELECTION_REQUEST, owner, selection, atom ("UTF8_STRING"), atom ("GDK_DOLLY_CLIPBOARD"), time);
  return TRUE;
}

void
_gdk_dolly_selection_property_changed (GdkAtom property, GdkAtom type, gint format, const guchar *data, gint n_elements)
{
  if (property != atom ("GDK_DOLLY_CLIPBOARD") || format != 8 || clipboard == 0 || n_elements > (gint) DOLLY_CLIPBOARD_CAPACITY)
    return;
  if (dolly_clipboard_write (clipboard, data, n_elements) == 0)
    {
      g_free (exported);
      exported = g_strndup ((const gchar *) data, n_elements);
    }
}

void
_gdk_dolly_selection_window_gone (GdkWindow *window)
{
  GHashTableIter iter;
  gpointer owner;

  if (_gdk_dolly->selections == NULL)
    return;
  g_hash_table_iter_init (&iter, _gdk_dolly->selections);
  while (g_hash_table_iter_next (&iter, NULL, &owner))
    if (owner == window)
      g_hash_table_iter_remove (&iter);
}

/* GTK answers a request for a selection one of its own widgets owns without
 * asking here. What is left is the page's clipboard, as text and as the list
 * of the forms text has; any other selection has no owner, and the requestor
 * hears so. */
static void
display_convert_selection (GdkDisplay *display, GdkWindow *requestor, GdkAtom selection, GdkAtom target, guint32 time)
{
  gchar *text = selection == GDK_SELECTION_CLIPBOARD ? clipboard_text () : NULL;
  const GdkAtom forms[] = { atom ("UTF8_STRING"), atom ("text/plain;charset=utf-8"), atom ("TEXT"), atom ("STRING"),
                            atom ("text/plain") };
  gboolean answered = FALSE;
  gsize i;

  g_clear_pointer (&answer, g_free);
  if (text && *text && target == atom ("TARGETS"))
    {
      answer = g_memdup (forms, sizeof (forms));
      answer_length = sizeof (forms);
      answer_type = GDK_SELECTION_TYPE_ATOM;
      answer_format = 32;
      answered = TRUE;
    }
  for (i = 0; text && *text && !answered && i < G_N_ELEMENTS (forms); i++)
    if (target == forms[i])
      {
        answer = (guchar *) g_steal_pointer (&text);
        answer_length = strlen ((const gchar *) answer);
        answer_type = target == atom ("TEXT") ? atom ("UTF8_STRING") : target;
        answer_format = 8;
        answered = TRUE;
      }
  g_free (text);
  selection_event (GDK_SELECTION_NOTIFY, requestor, selection, target, answered ? atom ("GDK_SELECTION") : GDK_NONE, time);
}

static void
display_send_selection_notify (GdkDisplay *display, GdkWindow *requestor, GdkAtom selection, GdkAtom target,
                               GdkAtom property, guint32 time) {}

static gint
display_get_selection_property (GdkDisplay *display, GdkWindow *requestor, guchar **data, GdkAtom *type, gint *format)
{
  const gint length = answer ? answer_length : 0;

  if (type)
    *type = answer ? answer_type : GDK_NONE;
  if (format)
    *format = answer ? answer_format : 0;
  if (data)
    {
      /* One byte more than the answer, a NUL, as X's answers have. */
      *data = answer ? g_malloc0 (length + 1) : NULL;
      if (answer)
        memcpy (*data, answer, length);
    }
  return length;
}

static gboolean display_no (GdkDisplay *display) { return FALSE; }
static gboolean display_no_notification (GdkDisplay *display, GdkAtom selection) { return FALSE; }

static void
display_store_clipboard (GdkDisplay *display, GdkWindow *window, guint32 time, const GdkAtom *targets, gint n_targets) {}

/* Text between widgets is UTF-8, or Latin-1 as STRING: strings that end at a NUL. */
static gint
display_text_property_to_utf8_list (GdkDisplay *display, GdkAtom encoding, gint format, const guchar *text,
                                    gint length, gchar ***list)
{
  const gboolean latin1 = encoding == GDK_TARGET_STRING;
  GPtrArray *strings;
  const gchar *start = (const gchar *) text, *end = start + length;
  gint count;

  if (list)
    *list = NULL;
  if (!latin1 && encoding != gdk_atom_intern_static_string ("UTF8_STRING"))
    return 0;
  strings = g_ptr_array_new ();
  while (start < end)
    {
      const gchar *stop = memchr (start, 0, end - start);
      gchar *string;
      if (stop == NULL)
        stop = end;
      string = latin1 ? g_convert (start, stop - start, "UTF-8", "ISO-8859-1", NULL, NULL, NULL)
                      : g_utf8_make_valid (start, stop - start);
      if (string)
        g_ptr_array_add (strings, string);
      start = stop + 1;
    }
  count = strings->len;
  g_ptr_array_add (strings, NULL);
  if (list)
    *list = (gchar **) g_ptr_array_free (strings, FALSE);
  else
    g_strfreev ((gchar **) g_ptr_array_free (strings, FALSE));
  return count;
}

static gchar *
display_utf8_to_string_target (GdkDisplay *display, const gchar *text)
{
  return g_strdup (text);
}

void
_gdk_dolly_selection_class_init (GdkDisplayClass *class)
{
  class->get_selection_owner = display_get_selection_owner;
  class->set_selection_owner = display_set_selection_owner;
  class->send_selection_notify = display_send_selection_notify;
  class->get_selection_property = display_get_selection_property;
  class->convert_selection = display_convert_selection;
  class->text_property_to_utf8_list = display_text_property_to_utf8_list;
  class->utf8_to_string_target = display_utf8_to_string_target;
  class->supports_selection_notification = display_no;
  class->request_selection_notification = display_no_notification;
  class->supports_clipboard_persistence = display_no;
  class->store_clipboard = display_store_clipboard;
}

/* A drag has no window of another program to go to; GTK is told that none takes it. */

typedef GdkDragContext GdkDollyDragContext;
typedef GdkDragContextClass GdkDollyDragContextClass;
GType gdk_dolly_drag_context_get_type (void);
G_DEFINE_TYPE (GdkDollyDragContext, gdk_dolly_drag_context, GDK_TYPE_DRAG_CONTEXT)

static void gdk_dolly_drag_context_init (GdkDollyDragContext *context) {}

static GdkWindow *
drag_find_window (GdkDragContext *context, GdkWindow *drag_window, GdkScreen *screen, gint x_root, gint y_root,
                  GdkDragProtocol *protocol)
{
  return NULL;
}

static gboolean
drag_motion (GdkDragContext *context, GdkWindow *dest_window, GdkDragProtocol protocol, gint root_x, gint root_y,
             GdkDragAction suggested_action, GdkDragAction possible_actions, guint32 time)
{
  return FALSE;
}

static void drag_time (GdkDragContext *context, guint32 time) {}
static void drag_status (GdkDragContext *context, GdkDragAction action, guint32 time) {}
static void drag_flag (GdkDragContext *context, gboolean flag, guint32 time) {}
static GdkAtom drag_get_selection (GdkDragContext *context) { return GDK_NONE; }
static gboolean drag_drop_status (GdkDragContext *context) { return FALSE; }

static void
gdk_dolly_drag_context_class_init (GdkDollyDragContextClass *class)
{
  class->find_window = drag_find_window;
  class->drag_status = drag_status;
  class->drag_motion = drag_motion;
  class->drag_abort = drag_time;
  class->drag_drop = drag_time;
  class->drop_reply = drag_flag;
  class->drop_finish = drag_flag;
  class->drop_status = drag_drop_status;
  class->get_selection = drag_get_selection;
}

GdkDragContext *
_gdk_dolly_window_drag_begin (GdkWindow *window, GdkDevice *device, GList *targets, gint x_root, gint y_root)
{
  GdkDragContext *context = g_object_new (gdk_dolly_drag_context_get_type (), NULL);

  context->display = gdk_window_get_display (window);
  return context;
}
