// A window of cher's or of an X server's behind one interface (dolly-window.h). The X server's is
// x11-window's; cher's is tina's, here: its frame file, its records and the pace of its frames.
#include "dolly-window.h"

#include <dolly/display-abi.h>
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <tina.h>
#include <time.h>
#include <unistd.h>
#include <x11-window.h>

_Static_assert(DOLLY_WINDOW_EVENT_SIZE == X11_WINDOW_EVENT_SIZE && DOLLY_WINDOW_EVENT_CLOSE == X11_WINDOW_EVENT_CLOSE, "x11-window's records changed");
_Static_assert(sizeof(dolly_input_event) == sizeof(tina_record) && DOLLY_POINTER_ACTION_DRAG == DOLLY_ARETHA_MOVE, "input@0's and aretha@0's records differ");

enum { QUEUED = 256, SHOWN_WITHIN_MS = 100, FIRST_SIZE_WITHIN_MS = 300 };

struct dolly_window {
  x11_window *x11;  // The X server's; else the rest.
  tina_window tina;
  // One thread may draw while another reads records, and each finds the other's in the pipe: under the lock they go to
  // the queue, and a byte in `wake` tells who waits for one.
  pthread_mutex_t lock;
  tina_record queue[QUEUED];
  unsigned first, count;
  int wake[2];
  uint32_t width, height;  // As last asked.
  int sized;
  uint32_t *frame;  // The last frame, in the frame file's bytes and size.
  int showing;  // It is not on the screen yet.
  uint32_t cursor;
  int relative;
};

static int under_cher(void) {
  const char *space = getenv(DOLLY_ARETHA_SPACE_VARIABLE);
  return space != NULL && space[0] != 0;
}

const char *dolly_window_place(void) {
  const char *display = x11_window_display();
  if (under_cher()) return "cher";
  return display != NULL && display[0] != 0 ? display : NULL;
}

static double milliseconds(void) {
  struct timespec now;
  clock_gettime(CLOCK_MONOTONIC, &now);
  return (double)now.tv_sec * 1000 + (double)now.tv_nsec / 1e6;
}

// A record as the program gets it, behind the others. Under the lock. Sizes that nobody has read yet are one, the last;
// a full queue loses its oldest, which only a program that reads nothing for long can bring about.
static void enqueue(dolly_window *window, const tina_record *record) {
  if (record->type == DOLLY_WINDOW_EVENT_SIZE)
    for (unsigned i = 0; i < window->count; ++i) {
      tina_record *waiting = &window->queue[(window->first + i) % QUEUED];
      if (waiting->type == DOLLY_WINDOW_EVENT_SIZE) {
        *waiting = *record;
        return;
      }
    }
  if (window->count == QUEUED) window->first = (window->first + 1) % QUEUED, --window->count;
  window->queue[(window->first + window->count++) % QUEUED] = *record;
}

// What the pipe holds, into the queue. Under the lock; -1 with errno once the window is gone.
static int take_records(dolly_window *window) {
  tina_record records[16];
  int count;
  while ((count = tina_window_read(&window->tina, records, 16)) > 0)
    for (int i = 0; i < count; ++i) {
      tina_record *record = &records[i];
      if (record->type == DOLLY_ARETHA_FRAME) {
        window->showing = 0;
      } else if (record->type == DOLLY_ARETHA_RESIZE) {
        if (record->x <= 0 || record->y <= 0) continue;
        window->sized = 1;
        if ((uint32_t)record->x == window->width && (uint32_t)record->y == window->height) continue;
        window->width = (uint32_t)record->x, window->height = (uint32_t)record->y;
        record->type = DOLLY_WINDOW_EVENT_SIZE;
        enqueue(window, record);
      } else if (record->type == DOLLY_ARETHA_CLOSE) {
        record->type = DOLLY_WINDOW_EVENT_CLOSE;
        enqueue(window, record);
      } else if (record->type <= DOLLY_ARETHA_DROPPED) {
        enqueue(window, record);
      }
    }
  return count;
}

dolly_window *dolly_window_open(const char *title, uint32_t width, uint32_t height) {
  dolly_window *window = calloc(1, sizeof(*window));
  if (window == NULL) return NULL;
  if (!under_cher()) {
    window->x11 = x11_window_open(title, width, height);
    if (window->x11 != NULL) return window;
    free(window);
    return NULL;
  }
  window->wake[0] = window->wake[1] = -1;
  window->cursor = DOLLY_DISPLAY_CURSOR_DEFAULT;
  window->width = width, window->height = height;
  pthread_mutex_init(&window->lock, NULL);
  if (pipe2(window->wake, O_NONBLOCK | O_CLOEXEC) != 0 || tina_window_open(&window->tina, "", width, height) != 0) {
    const int error = errno;
    dolly_window_close(window);
    errno = error;
    return NULL;
  }
  dolly_window_set_title(window, title);
  // The manager answers with the place it has, so that the first frame is drawn at that size.
  for (const double until = milliseconds() + FIRST_SIZE_WITHIN_MS; !window->sized && milliseconds() < until;) {
    struct pollfd events = {window->tina.events, POLLIN, 0};
    poll(&events, 1, 20);
    pthread_mutex_lock(&window->lock);
    take_records(window);
    pthread_mutex_unlock(&window->lock);
  }
  return window;
}

void dolly_window_close(dolly_window *window) {
  if (window->x11 != NULL) {
    x11_window_close(window->x11);
  } else {
    if (window->tina.id != 0) tina_window_close(&window->tina);
    if (window->wake[0] >= 0) close(window->wake[0]), close(window->wake[1]);
    pthread_mutex_destroy(&window->lock);
    free(window->frame);
  }
  free(window);
}

int dolly_window_next_event(dolly_window *window, dolly_input_event *event, double timeout_milliseconds) {
  if (window->x11 != NULL) return x11_window_next_event(window->x11, event, timeout_milliseconds);
  const double until = milliseconds() + timeout_milliseconds;
  for (;;) {
    char woken[64];
    pthread_mutex_lock(&window->lock);
    while (read(window->wake[0], woken, sizeof(woken)) > 0) {}
    const int gone = take_records(window) < 0 ? errno : 0;
    const int had = window->count > 0;
    if (had) {
      memcpy(event, &window->queue[window->first], sizeof(*event));
      window->first = (window->first + 1) % QUEUED, --window->count;
    }
    pthread_mutex_unlock(&window->lock);
    if (had) return 1;
    if (gone) return -gone;
    const double left = until - milliseconds();
    if (timeout_milliseconds >= 0 && left <= 0) return 0;
    struct pollfd ready[2] = {{window->tina.events, POLLIN, 0}, {window->wake[0], POLLIN, 0}};
    if (poll(ready, 2, timeout_milliseconds < 0 ? -1 : left < 1 ? 1 : (int)left) < 0 && errno != EINTR) return -errno;
  }
}

// Waits until the frame before is on the screen. Under the lock, which it leaves while it waits.
static void await_shown(dolly_window *window) {
  for (const double until = milliseconds() + SHOWN_WITHIN_MS; window->showing && milliseconds() < until;) {
    const unsigned before = window->count;
    take_records(window);
    if (window->count > before) (void)!write(window->wake[1], "", 1);
    if (!window->showing) break;
    pthread_mutex_unlock(&window->lock);
    // The other thread may take the record that is waited for: no longer than this without a look.
    struct pollfd events = {window->tina.events, POLLIN, 0};
    poll(&events, 1, 4);
    pthread_mutex_lock(&window->lock);
  }
}

// The frame file takes the frame's own size: one drawn before the last change of size is shown as it is.
static int show(dolly_window *window, const unsigned char *pixels, uint32_t width, uint32_t height, size_t stride, int rgba) {
  const int fresh = window->frame == NULL || window->tina.width != width || window->tina.height != height;
  if (fresh) {
    uint32_t *frame = realloc(window->frame, (size_t)width * height * 4);
    if (frame == NULL) return -ENOMEM;
    window->frame = frame;
    if (tina_window_resize(&window->tina, width, height) != 0) return -errno;
  }
  uint32_t top = height, bottom = 0;
  for (uint32_t y = 0; y < height; ++y) {
    const uint32_t *from = (const uint32_t *)(const void *)(pixels + y * stride);
    uint32_t *to = window->frame + (size_t)y * width, changed = 0;
    for (uint32_t x = 0; x < width; ++x) {
      const uint32_t pixel = (rgba ? from[x] : (from[x] & 0xff00) | (from[x] >> 16 & 0xff) | (from[x] & 0xff) << 16) | 0xff000000;
      changed |= pixel ^ to[x];
      to[x] = pixel;
    }
    if (!changed && !fresh) continue;
    if (y < top) top = y;
    bottom = y + 1;
  }
  if (top >= bottom) return 0;
  if (tina_window_rows(&window->tina, top, bottom - top, window->frame + (size_t)top * width) != 0 ||
      tina_window_damage(&window->tina, 0, top, width, bottom - top) != 0)
    return -errno;
  window->showing = 1;
  return 0;
}

int dolly_window_present(dolly_window *window, const void *pixels, uint32_t width, uint32_t height, size_t stride, int rgba) {
  if (window->x11 != NULL) return x11_window_present(window->x11, pixels, width, height, stride, rgba);
  if (width == 0 || height == 0 || width > DOLLY_ARETHA_SIZE_LIMIT || height > DOLLY_ARETHA_SIZE_LIMIT || stride < (size_t)width * 4) return -EINVAL;
  pthread_mutex_lock(&window->lock);
  await_shown(window);
  const int status = show(window, pixels, width, height, stride, rgba);
  pthread_mutex_unlock(&window->lock);
  return status;
}

void dolly_window_set_title(dolly_window *window, const char *title) {
  if (window->x11 != NULL) {
    x11_window_set_title(window->x11, title);
    return;
  }
  char line[DOLLY_ARETHA_TITLE_SIZE + 6];
  snprintf(line, sizeof(line), "title %s", title);
  // A control byte would end the command or begin another.
  for (char *at = line; *at; ++at)
    if ((unsigned char)*at < ' ') *at = ' ';
  tina_window_command(&window->tina, line);
}

// display@0's names of the shapes, which cher has the page show.
static const char *const shapes[] = {
    [DOLLY_DISPLAY_CURSOR_TEXT] = "text",
    [DOLLY_DISPLAY_CURSOR_DEFAULT] = "default",
    [DOLLY_DISPLAY_CURSOR_CROSSHAIR] = "crosshair",
    [DOLLY_DISPLAY_CURSOR_POINTER] = "pointer",
    [DOLLY_DISPLAY_CURSOR_HIDDEN] = "hidden",
    [DOLLY_DISPLAY_CURSOR_NS_RESIZE] = "ns-resize",
    [DOLLY_DISPLAY_CURSOR_EW_RESIZE] = "ew-resize",
    [DOLLY_DISPLAY_CURSOR_NWSE_RESIZE] = "nwse-resize",
    [DOLLY_DISPLAY_CURSOR_NESW_RESIZE] = "nesw-resize",
    [DOLLY_DISPLAY_CURSOR_MOVE] = "move",
    [DOLLY_DISPLAY_CURSOR_WAIT] = "wait",
    [DOLLY_DISPLAY_CURSOR_PROGRESS] = "progress",
    [DOLLY_DISPLAY_CURSOR_NOT_ALLOWED] = "not-allowed",
    [DOLLY_DISPLAY_CURSOR_HELP] = "help",
};

// A held pointer has no shape: the program's comes back with the pointer.
static int say_cursor(dolly_window *window) {
  char line[64];
  snprintf(line, sizeof(line), "cursor %s", window->relative ? TINA_CAPTURED : shapes[window->cursor]);
  return tina_window_command(&window->tina, line) == 0 ? 0 : -errno;
}

void dolly_window_set_cursor(dolly_window *window, uint32_t shape) {
  if (window->x11 != NULL) {
    x11_window_set_cursor(window->x11, shape);
    return;
  }
  if (shape == window->cursor || shape >= sizeof(shapes) / sizeof(*shapes)) return;
  window->cursor = shape;
  if (!window->relative) say_cursor(window);
}

int dolly_window_set_pointer_relative(dolly_window *window, int relative) {
  if (window->x11 != NULL) return x11_window_set_pointer_relative(window->x11, relative);
  if (window->relative == (relative != 0)) return 0;
  window->relative = relative != 0;
  return say_cursor(window);
}

void dolly_window_resize(dolly_window *window, uint32_t width, uint32_t height) {
  if (window->x11 != NULL) {
    x11_window_resize(window->x11, width, height);
    return;
  }
  pthread_mutex_lock(&window->lock);
  if (width != window->width || height != window->height) {
    const tina_record size = {.type = DOLLY_WINDOW_EVENT_SIZE, .x = (int32_t)width, .y = (int32_t)height};
    window->width = width, window->height = height;
    enqueue(window, &size);
    (void)!write(window->wake[1], "", 1);
  }
  pthread_mutex_unlock(&window->lock);
}

void dolly_window_size(dolly_window *window, uint32_t *width, uint32_t *height) {
  if (window->x11 != NULL) {
    x11_window_size(window->x11, width, height);
    return;
  }
  pthread_mutex_lock(&window->lock);
  *width = window->width, *height = window->height;
  pthread_mutex_unlock(&window->lock);
}

void dolly_window_screen_size(dolly_window *window, uint32_t *width, uint32_t *height) {
  if (window->x11 != NULL) x11_window_screen_size(window->x11, width, height);
  else dolly_window_size(window, width, height);
}

int dolly_window_clipboard_write(const void *text, size_t length) {
  if (!under_cher()) return x11_window_clipboard_write(text, length);
  return tina_clip_write(text, length) == 0 ? 0 : -errno;
}

int64_t dolly_window_clipboard_read(void *text, size_t capacity) {
  if (!under_cher()) return x11_window_clipboard_read(text, capacity);
  const long length = tina_clip_read(text, capacity);
  return length < 0 ? -errno : length;
}
