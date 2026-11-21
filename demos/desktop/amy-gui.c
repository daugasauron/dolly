// amy-gui: a window over the amy command. It lists the site's packages by
// running `amy list`, installs and removes one with `amy install NAME` and
// `amy remove NAME`, and starts the applications an installed package brought:
// the desktop entries among the files `/etc/dolly/files/NAME` records. It
// keeps no state of its own; what it shows is what amy prints.
#include <gtk/gtk.h>
#include <glib-unix.h>
#include <spawn.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

typedef void (*Finished)(int status, const char *output);

static GtkWidget *list, *search, *installed_only, *status_line, *spinner;
static GString *output;
static pid_t running;
static Finished finished;

static void refresh(void);

// A program of an argument vector, apart from this one; its output is not read.
static void start(char **arguments) {
  pid_t pid;
  if (posix_spawnp(&pid, arguments[0], NULL, NULL, arguments, environ) != 0) {
    char *failure = g_strdup_printf("cannot start %s", arguments[0]);
    gtk_label_set_text(GTK_LABEL(status_line), failure);
    g_free(failure);
  }
}

static void show_last_line(void) {
  const char *end = output->str + output->len;
  while (end > output->str && end[-1] == '\n') end--;
  const char *line = end;
  while (line > output->str && line[-1] != '\n') line--;
  char *text = g_strndup(line, (gsize)(end - line));
  gtk_label_set_text(GTK_LABEL(status_line), text);
  g_free(text);
}

static gboolean read_output(gint fd, GIOCondition condition, gpointer data) {
  (void)condition;
  (void)data;
  char bytes[4096];
  const ssize_t count = read(fd, bytes, sizeof(bytes));
  if (count > 0) {
    g_string_append_len(output, bytes, count);
    show_last_line();
    return G_SOURCE_CONTINUE;
  }
  close(fd);
  int status = -1;
  waitpid(running, &status, 0);
  running = 0;
  gtk_spinner_stop(GTK_SPINNER(spinner));
  gtk_widget_set_sensitive(list, TRUE);
  finished(WIFEXITED(status) ? WEXITSTATUS(status) : -1, output->str);
  return G_SOURCE_REMOVE;
}

// Runs amy with these arguments, one run at a time; its output, both streams,
// is shown as it comes and handed to `then` with its exit status.
static void amy(const char *first, const char *second, Finished then) {
  if (running != 0) return;
  int fds[2];
  if (pipe(fds) != 0) return;
  char *arguments[] = {"amy", (char *)first, (char *)second, NULL};
  posix_spawn_file_actions_t actions;
  posix_spawn_file_actions_init(&actions);
  posix_spawn_file_actions_adddup2(&actions, fds[1], 1);
  posix_spawn_file_actions_adddup2(&actions, fds[1], 2);
  posix_spawn_file_actions_addclose(&actions, fds[0]);
  posix_spawn_file_actions_addclose(&actions, fds[1]);
  const int failed = posix_spawnp(&running, "amy", &actions, NULL, arguments, environ);
  posix_spawn_file_actions_destroy(&actions);
  close(fds[1]);
  if (failed != 0) {
    running = 0;
    close(fds[0]);
    gtk_label_set_text(GTK_LABEL(status_line), "cannot start amy");
    return;
  }
  g_string_truncate(output, 0);
  finished = then;
  gtk_spinner_start(GTK_SPINNER(spinner));
  gtk_widget_set_sensitive(list, FALSE);
  char *command = g_strjoin(" ", "amy", first, second, NULL);
  gtk_label_set_text(GTK_LABEL(status_line), command);
  g_free(command);
  g_unix_fd_add(fds[0], G_IO_IN | G_IO_HUP, read_output, NULL);
}

static void changed(int status, const char *text) {
  (void)text;
  // amy's last line stays in the status line; the list says the rest.
  if (status == 0) refresh();
}

static void install_clicked(GtkButton *button, gpointer name) {
  (void)button;
  amy("install", name, changed);
}

static void remove_clicked(GtkButton *button, gpointer name) {
  (void)button;
  amy("remove", name, changed);
}

// A desktop entry's Exec line without its field codes (%f, %U and the rest).
static void open_clicked(GtkButton *button, gpointer exec) {
  (void)button;
  char **arguments = NULL;
  if (!g_shell_parse_argv(exec, NULL, &arguments, NULL)) return;
  int kept = 0;
  for (int index = 0; arguments[index] != NULL; index++) {
    if (arguments[index][0] == '%' && arguments[index][1] != '%') g_free(arguments[index]);
    else arguments[kept++] = arguments[index];
  }
  arguments[kept] = NULL;
  if (kept > 0) start(arguments);
  g_strfreev(arguments);
}

// A button for each application among an installed package's files.
static void add_applications(GtkWidget *box, const char *package) {
  char *record = g_strdup_printf("/etc/dolly/files/%s", package), *text = NULL;
  if (g_file_get_contents(record, &text, NULL, NULL)) {
    char **lines = g_strsplit(text, "\n", -1);
    for (char **line = lines; *line != NULL; line++) {
      const char *path = strchr(*line, ' ');
      if (path == NULL || !g_str_has_prefix(++path, "/usr/share/applications/") || !g_str_has_suffix(path, ".desktop")) continue;
      GKeyFile *entry = g_key_file_new();
      char *name = NULL, *exec = NULL, *icon = NULL;
      if (g_key_file_load_from_file(entry, path, G_KEY_FILE_NONE, NULL) &&
          (name = g_key_file_get_locale_string(entry, "Desktop Entry", "Name", NULL, NULL)) != NULL &&
          (exec = g_key_file_get_string(entry, "Desktop Entry", "Exec", NULL)) != NULL) {
        GtkWidget *content = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
        if ((icon = g_key_file_get_string(entry, "Desktop Entry", "Icon", NULL)) != NULL) {
          gtk_box_append(GTK_BOX(content), g_path_is_absolute(icon) ? gtk_image_new_from_file(icon) : gtk_image_new_from_icon_name(icon));
        }
        char *label = g_strdup_printf("Open %s", name);
        gtk_box_append(GTK_BOX(content), gtk_label_new(label));
        g_free(label);
        GtkWidget *button = gtk_button_new();
        gtk_button_set_child(GTK_BUTTON(button), content);
        g_signal_connect_data(button, "clicked", G_CALLBACK(open_clicked), g_strdup(exec), (GClosureNotify)(void (*)(void))g_free, 0);
        gtk_box_append(GTK_BOX(box), button);
      }
      g_free(name);
      g_free(exec);
      g_free(icon);
      g_key_file_free(entry);
    }
    g_strfreev(lines);
  }
  g_free(text);
  g_free(record);
}

// One line of `amy list`: NAME, installed or -, and the description.
static void add_package(char *line) {
  char *state = strchr(line, ' ');
  if (state == NULL) return;
  *state++ = '\0';
  state = g_strchug(state);
  char *description = strchr(state, ' ');
  if (description == NULL) return;
  *description++ = '\0';
  const gboolean installed = strcmp(state, "installed") == 0;

  GtkWidget *name = gtk_label_new(line);
  gtk_label_set_xalign(GTK_LABEL(name), 0);
  gtk_widget_add_css_class(name, "heading");
  GtkWidget *about = gtk_label_new(g_strchug(description));
  gtk_label_set_xalign(GTK_LABEL(about), 0);
  gtk_label_set_wrap(GTK_LABEL(about), TRUE);
  gtk_widget_add_css_class(about, "dim-label");
  GtkWidget *text = gtk_box_new(GTK_ORIENTATION_VERTICAL, 2);
  gtk_widget_set_hexpand(text, TRUE);
  gtk_box_append(GTK_BOX(text), name);
  gtk_box_append(GTK_BOX(text), about);

  GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
  gtk_box_append(GTK_BOX(row), text);
  if (installed) add_applications(row, line);
  GtkWidget *action = gtk_button_new_with_label(installed ? "Remove" : "Install");
  gtk_widget_set_valign(action, GTK_ALIGN_CENTER);
  gtk_widget_add_css_class(action, installed ? "destructive-action" : "suggested-action");
  g_signal_connect_data(action, "clicked", G_CALLBACK(installed ? remove_clicked : install_clicked), g_strdup(line),
                        (GClosureNotify)(void (*)(void))g_free, 0);
  gtk_box_append(GTK_BOX(row), action);

  char *words = g_strconcat(line, " ", description, NULL);
  g_object_set_data_full(G_OBJECT(row), "words", g_utf8_strdown(words, -1), g_free);
  g_free(words);
  g_object_set_data(G_OBJECT(row), "installed", GINT_TO_POINTER(installed));
  gtk_list_box_append(GTK_LIST_BOX(list), row);
}

static void listed(int status, const char *text) {
  if (status != 0) return;
  gtk_list_box_remove_all(GTK_LIST_BOX(list));
  char **lines = g_strsplit(text, "\n", -1);
  guint count = 0, installed = 0;
  for (char **line = lines; *line != NULL; line++) {
    if (**line == '\0') continue;
    count++;
    installed += strstr(*line, " installed ") != NULL;
    add_package(*line);
  }
  g_strfreev(lines);
  char *summary = g_strdup_printf("%u packages, %u installed", count, installed);
  gtk_label_set_text(GTK_LABEL(status_line), summary);
  g_free(summary);
}

static void refresh(void) { amy("list", NULL, listed); }

static gboolean shown(GtkListBoxRow *row, gpointer data) {
  (void)data;
  GObject *package = G_OBJECT(gtk_list_box_row_get_child(row));
  if (gtk_toggle_button_get_active(GTK_TOGGLE_BUTTON(installed_only)) && !g_object_get_data(package, "installed")) return FALSE;
  char *wanted = g_utf8_strdown(gtk_editable_get_text(GTK_EDITABLE(search)), -1);
  const gboolean found = strstr(g_object_get_data(package, "words"), wanted) != NULL;
  g_free(wanted);
  return found;
}

static void filter_changed(GtkWidget *widget, gpointer data) {
  (void)widget;
  (void)data;
  gtk_list_box_invalidate_filter(GTK_LIST_BOX(list));
}

int main(void) {
  // The window's class, by which a window manager knows it; GTK reads no argv here.
  g_set_prgname("amy-gui");
  gtk_init();
  output = g_string_new(NULL);
  GMainLoop *loop = g_main_loop_new(NULL, FALSE);

  GtkWidget *window = gtk_window_new();
  gtk_window_set_title(GTK_WINDOW(window), "Packages");
  gtk_window_set_default_size(GTK_WINDOW(window), 860, 600);
  g_signal_connect_swapped(window, "destroy", G_CALLBACK(g_main_loop_quit), loop);

  search = gtk_search_entry_new();
  g_signal_connect(search, "search-changed", G_CALLBACK(filter_changed), NULL);
  installed_only = gtk_toggle_button_new_with_label("Installed");
  g_signal_connect(installed_only, "toggled", G_CALLBACK(filter_changed), NULL);
  gtk_widget_set_hexpand(search, TRUE);
  GtkWidget *bar = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
  gtk_widget_set_margin_start(bar, 12);
  gtk_widget_set_margin_end(bar, 12);
  gtk_widget_set_margin_top(bar, 8);
  gtk_widget_set_margin_bottom(bar, 8);
  gtk_box_append(GTK_BOX(bar), search);
  gtk_box_append(GTK_BOX(bar), installed_only);

  list = gtk_list_box_new();
  gtk_list_box_set_selection_mode(GTK_LIST_BOX(list), GTK_SELECTION_NONE);
  gtk_list_box_set_filter_func(GTK_LIST_BOX(list), shown, NULL, NULL);
  gtk_widget_add_css_class(list, "rich-list");
  GtkWidget *scrolled = gtk_scrolled_window_new();
  gtk_scrolled_window_set_child(GTK_SCROLLED_WINDOW(scrolled), list);
  gtk_widget_set_vexpand(scrolled, TRUE);

  status_line = gtk_label_new("");
  gtk_label_set_xalign(GTK_LABEL(status_line), 0);
  gtk_label_set_ellipsize(GTK_LABEL(status_line), PANGO_ELLIPSIZE_END);
  gtk_widget_set_hexpand(status_line, TRUE);
  spinner = gtk_spinner_new();
  GtkWidget *status = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
  gtk_widget_set_margin_start(status, 12);
  gtk_widget_set_margin_end(status, 12);
  gtk_widget_set_margin_top(status, 6);
  gtk_widget_set_margin_bottom(status, 6);
  gtk_box_append(GTK_BOX(status), status_line);
  gtk_box_append(GTK_BOX(status), spinner);

  GtkWidget *content = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
  gtk_box_append(GTK_BOX(content), bar);
  gtk_box_append(GTK_BOX(content), scrolled);
  gtk_box_append(GTK_BOX(content), gtk_separator_new(GTK_ORIENTATION_HORIZONTAL));
  gtk_box_append(GTK_BOX(content), status);
  gtk_window_set_child(GTK_WINDOW(window), content);

  gtk_window_present(GTK_WINDOW(window));
  refresh();
  g_main_loop_run(loop);
  return 0;
}
