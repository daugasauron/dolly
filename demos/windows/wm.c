/* wm: a desktop's window manager over /dev/win (kernel/windows.c). It places each window, frames it
 * with a title bar, composes the windows on gpu@0 (compose.c) and routes input@0's records to them:
 * keys to the focused window, the pointer to the window under it, in the window's own pixels. A
 * press focuses and raises a window; its title bar drags it; the bar's boxes minimize and close
 * it; the taskbar at the bottom lists the windows. Usage: wm COMMAND...: runs each command, and
 * ends when they have all ended. */
#include <dolly/display.h>
#include <dolly/input.h>
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

#include "compose.h"
#include "text.h"
#include "win.h"

extern char **environ;

enum { TITLE = 22, BORDER = 2, BAR = 28, BUTTON = 160, BOX = 14 };
/* The terminal's colours (docs/display.md): its background, its accent, bright black, its text;
 * and as the words of RGBA pixels. */
static const float desktop[4] = {0x1c / 255.f, 0x1c / 255.f, 0x1c / 255.f, 1}, bar[4] = {0x26 / 255.f, 0x26 / 255.f, 0x26 / 255.f, 1},
                   accent[4] = {0xf2 / 255.f, 0xd4 / 255.f, 0x5c / 255.f, 1}, quiet[4] = {0x77 / 255.f, 0x73 / 255.f, 0x6c / 255.f, 1},
                   shade[4] = {0x3a / 255.f, 0x3a / 255.f, 0x3a / 255.f, 1};
enum { ACCENT = 0xff5cd4f2, QUIET = 0xff6c7377, SHADE = 0xff3a3a3a, TEXT = 0xffd7e3e8, DARK = 0xff262626 };

typedef struct {
  compose_window pixels;
  int x, y, minimized, events;
  char title[256];
  /* Its title bar and its taskbar button, drawn again when relabelled. */
  compose_window bar, button;
  uint32_t *bar_pixels, *button_pixels;
  int relabel;
} window;

static window **windows; /* Bottom to top. */
static size_t count;
static window *focused, *grabbed, *dragged;
static int drag_x, drag_y, dirty = 1;

static window *find(uint64_t id) {
  for (size_t i = 0; i < count; ++i)
    if (windows[i]->pixels.id == id) return windows[i];
  return NULL;
}

static void send_event(window *w, dolly_input_event *event) {
  /* A full pipe is a program that does not read; a broken one, a program that has gone. */
  if (write(w->events, event, sizeof(*event)) != sizeof(*event) && errno != EAGAIN && errno != EPIPE)
    fprintf(stderr, "wm: window %llu: events: %s\n", (unsigned long long)w->pixels.id, strerror(errno));
}

static void send_simple(window *w, uint32_t type, uint32_t action) {
  dolly_input_event event = {.type = type, .action = action};
  send_event(w, &event);
}

static void raise_window(window *w) {
  size_t i = 0;
  while (windows[i] != w) ++i;
  memmove(&windows[i], &windows[i + 1], (count - i - 1) * sizeof(*windows));
  windows[count - 1] = w;
  dirty = 1;
}

static void focus(window *w) {
  if (w == focused) return;
  if (focused) send_simple(focused, DOLLY_INPUT_EVENT_FOCUS, 0), focused->relabel = 1;
  focused = w;
  if (w) send_simple(w, DOLLY_INPUT_EVENT_FOCUS, 1), w->relabel = 1;
  dirty = 1;
}

/* A panel's pixels: one colour, the text at its left, as tall as its height allows. */
static uint32_t *label(compose_window *panel, uint32_t *old, uint32_t width, uint32_t height, uint32_t fill,
                       const char *text, uint32_t colour) {
  uint32_t *pixels = malloc((size_t)width * height * 4);
  if (pixels == NULL) return old;
  for (size_t i = 0; i < (size_t)width * height; ++i) pixels[i] = fill;
  text_draw(pixels, width, height, 8, (int)height / 2 - (int)(height * 2 / 3) / 2, (float)(height * 2 / 3), text, colour);
  if (panel->width != width || panel->height != height) compose_window_resize(panel, width, height);
  compose_panel_write(panel, pixels);
  free(old);
  return pixels;
}

static void relabel(window *w) {
  const int lit = w == focused;
  w->bar_pixels = label(&w->bar, w->bar_pixels, w->pixels.width + 2 * BORDER, TITLE, lit ? ACCENT : SHADE, w->title, lit ? DARK : TEXT);
  w->button_pixels = label(&w->button, w->button_pixels, BUTTON, BAR - 8, lit ? ACCENT : w->minimized ? SHADE : QUIET, w->title,
                           lit ? DARK : TEXT);
  w->relabel = 0;
}

/* The top window shown, for the focus when the focused one goes. */
static window *top_shown(void) {
  for (size_t i = count; i-- > 0;)
    if (!windows[i]->minimized) return windows[i];
  return NULL;
}

static void open_window(uint64_t id, uint32_t width, uint32_t height, const char *title) {
  window *w = calloc(1, sizeof(*w));
  window **grown = realloc(windows, (count + 1) * sizeof(*windows));
  if (w == NULL || grown == NULL) perror("wm"), exit(1);
  windows = grown;
  char path[64];
  snprintf(path, sizeof(path), "/dev/win/%llu/events", (unsigned long long)id);
  w->events = open(path, O_WRONLY | O_NONBLOCK | O_CLOEXEC);
  /* Cascaded from the top left, a title bar's height apart. */
  w->x = 40 + (int)(count % 10) * (TITLE + 8), w->y = 40 + TITLE + (int)(count % 10) * (TITLE + 8);
  snprintf(w->title, sizeof(w->title), "%s", title);
  compose_window_open(&w->pixels, id, width, height);
  compose_panel_open(&w->bar, width + 2 * BORDER, TITLE);
  compose_panel_open(&w->button, BUTTON, BAR - 8);
  windows[count++] = w;
  w->relabel = 1;
  focus(w);
}

static void close_window(window *w) {
  raise_window(w);
  --count;
  if (focused == w) focused = NULL, focus(top_shown());
  if (grabbed == w) grabbed = NULL;
  if (dragged == w) dragged = NULL;
  compose_window_close(&w->pixels);
  compose_window_close(&w->bar);
  compose_window_close(&w->button);
  close(w->events);
  free(w->bar_pixels);
  free(w->button_pixels);
  free(w);
  dirty = 1;
}

/* A line of /dev/win/wm. */
static void manage(char *line) {
  unsigned long long id;
  unsigned width, height, x, y;
  int title = 0;
  window *w;
  if (sscanf(line, "new %llu %u %u %n", &id, &width, &height, &title) == 3 && title) {
    open_window(id, width, height, line + title);
  } else if (sscanf(line, "ctl %llu %u %u %n", &id, &width, &height, &title) == 3 && title && (w = find(id))) {
    snprintf(w->title, sizeof(w->title), "%s", line + title);
    compose_window_resize(&w->pixels, width, height);
    w->relabel = 1;
  } else if (sscanf(line, "damage %llu %u %u %u %u", &id, &x, &y, &width, &height) == 5 && (w = find(id))) {
    compose_damage(&w->pixels, y, height);
  } else if (sscanf(line, "gone %llu", &id) == 1 && (w = find(id))) {
    close_window(w);
  }
  dirty = 1;
}

static void read_manager(int manager) {
  static char lines[65536];
  ssize_t n;
  while ((n = read(manager, lines, sizeof(lines) - 1)) > 0) {
    lines[n] = 0;
    for (char *line = strtok(lines, "\n"); line != NULL; line = strtok(NULL, "\n")) manage(line);
  }
}

/* A window's frame: its border and title bar, the bar's minimize and close boxes. */
static int title_top(const window *w) { return w->y - TITLE - BORDER; }
static int close_left(const window *w) { return w->x + (int)w->pixels.width - BOX - 4; }
static int minimize_left(const window *w) { return close_left(w) - BOX - 6; }
static int box_top(const window *w) { return w->y - TITLE + (TITLE - BOX) / 2; }

/* A window's place on the taskbar: its age among the windows. */
static int button_left(const window *w) {
  int place = 0;
  for (size_t i = 0; i < count; ++i) place += windows[i]->pixels.id < w->pixels.id;
  return 4 + place * (BUTTON + 4);
}

static void compose(void) {
  const uint32_t width = compose_width(), height = compose_height();
  for (size_t i = 0; i < count; ++i)
    if (windows[i]->relabel) relabel(windows[i]);
  compose_begin();
  compose_rect(0, 0, width, height, desktop);
  for (size_t i = 0; i < count; ++i) {
    window *w = windows[i];
    if (w->minimized) continue;
    compose_rect(w->x - BORDER, title_top(w), w->pixels.width + 2 * BORDER, w->pixels.height + TITLE + 2 * BORDER,
                 w == focused ? accent : shade);
    compose_pixels(&w->bar, w->x - BORDER, title_top(w), w->bar.width, w->bar.height);
    compose_rect(close_left(w), box_top(w), BOX, BOX, w == focused ? bar : quiet);
    compose_rect(minimize_left(w), box_top(w) + BOX - 4, BOX, 4, w == focused ? bar : quiet);
    compose_pixels(&w->pixels, w->x, w->y, w->pixels.width, w->pixels.height);
  }
  compose_rect(0, (int)height - BAR, width, BAR, bar);
  for (size_t i = 0; i < count; ++i) {
    window *w = windows[i];
    compose_pixels(&w->button, button_left(w), (int)height - BAR + 4, BUTTON, BAR - 8);
  }
  compose_end();
  /* Each window whose rows are on the screen may draw its next frame. */
  for (size_t i = 0; i < count; ++i)
    if (windows[i]->pixels.uploaded) send_simple(windows[i], WIN_EVENT_FRAME, 0);
  dirty = 0;
}

/* The window whose frame holds the point, its decorations included, topmost first. */
static window *window_at(int x, int y) {
  for (size_t i = count; i-- > 0;) {
    window *w = windows[i];
    if (!w->minimized && x >= w->x - BORDER && x < w->x + (int)w->pixels.width + BORDER && y >= title_top(w) &&
        y < w->y + (int)w->pixels.height + BORDER) return w;
  }
  return NULL;
}

static int inside(int x, int y, int left, int top, int width, int height) {
  return x >= left && x < left + width && y >= top && y < top + height;
}

static void forward(window *w, dolly_input_event *event) {
  event->x -= w->x;
  event->y -= w->y;
  send_event(w, event);
}

static void press(dolly_input_event *event) {
  const int x = event->x, y = event->y;
  window *w = NULL;
  if (y >= (int)compose_height() - BAR) {
    for (size_t i = 0; i < count; ++i)
      if (inside(x, y, button_left(windows[i]), (int)compose_height() - BAR, BUTTON, BAR)) w = windows[i];
    if (w == NULL) return;
    if (w->minimized || w != focused) w->minimized = 0, raise_window(w), focus(w);
    else w->minimized = 1, focus(top_shown());
    w->relabel = 1;
    return;
  }
  if ((w = window_at(x, y)) == NULL) return;
  raise_window(w);
  focus(w);
  if (y >= w->y) {
    grabbed = w;
    forward(w, event);
  } else if (inside(x, y, close_left(w), box_top(w), BOX, BOX)) {
    send_simple(w, WIN_EVENT_CLOSE, 0);
  } else if (inside(x, y, minimize_left(w), box_top(w), BOX, BOX)) {
    w->minimized = 1, w->relabel = 1;
    focus(top_shown());
  } else {
    dragged = w, drag_x = x - w->x, drag_y = y - w->y;
  }
}

static void route(dolly_input_event *event) {
  window *w;
  switch (event->type) {
  case DOLLY_INPUT_EVENT_KEY:
  case DOLLY_INPUT_EVENT_TEXT:
    if (focused) send_event(focused, event);
    break;
  case DOLLY_INPUT_EVENT_POINTER:
    if (event->action == DOLLY_POINTER_ACTION_PRESS) press(event);
    else if (dragged) {
      dragged->x = event->x - drag_x, dragged->y = event->y - drag_y, dirty = 1;
      if (event->action == DOLLY_POINTER_ACTION_RELEASE) dragged = NULL;
    } else if (grabbed) {
      w = grabbed;
      if (event->action == DOLLY_POINTER_ACTION_RELEASE) grabbed = NULL;
      forward(w, event);
    } else if ((w = window_at(event->x, event->y)) && event->y >= w->y) forward(w, event);
    break;
  case DOLLY_INPUT_EVENT_SCROLL:
    if ((w = grabbed ? grabbed : focused)) forward(w, event);
    break;
  case DOLLY_INPUT_EVENT_SURFACE:
    if (event->x > 0 && event->y > 0) compose_resize((uint32_t)event->x, (uint32_t)event->y), dirty = 1;
    break;
  }
}

static pid_t start(const char *command) {
  pid_t pid;
  char *argv[] = {"/bin/sh", "-c", (char *)command, NULL};
  return posix_spawn(&pid, argv[0], NULL, NULL, argv, environ) == 0 ? pid : -1;
}

int main(int argc, char **argv) {
  signal(SIGPIPE, SIG_IGN);
  /* Its programs open windows here, as X's see DISPLAY (SDL's Dolly driver, demos/sdl2). */
  setenv("DOLLY_WINDOWS", "/dev/win", 1);
  const int manager = open("/dev/win/wm", O_RDONLY | O_NONBLOCK | O_CLOEXEC);
  if (manager < 0) return perror("wm: /dev/win/wm"), 1;
  /* The display's lease for the screen's size and the terminal's rest; its frames are gpu@0's. */
  dolly_display_surface display;
  uint64_t input;
  int status = dolly_display_acquire(&display);
  if (status == 0) status = dolly_input_acquire(&input);
  if (status != 0) return fprintf(stderr, "wm: display and input: %s\n", strerror(-status)), 1;
  /* The input lease's records from a descriptor, to wait on with /dev/win/wm. */
  const int keys = open("/dev/input", O_RDONLY | O_CLOEXEC);
  if (keys < 0) return perror("wm: /dev/input"), 1;
  if (compose_open(display.width, display.height, display.generation) != 0) return perror("wm: gpu"), 1;
  if (text_open() != 0) fputs("wm: no font: titles go without text\n", stderr);
  int children = 0;
  for (int i = 1; i < argc; ++i) children += start(argv[i]) > 0;
  printf("wm: %ux%u, %d programs\n", display.width, display.height, children);
  fflush(stdout);
  while (children > 0) {
    /* Idle, it waits for a window's change or a record; a second at most, for its programs' ends. */
    struct pollfd ready[] = {{.fd = manager, .events = POLLIN}, {.fd = keys, .events = POLLIN}};
    poll(ready, 2, dirty ? 0 : 1000);
    if (ready[1].revents & POLLIN) {
      dolly_input_event events[64];
      const ssize_t n = read(keys, events, sizeof(events));
      for (ssize_t i = 0; i < n / (ssize_t)sizeof(*events); ++i) route(&events[i]);
    }
    read_manager(manager);
    if (dirty) compose();
    while (waitpid(-1, &status, WNOHANG) > 0) --children;
  }
  close(keys);
  compose_report("wm");
  compose_close();
  dolly_input_release(input);
  dolly_display_release(display.generation);
  return 0;
}
