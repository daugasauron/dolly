/* What the Mojo terminal cannot say in Mojo on every target: C's `environ` for the shell, the
 * variadic ioctl and fcntl, and libghostty-vt's structs that go by value (a string, a point, a
 * position, a scroll, a paste's reader). */
#include <fcntl.h>
#include <ghostty/vt.h>
#include <pty.h>
#include <spawn.h>
#include <stdlib.h>
#include <sys/ioctl.h>
#include <unistd.h>

extern char **environ;

/* A shell ($SHELL, or Slop) on a new pty of ROWS by COLUMNS, as TERM=xterm-256color: the pty's
 * master, the shell's pid in *SHELL; -1 when either cannot be made. */
int terminal_shell(int rows, int columns, pid_t *shell) {
  struct winsize size = {(unsigned short)rows, (unsigned short)columns, 0, 0};
  int master, slave;
  if (openpty(&master, &slave, NULL, NULL, &size) != 0) return -1;
  fcntl(master, F_SETFD, FD_CLOEXEC);
  fcntl(slave, F_SETFD, FD_CLOEXEC);
  setenv("TERM", "xterm-256color", 1);
  posix_spawn_file_actions_t actions;
  posix_spawn_file_actions_init(&actions);
  for (int descriptor = 0; descriptor <= 2; descriptor++) posix_spawn_file_actions_adddup2(&actions, slave, descriptor);
  char *path = getenv("SHELL") ? getenv("SHELL") : "/bin/slop", *arguments[] = {path, NULL};
  const int failed = posix_spawnp(shell, path, &actions, NULL, arguments, environ);
  posix_spawn_file_actions_destroy(&actions);
  close(slave);
  if (failed) {
    close(master);
    return -1;
  }
  return master;
}

/* The pty's size, in cells and pixels: the shell is told by SIGWINCH. */
void terminal_resize(int master, int rows, int columns, int width, int height) {
  struct winsize size = {(unsigned short)rows, (unsigned short)columns, (unsigned short)width, (unsigned short)height};
  ioctl(master, TIOCSWINSZ, &size);
}

void terminal_key_text(GhosttyKeyEvent event, const uint8_t *text, size_t length) {
  ghostty_key_event_set_utf8(event, (GhosttyString){.ptr = text, .len = length});
}

/* The viewport moved ROWS rows, toward older output where negative; to the active screen with
 * BOTTOM. */
void terminal_scroll(GhosttyTerminal terminal, int bottom, intptr_t rows) {
  GhosttyTerminalScrollViewport viewport = {.tag = GHOSTTY_TERMINAL_SCROLL_VIEWPORT_DELTA, .value = {.delta = rows}};
  if (bottom) viewport.tag = GHOSTTY_TERMINAL_SCROLL_VIEWPORT_BOTTOM;
  ghostty_terminal_scroll_viewport(terminal, viewport);
}

/* The viewport's cell at COLUMN, ROW, into *REF; nonzero where there is none. */
int terminal_grid_ref(GhosttyTerminal terminal, uint16_t column, uint32_t row, GhosttyGridRef *ref) {
  const GhosttyPoint point = {.tag = GHOSTTY_POINT_TAG_VIEWPORT, .value = {.coordinate = {.x = column, .y = row}}};
  return ghostty_terminal_grid_ref(terminal, point, ref);
}

void terminal_mouse_position(GhosttyMouseEvent event, float x, float y) {
  ghostty_mouse_event_set_position(event, (GhosttyMousePosition){.x = x, .y = y});
}

typedef struct {
  const uint8_t *bytes;
  size_t length;
} paste_source;

static bool read_paste(void *userdata, GhosttyString mime, GhosttyWriter writer) {
  (void)mime;
  const paste_source *source = userdata;
  return source->length == 0 || writer.write(writer.userdata, source->bytes, source->length);
}

/* A user's paste of LENGTH bytes of text, as the program's modes ask for it (bracketed or not),
 * to the pty through the terminal's write callback; nonzero where it failed. */
int terminal_paste(GhosttyTerminal terminal, const uint8_t *bytes, size_t length) {
  static const uint8_t mime_bytes[] = "text/plain";
  const GhosttyString mime = {.ptr = mime_bytes, .len = sizeof(mime_bytes) - 1};
  const paste_source source = {.bytes = bytes, .length = length};
  const GhosttyPaste paste = {
      .size = sizeof(GhosttyPaste),
      .location = GHOSTTY_CLIPBOARD_LOCATION_STANDARD,
      .source = GHOSTTY_PASTE_SOURCE_CLIPBOARD,
      .mimes = &mime,
      .mimes_len = 1,
      .reader = {.read = read_paste, .userdata = (void *)&source},
      .allow_unsafe = true,  // The user pasted it.
  };
  return ghostty_terminal_paste(terminal, &paste, NULL);
}
