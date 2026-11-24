/* The clipboard is the page's (clipboard@0), as text: what the program copies
 * is written there, and what another program or the browser put there is
 * what a paste reads. The primary selection stays in the program.
 * SPDX-License-Identifier: LGPL-2.1-or-later
 */
#include "config.h"

#include "gdkprivate-dolly.h"

#include "gdkcontentformats.h"
#include "gdkcontentserializer.h"

#include <dolly/clipboard.h>
#include <string.h>

#define TEXT "text/plain;charset=utf-8"

typedef struct
{
  GdkClipboard parent_instance;

  uint64_t lease;
  /* The page's text when the program last copied, or what it wrote there:
   * another text there is someone else's copy. */
  char *seen;
  GCancellable *writing;
} GdkDollyClipboard;
typedef GdkClipboardClass GdkDollyClipboardClass;
G_DEFINE_TYPE (GdkDollyClipboard, gdk_dolly_clipboard, GDK_TYPE_CLIPBOARD)

static void gdk_dolly_clipboard_init (GdkDollyClipboard *self) {}

/* The page's clipboard as it is now; NULL when it has none for this program. */
static char *
page_text (GdkDollyClipboard *self)
{
  char *text;
  gint64 length;

  if (self->lease == 0)
    return NULL;
  text = g_malloc (DOLLY_CLIPBOARD_CAPACITY + 1);
  length = dolly_clipboard_read (self->lease, text, DOLLY_CLIPBOARD_CAPACITY);
  if (length < 0)
    {
      g_free (text);
      return NULL;
    }
  text[MIN (length, DOLLY_CLIPBOARD_CAPACITY)] = 0;
  return text;
}

static void
claim_page (GdkDollyClipboard *self, char *text)
{
  const char *types[] = { TEXT, "text/plain" };
  GdkContentFormats *formats = gdk_content_formats_new (types, *text ? G_N_ELEMENTS (types) : 0);

  g_free (self->seen);
  self->seen = text;
  gdk_clipboard_claim_remote (GDK_CLIPBOARD (self), formats);
  gdk_content_formats_unref (formats);
}

/* Before a paste's keys: the page's text, if another program copied it since this one did. */
void
_gdk_dolly_clipboard_sync (GdkClipboard *clipboard)
{
  GdkDollyClipboard *self = (GdkDollyClipboard *) clipboard;
  char *text = page_text (self);

  if (text && g_strcmp0 (text, self->seen) != 0)
    claim_page (self, text);
  else
    g_free (text);
}

static void
written (GObject *source, GAsyncResult *result, gpointer data)
{
  GdkDollyClipboard *self = (GdkDollyClipboard *) source;
  GMemoryOutputStream *stream = data;
  GBytes *bytes;
  gsize length;
  const char *text;

  if (gdk_clipboard_write_finish (GDK_CLIPBOARD (self), result, NULL))
    {
      g_output_stream_close (G_OUTPUT_STREAM (stream), NULL, NULL);
      bytes = g_memory_output_stream_steal_as_bytes (stream);
      text = g_bytes_get_data (bytes, &length);
      if (length <= DOLLY_CLIPBOARD_CAPACITY && dolly_clipboard_write (self->lease, text, length) == 0)
        {
          g_free (self->seen);
          self->seen = g_strndup (text, length);
        }
      g_bytes_unref (bytes);
    }
  g_object_unref (stream);
}

/* A copy of text is written to the page as another program would ask for it. */
static gboolean
clipboard_claim (GdkClipboard *clipboard, GdkContentFormats *formats, gboolean local, GdkContentProvider *content)
{
  GdkDollyClipboard *self = (GdkDollyClipboard *) clipboard;
  GdkContentFormats *serializable;
  gboolean claimed;

  if (self->writing)
    {
      g_cancellable_cancel (self->writing);
      g_clear_object (&self->writing);
    }
  claimed = GDK_CLIPBOARD_CLASS (gdk_dolly_clipboard_parent_class)->claim (clipboard, formats, local, content);
  if (!local || content == NULL || self->lease == 0)
    return claimed;
  g_free (self->seen);
  self->seen = page_text (self);
  serializable = gdk_content_formats_union_serialize_mime_types (gdk_content_formats_ref (formats));
  if (gdk_content_formats_contain_mime_type (serializable, TEXT))
    {
      self->writing = g_cancellable_new ();
      GOutputStream *stream = g_memory_output_stream_new_resizable ();
      gdk_clipboard_write_async (clipboard, g_intern_static_string (TEXT), stream, G_PRIORITY_DEFAULT, self->writing,
                                 written, stream);
    }
  gdk_content_formats_unref (serializable);
  return claimed;
}

static void
clipboard_read_async (GdkClipboard *clipboard, GdkContentFormats *formats, int io_priority, GCancellable *cancellable,
                      GAsyncReadyCallback callback, gpointer user_data)
{
  GdkDollyClipboard *self = (GdkDollyClipboard *) clipboard;
  GTask *task = g_task_new (clipboard, cancellable, callback, user_data);
  const char *type = gdk_content_formats_contain_mime_type (formats, TEXT) ? TEXT
                   : gdk_content_formats_contain_mime_type (formats, "text/plain") ? "text/plain" : NULL;
  char *text = type ? page_text (self) : NULL;

  g_task_set_source_tag (task, clipboard_read_async);
  g_task_set_priority (task, io_priority);
  if (text == NULL || *text == 0)
    {
      g_free (text);
      g_task_return_new_error (task, G_IO_ERROR, G_IO_ERROR_NOT_SUPPORTED, "The page's clipboard has no text");
    }
  else
    {
      g_task_set_task_data (task, (gpointer) g_intern_string (type), NULL);
      g_task_return_pointer (task, g_memory_input_stream_new_from_data (text, strlen (text), g_free), g_object_unref);
    }
  g_object_unref (task);
}

static GInputStream *
clipboard_read_finish (GdkClipboard *clipboard, GAsyncResult *result, const char **out_mime_type, GError **error)
{
  if (out_mime_type)
    *out_mime_type = g_task_get_task_data (G_TASK (result));
  return g_task_propagate_pointer (G_TASK (result), error);
}

static void
gdk_dolly_clipboard_finalize (GObject *object)
{
  GdkDollyClipboard *self = (GdkDollyClipboard *) object;

  _gdk_dolly_clipboard_finish (GDK_CLIPBOARD (self));
  g_free (self->seen);
  G_OBJECT_CLASS (gdk_dolly_clipboard_parent_class)->finalize (object);
}

static void
gdk_dolly_clipboard_class_init (GdkDollyClipboardClass *class)
{
  G_OBJECT_CLASS (class)->finalize = gdk_dolly_clipboard_finalize;
  class->claim = clipboard_claim;
  class->read_async = clipboard_read_async;
  class->read_finish = clipboard_read_finish;
}

/* Without the page's clipboard (a program this one started may hold it)
 * copies stay in the program and a paste arrives as typed text. */
GdkClipboard *
_gdk_dolly_clipboard_new (GdkDisplay *display)
{
  GdkDollyClipboard *self = g_object_new (gdk_dolly_clipboard_get_type (), "display", display, NULL);
  char *text;

  if (dolly_clipboard_acquire (&self->lease) != 0)
    self->lease = 0;
  if ((text = page_text (self)) != NULL)
    claim_page (self, text);
  return GDK_CLIPBOARD (self);
}

void
_gdk_dolly_clipboard_finish (GdkClipboard *clipboard)
{
  GdkDollyClipboard *self = (GdkDollyClipboard *) clipboard;

  if (self->writing)
    {
      g_cancellable_cancel (self->writing);
      g_clear_object (&self->writing);
    }
  if (self->lease != 0)
    dolly_clipboard_release (self->lease);
  self->lease = 0;
}
