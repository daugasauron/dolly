/* phone-shell: a phone's window manager over /dev/win (kernel/windows.c), beside wm.c over the same
 * files. One app is shown at a time, at the screen's size, under a gesture bar; the home screen is
 * a grid of the programs it starts; the switcher shows every app scaled, live. Its gestures are
 * touch@0's fingers that start at an edge: up from the bottom edge, a short swipe goes home and a
 * long one to the switcher; along the bottom edge, the previous or next app; in from a side, back
 * (WIN_EVENT_BACK to the app). Other fingers reach the app as input@0's pointer records, keys as
 * its keys. An app not shown is told so (WIN_EVENT_SHOWN) and gets no frames to pace on.
 * Usage: phone-shell COMMAND...: each a tile of the home screen; it ends when every app it
 * started has ended, once one has. */
#include <dolly/display.h>
#include <dolly/input.h>
#include <dolly/touch.h>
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

/* The bottom edge's gestures start in its band, as tall as the gesture bar; the sides' in theirs. */
enum { BAR = 48, EDGE = 32, COLUMNS = 3, GAP = 24 };
static const float background[4] = {0x1c / 255.f, 0x1c / 255.f, 0x1c / 255.f, 1}, handle[4] = {0xe8 / 255.f, 0xe3 / 255.f, 0xd7 / 255.f, 1},
                   dim[4] = {0x10 / 255.f, 0x10 / 255.f, 0x10 / 255.f, 1};
/* The home screen's tiles, a colour each as RGBA words: the accent, then others of the terminal's
 * palette; their labels in the terminal's background. */
static const uint32_t tiles[] = {0xff5cd4f2, 0xfff2a85c, 0xff6cd08c, 0xff6c6ce0};
enum { LABEL = 0xff262626 };

typedef struct {
  compose_window pixels;
  int events, shown;
  uint64_t used; /* When it was last the app shown: the switcher's and the bottom edge's order. */
} window;

static window **windows;
static size_t count;
static window *front; /* The app shown, or none: the home screen or the switcher. */
static int switcher, dirty = 1, running, launched;
static uint64_t uses;
static char **commands;
static int command_count;
/* Each command's tile, drawn with its label when the screen's width is known. */
static compose_window *tile_panels;
static uint32_t **tile_pixels;

static window *find(uint64_t id) {
  for (size_t i = 0; i < count; ++i)
    if (windows[i]->pixels.id == id) return windows[i];
  return NULL;
}

static void send_event(window *w, dolly_input_event *event) {
  if (write(w->events, event, sizeof(*event)) != sizeof(*event) && errno != EAGAIN && errno != EPIPE)
    fprintf(stderr, "phone-shell: window %llu: events: %s\n", (unsigned long long)w->pixels.id, strerror(errno));
}

static void send_simple(window *w, uint32_t type, uint32_t action) {
  dolly_input_event event = {.type = type, .action = action};
  send_event(w, &event);
}

/* Each app at the screen's size, above the gesture bar's inset. */
static void fit(window *w) {
  dolly_input_event event = {.type = DOLLY_INPUT_EVENT_SURFACE, .x = (int32_t)compose_width(), .y = (int32_t)compose_height()};
  send_event(w, &event);
  const int32_t insets[4] = {0, 0, 0, BAR};
  event = (dolly_input_event){.type = WIN_EVENT_INSETS};
  memcpy(event.data, insets, sizeof(insets));
  send_event(w, &event);
}

/* Which apps are on the screen: the one in front, or all of them in the switcher. */
static void show(void) {
  for (size_t i = 0; i < count; ++i) {
    window *w = windows[i];
    const int shown = switcher || w == front;
    if (shown != w->shown) send_simple(w, WIN_EVENT_SHOWN, w->shown = shown);
  }
  dirty = 1;
}

static void bring(window *w) {
  if (front && front != w) send_simple(front, DOLLY_INPUT_EVENT_FOCUS, 0);
  if (w && w != front) send_simple(w, DOLLY_INPUT_EVENT_FOCUS, 1);
  front = w, switcher = 0;
  if (w) w->used = ++uses;
  show();
}

static void open_window(uint64_t id, uint32_t width, uint32_t height) {
  window *w = calloc(1, sizeof(*w));
  windows = realloc(windows, (count + 1) * sizeof(*windows));
  if (w == NULL || windows == NULL) perror("phone-shell"), exit(1);
  char path[64];
  snprintf(path, sizeof(path), "/dev/win/%llu/events", (unsigned long long)id);
  w->events = open(path, O_WRONLY | O_NONBLOCK | O_CLOEXEC);
  compose_window_open(&w->pixels, id, width, height);
  windows[count++] = w;
  fit(w);
  bring(w);
}

/* The apps by use, the most recent first. */
static int by_use(const void *a, const void *b) {
  const uint64_t x = (*(window *const *)a)->used, y = (*(window *const *)b)->used;
  return (x < y) - (x > y);
}

static void sort_recent(void) { qsort(windows, count, sizeof(*windows), by_use); }

static void close_window(window *w) {
  size_t i = 0;
  while (windows[i] != w) ++i;
  windows[i] = windows[--count];
  compose_window_close(&w->pixels);
  close(w->events);
  if (front == w) front = NULL;
  free(w);
  sort_recent();
  if (!switcher && front == NULL && count) bring(windows[0]);
  show();
}

static void manage(char *line) {
  unsigned long long id;
  unsigned width, height, x, y;
  window *w;
  if (sscanf(line, "new %llu %u %u", &id, &width, &height) == 3) open_window(id, width, height);
  else if (sscanf(line, "ctl %llu %u %u", &id, &width, &height) == 3 && (w = find(id))) compose_window_resize(&w->pixels, width, height);
  else if (sscanf(line, "damage %llu %u %u %u %u", &id, &x, &y, &width, &height) == 5 && (w = find(id))) compose_damage(&w->pixels, y, height);
  else if (sscanf(line, "gone %llu", &id) == 1 && (w = find(id))) close_window(w);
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

/* The home screen's tile of a command, and the switcher's card of the Nth app by use. */
static void tile(int index, int *x, int *y, int *size) {
  *size = ((int)compose_width() - GAP * (COLUMNS + 1)) / COLUMNS;
  *x = GAP + index % COLUMNS * (*size + GAP), *y = GAP * 4 + index / COLUMNS * (*size + GAP);
}

static void card(int index, int *x, int *y, int *width, int *height) {
  *width = ((int)compose_width() - GAP * 3) / 2;
  *height = *width * (int)compose_height() / (int)compose_width();
  *x = GAP + index % 2 * (*width + GAP), *y = GAP * 2 + index / 2 * (*height + GAP);
}

/* A tile's label: its command's program and first word after it ("window one"). */
static void tile_label(const char *command, char *label, size_t capacity) {
  const char *start = command, *space = strchr(command, ' ');
  for (const char *at = command; *at && at != space; ++at)
    if (*at == '/') start = at + 1;
  const char *second = space ? space + 1 : "", *end = strchr(second, ' ');
  snprintf(label, capacity, "%.*s %.*s", (int)((space ? space : start + strlen(start)) - start), start,
           (int)(end ? end - second : (long)strlen(second)), second);
}

static void draw_tiles(void) {
  for (int i = 0; i < command_count; ++i) {
    int x, y, size;
    tile(i, &x, &y, &size);
    uint32_t *pixels = malloc((size_t)size * size * 4);
    if (pixels == NULL) return;
    for (size_t p = 0; p < (size_t)size * size; ++p) pixels[p] = tiles[i % 4];
    char label[128];
    tile_label(commands[i], label, sizeof(label));
    text_draw(pixels, (uint32_t)size, (uint32_t)size, size / 12, size - size / 4, (float)size / 7, label, LABEL);
    if (tile_panels[i].width != (uint32_t)size) compose_window_resize(&tile_panels[i], (uint32_t)size, (uint32_t)size);
    compose_panel_write(&tile_panels[i], pixels);
    free(tile_pixels[i]);
    tile_pixels[i] = pixels;
  }
}

static void compose(void) {
  const uint32_t width = compose_width(), height = compose_height();
  compose_begin();
  if (front) {
    compose_pixels(&front->pixels, 0, 0, width, height);
  } else if (switcher) {
    compose_rect(0, 0, width, height, dim);
    sort_recent();
    for (size_t i = 0; i < count; ++i) {
      int x, y, w, h;
      card((int)i, &x, &y, &w, &h);
      compose_pixels(&windows[i]->pixels, x, y, (uint32_t)w, (uint32_t)h);
    }
  } else {
    compose_rect(0, 0, width, height, background);
    for (int i = 0; i < command_count; ++i) {
      int x, y, size;
      tile(i, &x, &y, &size);
      compose_pixels(&tile_panels[i], x, y, (uint32_t)size, (uint32_t)size);
    }
  }
  /* The gesture bar's handle, over whatever is shown. */
  compose_rect((int)width / 2 - 60, (int)height - BAR / 2 - 3, 120, 6, handle);
  compose_end();
  for (size_t i = 0; i < count; ++i)
    if (windows[i]->shown && windows[i]->pixels.uploaded) send_simple(windows[i], WIN_EVENT_FRAME, 0);
  dirty = 0;
}

static pid_t start(const char *command) {
  pid_t pid;
  char *argv[] = {"/bin/sh", "-c", (char *)command, NULL};
  return posix_spawn(&pid, argv[0], NULL, NULL, argv, environ) == 0 ? pid : -1;
}

/* A finger, the first down until it is up: where it started, and whether the shell took it. */
static struct {
  int down, id, x, y, edge;
} finger;
enum { CONTENT, BOTTOM, SIDE };

static void pointer(uint32_t action, int x, int y) {
  dolly_input_event event = {.type = DOLLY_INPUT_EVENT_POINTER, .action = action, .x = x, .y = y};
  send_event(front, &event);
}

/* Back: the app's, or from the switcher home. */
static void back(void) {
  if (front) send_simple(front, WIN_EVENT_BACK, 0);
  else if (switcher) bring(NULL);
}

static void touch(const dolly_touch_record *record) {
  const int x = record->x, y = record->y, width = (int)compose_width(), height = (int)compose_height();
  if (record->phase == DOLLY_TOUCH_PRESS) {
    back(); /* The bar's one button. */
    return;
  }
  if (record->phase == DOLLY_TOUCH_DOWN && !finger.down) {
    finger.down = 1, finger.id = (int)record->id, finger.x = x, finger.y = y;
    finger.edge = y >= height - BAR ? BOTTOM : front && (x < EDGE || x >= width - EDGE) ? SIDE : CONTENT;
    if (front && finger.edge == CONTENT) pointer(DOLLY_POINTER_ACTION_PRESS, x, y);
    return;
  }
  if (!finger.down || (int)record->id != finger.id) return;
  const int dx = x - finger.x, dy = finger.y - y, ended = record->phase == DOLLY_TOUCH_UP || record->phase == DOLLY_TOUCH_CANCEL;
  if (finger.edge == CONTENT && front) {
    pointer(ended ? DOLLY_POINTER_ACTION_RELEASE : DOLLY_POINTER_ACTION_DRAG, x, y);
  }
  if (!ended) return;
  finger.down = 0;
  if (finger.edge == BOTTOM) {
    sort_recent();
    if (abs(dx) > 80 && abs(dx) > dy && front && count > 1) {
      /* Along the bar: rightward the app used before this one, leftward the one used longest ago. */
      bring(windows[dx > 0 ? 1 : count - 1]);
    } else if (dy > height * 35 / 100 && count) {
      if (front) send_simple(front, DOLLY_INPUT_EVENT_FOCUS, 0);
      front = NULL, switcher = 1;
      show();
    } else if (dy > 40) {
      bring(NULL);
    }
  } else if (finger.edge == SIDE) {
    if (abs(dx) > 60) send_simple(front, WIN_EVENT_BACK, 0);
  } else if (switcher) {
    for (size_t i = 0; i < count; ++i) {
      int cx, cy, cw, ch;
      card((int)i, &cx, &cy, &cw, &ch);
      if (finger.x < cx || finger.x >= cx + cw || finger.y < cy || finger.y >= cy + ch) continue;
      /* A card swiped up closes its app; tapped, it is shown. */
      if (dy > ch / 3) send_simple(windows[i], WIN_EVENT_CLOSE, 0);
      else bring(windows[i]);
      return;
    }
    bring(NULL);
  } else if (!front && abs(dx) < 20 && abs(dy) < 20) {
    for (int i = 0; i < command_count; ++i) {
      int tx, ty, size;
      tile(i, &tx, &ty, &size);
      if (x >= tx && x < tx + size && y >= ty && y < ty + size && start(commands[i]) > 0) ++running, launched = 1;
    }
  }
}

static void key(dolly_input_event *event) {
  if (event->type == DOLLY_INPUT_EVENT_SURFACE && event->x > 0 && event->y > 0) {
    /* The page turned or resized: every app takes the new screen. */
    compose_resize((uint32_t)event->x, (uint32_t)event->y);
    for (size_t i = 0; i < count; ++i) fit(windows[i]);
    draw_tiles();
    dirty = 1;
  } else if (event->type == DOLLY_INPUT_EVENT_KEY && event->key_length == 11 && memcmp(event->data, "BrowserBack", 11) == 0) {
    /* The browser's Back (a phone's back gesture). */
    if (event->action == DOLLY_KEY_ACTION_PRESS) back();
  } else if ((event->type == DOLLY_INPUT_EVENT_KEY || event->type == DOLLY_INPUT_EVENT_TEXT) && front) {
    send_event(front, event);
  }
}

int main(int argc, char **argv) {
  signal(SIGPIPE, SIG_IGN);
  /* Its programs open windows here, as X's see DISPLAY (SDL's Dolly driver, demos/sdl2). */
  setenv("DOLLY_WINDOWS", "/dev/win", 1);
  commands = argv + 1, command_count = argc - 1;
  const int manager = open("/dev/win/wm", O_RDONLY | O_NONBLOCK | O_CLOEXEC);
  if (manager < 0) return perror("phone-shell: /dev/win/wm"), 1;
  dolly_display_surface display;
  uint64_t input, fingers;
  int status = dolly_display_acquire(&display);
  if (status == 0) status = dolly_input_acquire(&input);
  if (status == 0) status = dolly_touch_acquire(&fingers);
  if (status != 0) return fprintf(stderr, "phone-shell: display, input and touch: %s\n", strerror(-status)), 1;
  /* The leases' records from descriptors, to wait on with /dev/win/wm. */
  const int keys = open("/dev/input", O_RDONLY | O_CLOEXEC), touches = open("/dev/touch", O_RDONLY | O_CLOEXEC);
  if (keys < 0 || touches < 0) return perror("phone-shell: /dev/input and /dev/touch"), 1;
  /* Back on the page's bar, beside its Keyboard, for a phone whose own back gesture is the browser's. */
  const char *const buttons[] = {"Back"};
  dolly_touch_buttons(fingers, buttons, 1);
  if (compose_open(display.width, display.height, display.generation) != 0) return perror("phone-shell: gpu"), 1;
  if (text_open() != 0) fputs("phone-shell: no font: tiles go without labels\n", stderr);
  tile_panels = calloc((size_t)command_count + 1, sizeof(*tile_panels));
  tile_pixels = calloc((size_t)command_count + 1, sizeof(*tile_pixels));
  for (int i = 0; i < command_count; ++i) compose_panel_open(&tile_panels[i], 1, 1);
  draw_tiles();
  printf("phone-shell: %ux%u, %d programs\n", display.width, display.height, command_count);
  fflush(stdout);
  while (!launched || running > 0) {
    /* Idle, it waits for a window's change, a finger or a key; a second at most, for its apps' ends. */
    struct pollfd ready[] = {{.fd = manager, .events = POLLIN}, {.fd = touches, .events = POLLIN}, {.fd = keys, .events = POLLIN}};
    poll(ready, 3, dirty ? 0 : 1000);
    if (ready[1].revents & POLLIN) {
      dolly_touch_record records[64];
      const ssize_t n = read(touches, records, sizeof(records));
      for (ssize_t i = 0; i < n / (ssize_t)sizeof(*records); ++i) touch(&records[i]);
    }
    if (ready[2].revents & POLLIN) {
      dolly_input_event events[64];
      const ssize_t n = read(keys, events, sizeof(events));
      for (ssize_t i = 0; i < n / (ssize_t)sizeof(*events); ++i) key(&events[i]);
    }
    read_manager(manager);
    if (dirty) compose();
    while (waitpid(-1, &status, WNOHANG) > 0) --running;
  }
  close(keys);
  close(touches);
  compose_report("phone-shell");
  compose_close();
  dolly_touch_release(fingers);
  dolly_input_release(input);
  dolly_display_release(display.generation);
  return 0;
}
