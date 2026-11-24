/* gtk4-check: a GTK 4 and libadwaita window of the widgets and controllers a
 * browser's front end uses (Ladybird's): a header bar with a location entry
 * and its completions, tabs, a banner, toasts, a menu, an alert dialog, the
 * file and colour dialogs, and a view that shows a texture it paints, with
 * key, focus, click, motion and scroll controllers. Each thing that happens
 * is a line on standard output.
 * SPDX-License-Identifier: MIT
 */
#include <adwaita.h>
#include <stdarg.h>
#include <stdio.h>

static void say (const char *format, ...) G_GNUC_PRINTF (1, 2);

static void
say (const char *format, ...)
{
  va_list arguments;

  va_start (arguments, format);
  vprintf (format, arguments);
  va_end (arguments);
  putchar ('\n');
  fflush (stdout);
}

/* The view: a texture the program paints, as a browser paints its page. */

#define CHECK_TYPE_VIEW (check_view_get_type ())
G_DECLARE_FINAL_TYPE (CheckView, check_view, CHECK, VIEW, GtkWidget)

struct _CheckView
{
  GtkWidget parent_instance;
  GdkTexture *texture;
  guint32 *pixels;
  int width, height;
  guint keys, motions;
  double scrolled;
};

G_DEFINE_FINAL_TYPE (CheckView, check_view, GTK_TYPE_WIDGET)

#define BACKGROUND 0xff202830

/* The pixels of a rectangle change, and the texture with them: a new one made of the old and the change. */
static void
paint (CheckView *self, int x, int y, int width, int height, guint32 colour)
{
  GdkMemoryTextureBuilder *builder;
  cairo_region_t *region;
  GBytes *bytes;
  int row, column;

  if (self->pixels == NULL)
    return;
  x = CLAMP (x, 0, self->width);
  y = CLAMP (y, 0, self->height);
  width = MIN (width, self->width - x);
  height = MIN (height, self->height - y);
  if (width <= 0 || height <= 0)
    return;
  for (row = y; row < y + height; row++)
    for (column = x; column < x + width; column++)
      self->pixels[(gsize) row * self->width + column] = colour;
  bytes = g_bytes_new (self->pixels, (gsize) self->width * self->height * 4);
  builder = gdk_memory_texture_builder_new ();
  gdk_memory_texture_builder_set_bytes (builder, bytes);
  gdk_memory_texture_builder_set_width (builder, self->width);
  gdk_memory_texture_builder_set_height (builder, self->height);
  gdk_memory_texture_builder_set_stride (builder, (gsize) self->width * 4);
  gdk_memory_texture_builder_set_format (builder, GDK_MEMORY_B8G8R8A8_PREMULTIPLIED);
  if (self->texture && !(x == 0 && y == 0 && width == self->width && height == self->height))
    {
      region = cairo_region_create_rectangle (&(cairo_rectangle_int_t) { x, y, width, height });
      gdk_memory_texture_builder_set_update_texture (builder, self->texture);
      gdk_memory_texture_builder_set_update_region (builder, region);
      cairo_region_destroy (region);
    }
  g_set_object (&self->texture, gdk_memory_texture_builder_build (builder));
  g_object_unref (self->texture);
  g_object_unref (builder);
  g_bytes_unref (bytes);
  gtk_widget_queue_draw (GTK_WIDGET (self));
}

static void
check_view_size_allocate (GtkWidget *widget, int width, int height, int baseline)
{
  CheckView *self = CHECK_VIEW (widget);

  if (width == self->width && height == self->height)
    return;
  g_free (self->pixels);
  self->width = MAX (width, 1);
  self->height = MAX (height, 1);
  self->pixels = g_new (guint32, (gsize) self->width * self->height);
  g_clear_object (&self->texture);
  paint (self, 0, 0, self->width, self->height, BACKGROUND);
}

static void
check_view_snapshot (GtkWidget *widget, GtkSnapshot *snapshot)
{
  CheckView *self = CHECK_VIEW (widget);

  if (self->texture)
    gtk_snapshot_append_texture (snapshot, self->texture, &GRAPHENE_RECT_INIT (0, 0, self->width, self->height));
}

static void
check_view_finalize (GObject *object)
{
  CheckView *self = CHECK_VIEW (object);

  g_clear_object (&self->texture);
  g_free (self->pixels);
  G_OBJECT_CLASS (check_view_parent_class)->finalize (object);
}

static void
check_view_class_init (CheckViewClass *class)
{
  G_OBJECT_CLASS (class)->finalize = check_view_finalize;
  GTK_WIDGET_CLASS (class)->size_allocate = check_view_size_allocate;
  GTK_WIDGET_CLASS (class)->snapshot = check_view_snapshot;
}

/* Each key is a mark along the top; Ctrl and Alt chords are the window's. */
static gboolean
key_pressed (GtkEventControllerKey *controller, guint keyval, guint keycode, GdkModifierType state, CheckView *self)
{
  if (state & (GDK_CONTROL_MASK | GDK_ALT_MASK))
    return FALSE;
  say ("key %s", gdk_keyval_name (keyval));
  paint (self, 8 + (self->keys % 64) * 12, 8, 8, 16, 0xffe0c040);
  self->keys++;
  return TRUE;
}

static void
focus_enter (GtkEventControllerFocus *controller, CheckView *self)
{
  say ("focus in");
}

static void
focus_leave (GtkEventControllerFocus *controller, CheckView *self)
{
  say ("focus out");
}

static void
pressed (GtkGestureClick *gesture, int count, double x, double y, CheckView *self)
{
  say ("press %u %.0f %.0f", gtk_gesture_single_get_current_button (GTK_GESTURE_SINGLE (gesture)), x, y);
  gtk_widget_grab_focus (GTK_WIDGET (self));
  paint (self, (int) x - 10, (int) y - 10, 20, 20, 0xff40c0e0);
}

static void
released (GtkGestureClick *gesture, int count, double x, double y, CheckView *self)
{
  say ("release %u", gtk_gesture_single_get_current_button (GTK_GESTURE_SINGLE (gesture)));
}

/* The pointer leaves a trail. */
static void
motion (GtkEventControllerMotion *controller, double x, double y, CheckView *self)
{
  if (self->motions++ == 0)
    say ("motion %.0f %.0f", x, y);
  paint (self, (int) x - 1, (int) y - 1, 3, 3, 0xff80e080);
}

static void
enter (GtkEventControllerMotion *controller, double x, double y, CheckView *self)
{
  self->motions = 0;
  say ("enter");
}

static void
leave (GtkEventControllerMotion *controller, CheckView *self)
{
  say ("leave");
}

static gboolean
scrolled (GtkEventControllerScroll *controller, double dx, double dy, CheckView *self)
{
  GdkScrollUnit unit = gtk_event_controller_scroll_get_unit (controller);

  /* Each step marks the right edge further down, as a page scrolls, and wraps. */
  say ("scroll %.2f %s", dy, unit == GDK_SCROLL_UNIT_WHEEL ? "wheel" : "surface");
  self->scrolled += dy;
  paint (self, self->width - 24, ((int) (self->scrolled * 20) % self->height + self->height) % self->height, 16, 16,
         0xffe06080);
  return TRUE;
}

static void
check_view_init (CheckView *self)
{
  GtkEventController *controller;
  GtkGesture *click;

  gtk_widget_set_focusable (GTK_WIDGET (self), TRUE);
  gtk_widget_set_hexpand (GTK_WIDGET (self), TRUE);
  gtk_widget_set_vexpand (GTK_WIDGET (self), TRUE);
  gtk_widget_set_cursor_from_name (GTK_WIDGET (self), "crosshair");

  controller = gtk_event_controller_key_new ();
  g_signal_connect (controller, "key-pressed", G_CALLBACK (key_pressed), self);
  gtk_widget_add_controller (GTK_WIDGET (self), controller);
  controller = gtk_event_controller_focus_new ();
  g_signal_connect (controller, "enter", G_CALLBACK (focus_enter), self);
  g_signal_connect (controller, "leave", G_CALLBACK (focus_leave), self);
  gtk_widget_add_controller (GTK_WIDGET (self), controller);
  click = gtk_gesture_click_new ();
  gtk_gesture_single_set_button (GTK_GESTURE_SINGLE (click), 0);
  g_signal_connect (click, "pressed", G_CALLBACK (pressed), self);
  g_signal_connect (click, "released", G_CALLBACK (released), self);
  gtk_widget_add_controller (GTK_WIDGET (self), GTK_EVENT_CONTROLLER (click));
  controller = gtk_event_controller_motion_new ();
  g_signal_connect (controller, "motion", G_CALLBACK (motion), self);
  g_signal_connect (controller, "enter", G_CALLBACK (enter), self);
  g_signal_connect (controller, "leave", G_CALLBACK (leave), self);
  gtk_widget_add_controller (GTK_WIDGET (self), controller);
  controller = gtk_event_controller_scroll_new (GTK_EVENT_CONTROLLER_SCROLL_VERTICAL);
  g_signal_connect (controller, "scroll", G_CALLBACK (scrolled), self);
  gtk_widget_add_controller (GTK_WIDGET (self), controller);
}

/* The window. */

typedef struct
{
  GtkWindow *window;
  AdwTabView *tabs;
  AdwToastOverlay *toasts;
  GtkEntry *entry;
  GtkPopover *completions;
  GtkListBox *list;
  guint opened;
  gboolean completing;
} Check;

static void
new_tab (Check *check)
{
  char *title = g_strdup_printf ("Tab %u", ++check->opened);
  AdwTabPage *page = adw_tab_view_append (check->tabs, g_object_new (CHECK_TYPE_VIEW, NULL));

  adw_tab_page_set_title (page, title);
  adw_tab_view_set_selected_page (check->tabs, page);
  say ("tab %s", title);
  g_free (title);
}

static void
new_tab_activated (GSimpleAction *action, GVariant *parameter, gpointer data)
{
  new_tab (data);
}

static void
alert_response (AdwAlertDialog *dialog, const char *response, Check *check)
{
  say ("dialog %s", response);
}

static void
dialog_activated (GSimpleAction *action, GVariant *parameter, gpointer data)
{
  Check *check = data;
  AdwDialog *dialog = adw_alert_dialog_new ("Check", "A dialog in the window, as a browser asks.");

  adw_alert_dialog_add_responses (ADW_ALERT_DIALOG (dialog), "cancel", "_Cancel", "ok", "_OK", NULL);
  adw_alert_dialog_set_response_appearance (ADW_ALERT_DIALOG (dialog), "ok", ADW_RESPONSE_SUGGESTED);
  adw_alert_dialog_set_default_response (ADW_ALERT_DIALOG (dialog), "ok");
  adw_alert_dialog_set_close_response (ADW_ALERT_DIALOG (dialog), "cancel");
  g_signal_connect (dialog, "response", G_CALLBACK (alert_response), check);
  adw_dialog_present (dialog, GTK_WIDGET (check->window));
  say ("dialog shown");
}

static void
file_chosen (GObject *source, GAsyncResult *result, gpointer data)
{
  GFile *file = gtk_file_dialog_open_finish (GTK_FILE_DIALOG (source), result, NULL);
  char *path = file ? g_file_get_path (file) : NULL;

  say ("file %s", path ? path : "none");
  g_free (path);
  g_clear_object (&file);
}

static void
open_activated (GSimpleAction *action, GVariant *parameter, gpointer data)
{
  Check *check = data;
  GtkFileDialog *dialog = gtk_file_dialog_new ();

  gtk_file_dialog_set_title (dialog, "Open a file");
  gtk_file_dialog_open (dialog, check->window, NULL, file_chosen, NULL);
  g_object_unref (dialog);
  say ("file dialog shown");
}

static void
colour_chosen (GObject *source, GAsyncResult *result, gpointer data)
{
  GdkRGBA *colour = gtk_color_dialog_choose_rgba_finish (GTK_COLOR_DIALOG (source), result, NULL);
  char *text = colour ? gdk_rgba_to_string (colour) : NULL;

  say ("colour %s", text ? text : "none");
  g_free (text);
  if (colour)
    gdk_rgba_free (colour);
}

static void
colour_activated (GSimpleAction *action, GVariant *parameter, gpointer data)
{
  Check *check = data;
  GtkColorDialog *dialog = gtk_color_dialog_new ();

  gtk_color_dialog_choose_rgba (dialog, check->window, NULL, NULL, colour_chosen, NULL);
  g_object_unref (dialog);
  say ("colour dialog shown");
}

/* Ladybird's F11 and its menu's item: the window fullscreen, or back. A user's F11 is the
 * browser's own before the page's; the menu's item reaches the program. */
static void
fullscreen_activated (GSimpleAction *action, GVariant *parameter, gpointer data)
{
  Check *check = data;

  if (gtk_window_is_fullscreen (check->window))
    gtk_window_unfullscreen (check->window);
  else
    gtk_window_fullscreen (check->window);
}

static void
fullscreened (GtkWindow *window, GParamSpec *pspec, gpointer data)
{
  say ("fullscreen %d", gtk_window_is_fullscreen (window));
}

static void
quit_activated (GSimpleAction *action, GVariant *parameter, gpointer data)
{
  say ("quit");
  g_application_quit (G_APPLICATION (data));
}

/* The location entry: its completions are a list under it, and Enter goes there. */
static void
entry_changed (GtkEditable *editable, Check *check)
{
  const char *text = gtk_editable_get_text (editable);
  GtkWidget *row;
  int i;

  while ((row = GTK_WIDGET (gtk_list_box_get_row_at_index (check->list, 0))) != NULL)
    gtk_list_box_remove (check->list, row);
  if (*text == 0 || check->completing)
    {
      gtk_popover_popdown (check->completions);
      return;
    }
  for (i = 1; i <= 3; i++)
    {
      char *suggestion = g_strdup_printf ("%s/%d", text, i);
      GtkWidget *label = gtk_label_new (suggestion);
      gtk_label_set_xalign (GTK_LABEL (label), 0);
      gtk_list_box_append (check->list, label);
      g_free (suggestion);
    }
  gtk_popover_popup (check->completions);
}

static void
completion_activated (GtkListBox *list, GtkListBoxRow *row, Check *check)
{
  char *text = g_strdup (gtk_label_get_text (GTK_LABEL (gtk_list_box_row_get_child (row))));

  say ("completion %s", text);
  check->completing = TRUE;
  gtk_editable_set_text (GTK_EDITABLE (check->entry), text);
  check->completing = FALSE;
  gtk_popover_popdown (check->completions);
  g_free (text);
}

static void
entry_activated (GtkEntry *entry, Check *check)
{
  const char *text = gtk_editable_get_text (GTK_EDITABLE (entry));
  char *message = g_strdup_printf ("Going to %s", text);

  say ("entry %s", text);
  gtk_popover_popdown (check->completions);
  adw_toast_overlay_add_toast (check->toasts, adw_toast_new (message));
  adw_tab_page_set_title (adw_tab_view_get_selected_page (check->tabs), text);
  g_free (message);
}

static void
entry_destroyed (GtkWidget *entry, Check *check)
{
  gtk_widget_unparent (GTK_WIDGET (check->completions));
}

static void
hide_banner (AdwBanner *banner, gpointer data)
{
  adw_banner_set_revealed (banner, FALSE);
  say ("banner hidden");
}

static void
mapped (GtkWidget *window, gpointer data)
{
  say ("mapped %s %s", G_OBJECT_TYPE_NAME (gtk_widget_get_display (window)),
       G_OBJECT_TYPE_NAME (gtk_native_get_renderer (GTK_NATIVE (window))));
}

static void
activate (GApplication *application, Check *check)
{
  static const GActionEntry window_actions[] = {
    { "new-tab", new_tab_activated }, { "dialog", dialog_activated },
    { "open", open_activated }, { "colour", colour_activated }, { "fullscreen", fullscreen_activated },
  };
  static const GActionEntry application_actions[] = { { "quit", quit_activated } };
  AdwToolbarView *toolbar = ADW_TOOLBAR_VIEW (adw_toolbar_view_new ());
  AdwHeaderBar *header = ADW_HEADER_BAR (adw_header_bar_new ());
  GtkWidget *back = gtk_button_new_from_icon_name ("go-previous-symbolic");
  GtkWidget *menu = gtk_menu_button_new ();
  GtkWidget *banner = adw_banner_new ("A GTK 4 window");
  GMenu *model = g_menu_new ();
  char *title;

  if (check->window)
    {
      gtk_window_present (check->window);
      return;
    }
  check->window = GTK_WINDOW (adw_application_window_new (GTK_APPLICATION (application)));
  gtk_window_set_title (check->window, "gtk4-check");
  gtk_window_set_default_size (check->window, 1024, 768);
  g_action_map_add_action_entries (G_ACTION_MAP (check->window), window_actions, G_N_ELEMENTS (window_actions), check);
  g_action_map_add_action_entries (G_ACTION_MAP (application), application_actions,
                                   G_N_ELEMENTS (application_actions), application);
  /* Ladybird's keys for these. A browser takes Ctrl+T, F11 and (Firefox) Ctrl+Q before the
   * page, so a user on the page reaches them by the menu. */
  gtk_application_set_accels_for_action (GTK_APPLICATION (application), "app.quit", (const char *[]) { "<Control>q", NULL });
  gtk_application_set_accels_for_action (GTK_APPLICATION (application), "win.new-tab", (const char *[]) { "<Control>t", NULL });
  gtk_application_set_accels_for_action (GTK_APPLICATION (application), "win.fullscreen", (const char *[]) { "F11", NULL });
  g_signal_connect (check->window, "notify::fullscreened", G_CALLBACK (fullscreened), NULL);

  gtk_widget_set_tooltip_text (back, "Back (Alt+Left)");
  adw_header_bar_pack_start (header, back);
  check->entry = GTK_ENTRY (gtk_entry_new ());
  gtk_entry_set_placeholder_text (check->entry, "Search or enter an address");
  gtk_widget_set_hexpand (GTK_WIDGET (check->entry), TRUE);
  adw_header_bar_set_title_widget (header, GTK_WIDGET (check->entry));
  g_menu_append (model, "New Tab", "win.new-tab");
  g_menu_append (model, "Show a Dialog", "win.dialog");
  g_menu_append (model, "Open a File", "win.open");
  g_menu_append (model, "Choose a Colour", "win.colour");
  g_menu_append (model, "Fullscreen", "win.fullscreen");
  g_menu_append (model, "Quit", "app.quit");
  gtk_menu_button_set_icon_name (GTK_MENU_BUTTON (menu), "open-menu-symbolic");
  gtk_menu_button_set_menu_model (GTK_MENU_BUTTON (menu), G_MENU_MODEL (model));
  adw_header_bar_pack_end (header, menu);
  adw_toolbar_view_add_top_bar (toolbar, GTK_WIDGET (header));

  check->tabs = ADW_TAB_VIEW (adw_tab_view_new ());
  {
    AdwTabBar *bar = ADW_TAB_BAR (adw_tab_bar_new ());
    adw_tab_bar_set_view (bar, check->tabs);
    adw_tab_bar_set_autohide (bar, FALSE);
    adw_toolbar_view_add_top_bar (toolbar, GTK_WIDGET (bar));
  }
  title = g_strdup_printf ("Running on %s", G_OBJECT_TYPE_NAME (gtk_widget_get_display (GTK_WIDGET (check->window))));
  adw_banner_set_title (ADW_BANNER (banner), title);
  adw_banner_set_button_label (ADW_BANNER (banner), "Hide");
  adw_banner_set_revealed (ADW_BANNER (banner), TRUE);
  g_signal_connect (banner, "button-clicked", G_CALLBACK (hide_banner), NULL);
  adw_toolbar_view_add_top_bar (toolbar, banner);
  g_free (title);
  check->toasts = ADW_TOAST_OVERLAY (adw_toast_overlay_new ());
  adw_toast_overlay_set_child (check->toasts, GTK_WIDGET (check->tabs));
  adw_toolbar_view_set_content (toolbar, GTK_WIDGET (check->toasts));
  adw_application_window_set_content (ADW_APPLICATION_WINDOW (check->window), GTK_WIDGET (toolbar));

  check->list = GTK_LIST_BOX (gtk_list_box_new ());
  gtk_list_box_set_activate_on_single_click (check->list, TRUE);
  g_signal_connect (check->list, "row-activated", G_CALLBACK (completion_activated), check);
  check->completions = GTK_POPOVER (gtk_popover_new ());
  gtk_popover_set_has_arrow (check->completions, FALSE);
  gtk_popover_set_autohide (check->completions, FALSE);
  gtk_popover_set_child (check->completions, GTK_WIDGET (check->list));
  gtk_widget_set_parent (GTK_WIDGET (check->completions), GTK_WIDGET (check->entry));
  g_signal_connect (check->entry, "changed", G_CALLBACK (entry_changed), check);
  g_signal_connect (check->entry, "activate", G_CALLBACK (entry_activated), check);
  g_signal_connect (check->entry, "destroy", G_CALLBACK (entry_destroyed), check);

  new_tab (check);
  g_signal_connect (check->window, "map", G_CALLBACK (mapped), NULL);
  gtk_window_present (check->window);
}

int
main (int argc, char **argv)
{
  static Check check;
  AdwApplication *application;
  int status;

  adw_init ();
  application = adw_application_new ("org.dolly.Gtk4Check", G_APPLICATION_DEFAULT_FLAGS);
  g_signal_connect (application, "activate", G_CALLBACK (activate), &check);
  status = g_application_run (G_APPLICATION (application), argc, argv);
  g_object_unref (application);
  return status;
}
