/* phone-shell: a phone's window manager over /dev/win (kernel/windows.c), beside wm.c over the same
 * files. One app is shown at a time, at the screen's size, under a gesture bar; the switcher shows
 * every app scaled, live. Its gestures are touch@0's fingers that start at an edge: up from the
 * bottom edge, a short swipe goes home and a long one to the switcher; along the bottom edge, the
 * previous or next app; in from a side, back (the key BrowserBack to the app). The first other
 * finger reaches the app as a pointer record with its contact; keys reach it as its keys. An app
 * not shown is told so (WIN_EVENT_SHOWN) and gets no frames to pace on. The home screen is the
 * window titled as -home says (a launcher's), shown when no app is. It only manages windows: it
 * never starts programs, nor draws a home screen, a launcher or a status bar. Usage: phone-shell
 * [-home TITLE], until it is ended (SIGTERM). */
#include <dolly/clipboard.h>
#include <dolly/display.h>
#include <dolly/input.h>
#include <dolly/touch.h>
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <termios.h>
#include <unistd.h>

#include "compose.h"
#include "win.h"

/* The bottom edge's gestures start in its band, as tall as the gesture bar; the sides' in theirs. */
enum { BAR = 48, EDGE = 32, GAP = 24 };
static const float background[4] = {0x1c / 255.f, 0x1c / 255.f, 0x1c / 255.f, 1}, handle[4] = {0xe8 / 255.f, 0xe3 / 255.f, 0xd7 / 255.f, 1},
                   dim[4] = {0x10 / 255.f, 0x10 / 255.f, 0x10 / 255.f, 1};
typedef struct {
  compose_window pixels;
  int events, shown;
  uint64_t used; /* When it was last the app shown: the switcher's and the bottom edge's order. */
} window;

static window **windows; /* The apps. */
static size_t count;
static window *front; /* The app shown, or none: the home screen or the switcher. */
static window *home;  /* The home screen's window, a launcher's, if one is open. */
static const char *home_title; /* -home's: the home screen's window's title. */
static int switcher, dirty = 1;
static uint64_t uses;
static volatile sig_atomic_t ending;

static window *find(uint64_t id) {
  if (home && home->pixels.id == id) return home;
  for (size_t i = 0; i < count; ++i)
    if (windows[i]->pixels.id == id) return windows[i];
  return NULL;
}

/* What the fingers and keys reach: the app in front, or the home screen without one. */
static window *target(void) { return front ? front : switcher ? NULL : home; }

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
}

/* Which apps are on the screen: the one in front, or all of them in the switcher. */
static void show(void) {
  for (size_t i = 0; i < count; ++i) {
    window *w = windows[i];
    const int shown = switcher || w == front;
    if (shown != w->shown) send_simple(w, WIN_EVENT_SHOWN, w->shown = shown);
  }
  const int home_shown = !front && !switcher;
  if (home && home_shown != home->shown) send_simple(home, WIN_EVENT_SHOWN, home->shown = home_shown);
  dirty = 1;
}

static void bring(window *w) {
  if (front && front != w) send_simple(front, DOLLY_INPUT_EVENT_FOCUS, 0);
  if (w && w != front) send_simple(w, DOLLY_INPUT_EVENT_FOCUS, 1);
  front = w, switcher = 0;
  if (w) w->used = ++uses;
  show();
}

static void open_window(uint64_t id, uint32_t width, uint32_t height, const char *title) {
  window *w = calloc(1, sizeof(*w));
  if (w == NULL) perror("phone-shell"), exit(1);
  char path[64];
  snprintf(path, sizeof(path), "/dev/win/%llu/events", (unsigned long long)id);
  w->events = open(path, O_WRONLY | O_NONBLOCK | O_CLOEXEC);
  compose_window_open(&w->pixels, id, width, height);
  fit(w);
  if (home_title && strcmp(title, home_title) == 0 && home == NULL) {
    home = w;
    show();
    return;
  }
  windows = realloc(windows, (count + 1) * sizeof(*windows));
  if (windows == NULL) perror("phone-shell"), exit(1);
  windows[count++] = w;
  bring(w);
}

/* The apps by use, the most recent first. */
static int by_use(const void *a, const void *b) {
  const uint64_t x = (*(window *const *)a)->used, y = (*(window *const *)b)->used;
  return (x < y) - (x > y);
}

static void sort_recent(void) { qsort(windows, count, sizeof(*windows), by_use); }

static void close_window(window *w) {
  if (w == home) {
    compose_window_close(&w->pixels);
    close(w->events);
    free(w);
    home = NULL;
    dirty = 1;
    return;
  }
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

static void become_home(window *w) {
  size_t i = 0;
  while (windows[i] != w) ++i;
  windows[i] = windows[--count];
  if (front == w) front = NULL;
  home = w;
  sort_recent();
  show();
}

static void manage(char *line) {
  unsigned long long id;
  unsigned width, height, x, y;
  int title = 0;
  window *w;
  if (sscanf(line, "new %llu %u %u %*u %*s %n", &id, &width, &height, &title) == 3 && title) open_window(id, width, height, line + title);
  else if (sscanf(line, "ctl %llu %u %u %*u %*s %n", &id, &width, &height, &title) == 3 && title && (w = find(id))) {
    compose_window_resize(&w->pixels, width, height);
    /* A program names its window after opening it, which may be after its new line: the window
     * titled as the home screen becomes it. */
    if (home_title && strcmp(line + title, home_title) == 0 && home == NULL) become_home(w);
  }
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

/* The switcher's card of the Nth app by use. */
static void card(int index, int *x, int *y, int *width, int *height) {
  *width = ((int)compose_width() - GAP * 3) / 2;
  *height = *width * (int)compose_height() / (int)compose_width();
  *x = GAP + index % 2 * (*width + GAP), *y = GAP * 2 + index / 2 * (*height + GAP);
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
  } else if (home) {
    compose_pixels(&home->pixels, 0, 0, width, height);
  } else {
    compose_rect(0, 0, width, height, background);
  }
  /* The gesture bar's handle, over whatever is shown. */
  compose_rect((int)width / 2 - 60, (int)height - BAR / 2 - 3, 120, 6, handle);
  compose_end();
  for (size_t i = 0; i < count; ++i)
    if (windows[i]->shown && windows[i]->pixels.uploaded) send_simple(windows[i], WIN_EVENT_FRAME, 0);
  if (home && home->shown && home->pixels.uploaded) send_simple(home, WIN_EVENT_FRAME, 0);
  dirty = 0;
}

/* A finger, the first down until it is up: where it started, and whether the shell took it. */
static struct {
  int down, id, x, y, edge;
} finger;
enum { CONTENT, BOTTOM, SIDE };

/* The first finger down, to the window it is over: its contact and pressure, and primary. */
static void pointer(const dolly_touch_record *record, uint32_t action) {
  dolly_input_event event = {.type = DOLLY_INPUT_EVENT_POINTER, .action = action, .flags = WIN_PRIMARY, .x = record->x, .y = record->y};
  event.reserved[WIN_CONTACT] = record->id + 1;
  event.reserved[WIN_PRESSURE] = record->pressure;
  if (target()) send_event(target(), &event);
}

/* Back, the shell's gesture or the page's button: the key BrowserBack to the app, or from the
 * switcher home. */
static void back(void) {
  if (front) {
    dolly_input_event event = {.type = DOLLY_INPUT_EVENT_KEY, .action = DOLLY_KEY_ACTION_PRESS, .key_length = 11, .code_length = 11};
    memcpy(event.data, "BrowserBackBrowserBack", 22);
    send_event(front, &event);
    event.action = DOLLY_KEY_ACTION_RELEASE;
    send_event(front, &event);
  } else if (switcher) {
    bring(NULL);
  }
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
    if (target() && finger.edge == CONTENT) pointer(record, DOLLY_POINTER_ACTION_PRESS);
    return;
  }
  if (!finger.down || (int)record->id != finger.id) return;
  const int dx = x - finger.x, dy = finger.y - y, ended = record->phase == DOLLY_TOUCH_UP || record->phase == DOLLY_TOUCH_CANCEL;
  if (finger.edge == CONTENT && target()) {
    pointer(record, ended ? DOLLY_POINTER_ACTION_RELEASE : DOLLY_POINTER_ACTION_DRAG);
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
    if (abs(dx) > 60) back();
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
  }
}

static void key(dolly_input_event *event) {
  if (event->type == DOLLY_INPUT_EVENT_SURFACE && event->x > 0 && event->y > 0) {
    /* The page turned or resized: every app takes the new screen. */
    compose_resize((uint32_t)event->x, (uint32_t)event->y);
    for (size_t i = 0; i < count; ++i) fit(windows[i]);
    if (home) fit(home);
    dirty = 1;
  } else if (switcher && event->type == DOLLY_INPUT_EVENT_KEY && event->key_length == 11 && memcmp(event->data, "BrowserBack", 11) == 0) {
    /* The browser's Back (a phone's back gesture) closes the switcher; otherwise it is the app's key. */
    if (event->action == DOLLY_KEY_ACTION_PRESS) bring(NULL);
  } else if ((event->type == DOLLY_INPUT_EVENT_KEY || event->type == DOLLY_INPUT_EVENT_TEXT) && target()) {
    send_event(target(), event);
  }
}

static void end(int signal) {
  (void)signal;
  ending = 1;
}

int main(int argc, char **argv) {
  if (argc == 3 && strcmp(argv[1], "-home") == 0) home_title = argv[2];
  else if (argc != 1) return fputs("usage: phone-shell [-home TITLE]\n", stderr), 2;
  signal(SIGPIPE, SIG_IGN);
  struct sigaction ended = {.sa_handler = end};
  sigaction(SIGTERM, &ended, NULL);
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
  /* The clipboard's lease, where the page has one, so a user's paste comes as its chord's keys:
   * the app's, which reads /dev/clip. */
  uint64_t clipboard = 0;
  if (dolly_clipboard_acquire(&clipboard) != 0) clipboard = 0;
  /* The keyboard is the manager's: the terminal's signal keys (Ctrl+C) reach the windows as keys
   * while it runs, and are the terminal's again when it ends. Its terminal is the first of its
   * standard descriptors that is one (a background job reads /dev/null). */
  struct termios terminal;
  const int tty = isatty(0) ? 0 : isatty(1) ? 1 : 2;
  const int keys_taken = tcgetattr(tty, &terminal) == 0;
  if (keys_taken) {
    struct termios keys_only = terminal;
    keys_only.c_lflag &= ~(tcflag_t)ISIG;
    tcsetattr(tty, TCSANOW, &keys_only);
  }
  /* Back on the page's bar, beside its Keyboard, for a phone whose own back gesture is the browser's. */
  const char *const buttons[] = {"Back"};
  dolly_touch_buttons(fingers, buttons, 1);
  if (compose_open(display.width, display.height, display.generation) != 0) return perror("phone-shell: gpu"), 1;
  printf("phone-shell: %ux%u\n", display.width, display.height);
  fflush(stdout);
  while (!ending) {
    /* Idle, it waits for a window's change, a finger or a key; SIGTERM ends the wait. */
    struct pollfd ready[] = {{.fd = manager, .events = POLLIN}, {.fd = touches, .events = POLLIN}, {.fd = keys, .events = POLLIN}};
    if (poll(ready, 3, dirty ? 0 : -1) < 0) continue;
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
  }
  close(keys);
  close(touches);
  compose_report("phone-shell");
  compose_close();
  if (keys_taken) tcsetattr(tty, TCSANOW, &terminal);
  if (clipboard) dolly_clipboard_release(clipboard);
  dolly_touch_release(fingers);
  dolly_input_release(input);
  dolly_display_release(display.generation);
  return 0;
}
