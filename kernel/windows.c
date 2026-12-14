// Windows as files (docs/display.md). The kernel keeps what a window is and
// its window manager, a program, does everything else: placement, focus,
// decorations, composing the windows and routing input to them.
//
//   /dev/win/new      opened, a new window; the descriptor is its ctl, and the
//                     window lasts while one is open. Written: lines "title
//                     TEXT", "size WIDTH HEIGHT", "damage X Y WIDTH HEIGHT",
//                     "kind WORD" (normal; dock, a bar at an edge, as a
//                     taskbar; home, a phone's launcher). Read: the state line
//                     "ID WIDTH HEIGHT KIND TITLE".
//   /dev/win/ID/frame the pixels, a file of WIDTH*HEIGHT*4 bytes: RGBA rows top
//                     to bottom, which the program writes and the manager reads.
//   /dev/win/ID/events  a pipe of input@0's 128-byte records, which the manager
//                     writes (opened for writing) and the program reads.
//   /dev/win/ID/ctl   opened, the state line once, as /proc/processes is read;
//                     opened for writing, any program's request "raise" (a
//                     taskbar's button), which the manager reads.
//   /dev/win/wm       opened by one process at a time, the manager: read, lines
//                     "new ID W H KIND TITLE", "ctl ID W H KIND TITLE",
//                     "damage ID X Y W H", "raise ID" and "gone ID", each
//                     window's changes merged until read.
#include "process-kernel.h"

#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

enum { TITLE_BYTES = 256, KIND_BYTES = 16, LINE_BYTES = 512, STATE_BYTES = 340 };

typedef struct window {
  dolly_kernel_socket ctl; /* First: the descriptor table names it. */
  uint64_t id;
  uint32_t width, height;
  char title[TITLE_BYTES];
  char kind[KIND_BYTES];
  char line[LINE_BYTES]; /* A command not yet ended by its newline. */
  size_t line_length;
  ino_t ctl_node, events_node;
  dolly_kernel_socket *events[2]; /* The pipe's reader and writer, held by the kernel. */
  /* What the manager has not read: the window itself, its state, the union of its damage. */
  unsigned char announced, changed, raise;
  uint32_t damage[4]; /* left, top, right, bottom; empty while right is 0. */
  struct window *next;
} window;

static window *windows;
static uint64_t last_window;
static ino_t new_node, manager_node;
/* Windows gone that the manager has not been told of. */
static uint64_t *gone;
static size_t gone_count;
static const dolly_kernel_socket_kind ctl_kind, manager_kind;
static dolly_kernel_socket manager = {&manager_kind, 0, 0};

static int node_of(const char *path, ino_t *node) {
  struct stat status;
  if (stat(path, &status) != 0) return -errno;
  *node = status.st_ino;
  return 0;
}

static int make_file(const char *path, ino_t *node) {
  const int file = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
  if (file < 0) return -errno;
  close(file);
  return node != NULL ? node_of(path, node) : 0;
}

int dolly_windows_boot(void) {
  int status = dolly_kernel_make_device("/dev/win", 1, NULL);
  if (status == 0) status = make_file("/dev/win/new", &new_node);
  return status != 0 ? status : make_file("/dev/win/wm", &manager_node);
}

static void path_of(char *path, size_t capacity, uint64_t id, const char *name) {
  snprintf(path, capacity, "/dev/win/%llu%s%s", (unsigned long long)id, name[0] ? "/" : "", name);
}

static void damage(window *w, uint32_t x, uint32_t y, uint32_t width, uint32_t height) {
  if (x >= w->width || y >= w->height || width == 0 || height == 0) return;
  const uint32_t right = width > w->width - x ? w->width : x + width;
  const uint32_t bottom = height > w->height - y ? w->height : y + height;
  if (w->damage[2] == 0) {
    w->damage[0] = x, w->damage[1] = y, w->damage[2] = right, w->damage[3] = bottom;
  } else {
    if (x < w->damage[0]) w->damage[0] = x;
    if (y < w->damage[1]) w->damage[1] = y;
    if (right > w->damage[2]) w->damage[2] = right;
    if (bottom > w->damage[3]) w->damage[3] = bottom;
  }
  dolly_kernel_wake();
}

static size_t state_line(const window *w, char *line, size_t capacity) {
  const int length = snprintf(line, capacity, "%llu %u %u %s %s\n", (unsigned long long)w->id,
                              w->width, w->height, w->kind, w->title);
  return length < 0 ? 0 : (size_t)length < capacity ? (size_t)length : capacity - 1;
}

static int resize(window *w, uint32_t width, uint32_t height) {
  if (width == 0 || height == 0 || width > 65535 || height > 65535) return -EINVAL;
  char path[64];
  path_of(path, sizeof(path), w->id, "frame");
  /* The new size's pixels start black: the old ones are another shape. */
  if (truncate(path, 0) != 0 || truncate(path, (off_t)width * height * 4) != 0) return -errno;
  w->width = width;
  w->height = height;
  w->changed = 1;
  w->damage[2] = 0;
  damage(w, 0, 0, width, height);
  return 0;
}

/* One command line, without its newline. */
static int command(window *w, char *line) {
  unsigned x, y, width, height;
  char end;
  if (strncmp(line, "title ", 6) == 0) {
    size_t length = 0;
    /* A control byte would end the manager's line or steer a terminal that prints it. */
    for (const char *byte = line + 6; *byte != 0 && length < TITLE_BYTES - 1; ++byte) {
      w->title[length++] = (unsigned char)*byte < ' ' || *byte == 0x7f ? '?' : *byte;
    }
    w->title[length] = 0;
    w->changed = 1;
    dolly_kernel_wake();
    return 0;
  }
  if (strncmp(line, "kind ", 5) == 0) {
    /* One word of letters: the manager's line has its fields apart by spaces. */
    const size_t length = strlen(line + 5);
    if (length == 0 || length >= KIND_BYTES) return -EINVAL;
    for (size_t index = 0; index < length; ++index) {
      if (line[5 + index] < 'a' || line[5 + index] > 'z') return -EINVAL;
    }
    memcpy(w->kind, line + 5, length + 1);
    w->changed = 1;
    dolly_kernel_wake();
    return 0;
  }
  if (sscanf(line, "size %u %u%c", &width, &height, &end) == 2) return resize(w, width, height);
  if (sscanf(line, "damage %u %u %u %u%c", &x, &y, &width, &height, &end) == 4) {
    damage(w, x, y, width, height);
    return 0;
  }
  return -EINVAL;
}

static int64_t ctl_send(dolly_kernel_socket *socket, const unsigned char *bytes, size_t size, int wait) {
  window *w = (window *)socket;
  (void)wait;
  for (size_t index = 0; index < size; ++index) {
    if (bytes[index] != '\n') {
      if (w->line_length == LINE_BYTES - 1) {
        w->line_length = 0;
        return -EINVAL;
      }
      w->line[w->line_length++] = (char)bytes[index];
      continue;
    }
    w->line[w->line_length] = 0;
    w->line_length = 0;
    const int status = command(w, w->line);
    if (status != 0) return status;
  }
  return (int64_t)size;
}

static int64_t ctl_receive(dolly_kernel_socket *socket, unsigned char *bytes, size_t size, int wait) {
  char line[STATE_BYTES];
  (void)wait;
  const size_t length = state_line((window *)socket, line, sizeof(line));
  const size_t count = length < size ? length : size;
  memcpy(bytes, line, count);
  return (int64_t)count;
}

static uint16_t ctl_poll(const dolly_kernel_socket *socket, uint16_t requested) {
  (void)socket;
  return requested & (DOLLY_PROCESS_POLL_READ | DOLLY_PROCESS_POLL_WRITE);
}

/* The window's last descriptor closed: its files go, and the manager is told. */
static void ctl_close(dolly_kernel_socket *socket) {
  window *w = (window *)socket, **link = &windows;
  while (*link != w) link = &(*link)->next;
  *link = w->next;
  char path[64];
  static const char *const names[] = {"frame", "events", "ctl"};
  for (size_t index = 0; index < sizeof(names) / sizeof(*names); ++index) {
    path_of(path, sizeof(path), w->id, names[index]);
    unlink(path);
  }
  path_of(path, sizeof(path), w->id, "");
  rmdir(path);
  dolly_kernel_socket_release(w->events[0]);
  dolly_kernel_socket_release(w->events[1]);
  if (manager.descriptors != 0 && w->announced) {
    uint64_t *grown = realloc(gone, (gone_count + 1) * sizeof(*gone));
    if (grown != NULL) {
      gone = grown;
      gone[gone_count++] = w->id;
    }
  }
  free(w);
  dolly_kernel_wake();
}

static window *window_new(int *status) {
  window *w = calloc(1, sizeof(*w));
  if (w == NULL) {
    *status = -ENOMEM;
    return NULL;
  }
  w->ctl = (dolly_kernel_socket){&ctl_kind, 1, 0};
  w->id = ++last_window;
  memcpy(w->kind, "normal", sizeof("normal"));
  char path[64];
  path_of(path, sizeof(path), w->id, "");
  *status = mkdir(path, 0755) == 0 ? dolly_kernel_pipe_open(w->events) : -errno;
  if (*status != 0) {
    free(w);
    return NULL;
  }
  path_of(path, sizeof(path), w->id, "ctl");
  *status = make_file(path, &w->ctl_node);
  path_of(path, sizeof(path), w->id, "events");
  if (*status == 0) *status = make_file(path, &w->events_node);
  path_of(path, sizeof(path), w->id, "frame");
  if (*status == 0) *status = make_file(path, NULL);
  window **last = &windows;
  while (*last != NULL) last = &(*last)->next;
  *last = w;
  if (*status == 0) *status = resize(w, 1, 1);
  if (*status == 0) return w;
  ctl_close(&w->ctl);
  return NULL;
}

/* The manager's lines: what changed since it last read, a window's changes
 * merged into one line each. */
static int64_t manager_receive(dolly_kernel_socket *socket, unsigned char *bytes, size_t size, int wait) {
  size_t length = 0;
  char line[STATE_BYTES + 16];
  (void)socket;
  if (size < sizeof(line)) return -EINVAL;
  while (gone_count != 0 && size - length >= sizeof(line)) {
    length += (size_t)snprintf((char *)bytes + length, sizeof(line), "gone %llu\n",
                               (unsigned long long)gone[--gone_count]);
  }
  for (window *w = windows; w != NULL && size - length >= sizeof(line); w = w->next) {
    if (!w->announced || w->changed) {
      memcpy(bytes + length, w->announced ? "ctl " : "new ", 4);
      length += 4 + state_line(w, (char *)bytes + length + 4, STATE_BYTES);
      w->announced = 1;
      w->changed = 0;
    }
    if (w->raise && size - length >= sizeof(line)) {
      length += (size_t)snprintf((char *)bytes + length, sizeof(line), "raise %llu\n", (unsigned long long)w->id);
      w->raise = 0;
    }
    if (w->damage[2] != 0 && size - length >= sizeof(line)) {
      length += (size_t)snprintf((char *)bytes + length, sizeof(line), "damage %llu %u %u %u %u\n",
                                 (unsigned long long)w->id, w->damage[0], w->damage[1],
                                 w->damage[2] - w->damage[0], w->damage[3] - w->damage[1]);
      w->damage[2] = 0;
    }
  }
  if (length != 0) return (int64_t)length;
  return wait && !manager.nonblocking ? DOLLY_PROCESS_DISPATCH_DEFERRED : -EAGAIN;
}

static uint16_t manager_poll(const dolly_kernel_socket *socket, uint16_t requested) {
  (void)socket;
  int pending = gone_count != 0;
  for (const window *w = windows; w != NULL && !pending; w = w->next) {
    pending = !w->announced || w->changed || w->raise || w->damage[2] != 0;
  }
  return pending ? requested & DOLLY_PROCESS_POLL_READ : 0;
}

static int64_t manager_send(dolly_kernel_socket *socket, const unsigned char *bytes, size_t size, int wait) {
  (void)socket, (void)bytes, (void)size, (void)wait;
  return -EBADF;
}

/* The manager went: a new one is told of every window. */
static void manager_close(dolly_kernel_socket *socket) {
  (void)socket;
  free(gone);
  gone = NULL;
  gone_count = 0;
  for (window *w = windows; w != NULL; w = w->next) w->announced = 0;
}

static const dolly_kernel_socket_kind ctl_kind = {
    DOLLY_PROCESS_FILE_CHARACTER_DEVICE, DOLLY_PROCESS_FD_STATUS_READ | DOLLY_PROCESS_FD_STATUS_WRITE,
    ctl_close, ctl_receive, ctl_send, ctl_poll, NULL};
static const dolly_kernel_socket_kind manager_kind = {
    DOLLY_PROCESS_FILE_CHARACTER_DEVICE, DOLLY_PROCESS_FD_STATUS_READ,
    manager_close, manager_receive, manager_send, manager_poll, NULL};

/* A program's requests of the manager about one window, as lines. A window gone takes them
 * nowhere. */
typedef struct {
  dolly_kernel_socket base;
  uint64_t id;
  char line[16];
  size_t line_length;
} requests;

static int64_t requests_send(dolly_kernel_socket *socket, const unsigned char *bytes, size_t size, int wait) {
  requests *r = (requests *)socket;
  (void)wait;
  for (size_t index = 0; index < size; ++index) {
    if (bytes[index] != '\n') {
      if (r->line_length == sizeof(r->line) - 1) return r->line_length = 0, -EINVAL;
      r->line[r->line_length++] = (char)bytes[index];
      continue;
    }
    r->line[r->line_length] = 0;
    r->line_length = 0;
    if (strcmp(r->line, "raise") != 0) return -EINVAL;
    for (window *w = windows; w != NULL; w = w->next) {
      if (w->id == r->id) w->raise = 1;
    }
    dolly_kernel_wake();
  }
  return (int64_t)size;
}

static int64_t requests_receive(dolly_kernel_socket *socket, unsigned char *bytes, size_t size, int wait) {
  (void)socket, (void)bytes, (void)size, (void)wait;
  return -EBADF;
}

static uint16_t requests_poll(const dolly_kernel_socket *socket, uint16_t requested) {
  (void)socket;
  return requested & DOLLY_PROCESS_POLL_WRITE;
}

static void requests_close(dolly_kernel_socket *socket) { free(socket); }

static const dolly_kernel_socket_kind requests_kind = {
    DOLLY_PROCESS_FILE_CHARACTER_DEVICE, DOLLY_PROCESS_FD_STATUS_WRITE,
    requests_close, requests_receive, requests_send, requests_poll, NULL};

static int requests_open(const window *w, dolly_kernel_socket **stream) {
  requests *r = calloc(1, sizeof(*r));
  if (r == NULL) return -ENOMEM;
  r->base = (dolly_kernel_socket){&requests_kind, 1, 0};
  r->id = w->id;
  *stream = &r->base;
  return 1;
}

/* A window's state once, in a pipe without a writer. */
static int state_snapshot(const window *w, dolly_kernel_socket **stream) {
  dolly_kernel_socket *ends[2];
  const int made = dolly_kernel_pipe_open(ends);
  if (made != 0) return made;
  char line[STATE_BYTES];
  ends[1]->kind->send(ends[1], (const unsigned char *)line, state_line(w, line, sizeof(line)), 0);
  dolly_kernel_socket_release(ends[1]);
  *stream = ends[0];
  return 1;
}

int dolly_window_open(int kernel_fd, uint32_t flags, dolly_kernel_socket **stream) {
  struct stat opened;
  *stream = NULL;
  if (new_node == 0 || fstat(kernel_fd, &opened) != 0) return 0;
  const uint32_t access = flags & (DOLLY_PROCESS_OPEN_READ | DOLLY_PROCESS_OPEN_WRITE);
  if (opened.st_ino == new_node) {
    int status;
    window *w = window_new(&status);
    if (w == NULL) return status;
    *stream = &w->ctl;
    return 1;
  }
  if (opened.st_ino == manager_node) {
    if (manager.descriptors != 0) return -EBUSY;
    if (access != DOLLY_PROCESS_OPEN_READ) return -EINVAL;
    manager_close(&manager);
    manager.nonblocking = 0;
    ++manager.descriptors;
    *stream = &manager;
    return 1;
  }
  for (window *w = windows; w != NULL; w = w->next) {
    if (opened.st_ino == w->ctl_node) {
      if (access == DOLLY_PROCESS_OPEN_WRITE) return requests_open(w, stream);
      return access == DOLLY_PROCESS_OPEN_READ ? state_snapshot(w, stream) : -EINVAL;
    }
    if (opened.st_ino != w->events_node) continue;
    /* Read by the window's program, written by the manager. */
    if (access != DOLLY_PROCESS_OPEN_READ && access != DOLLY_PROCESS_OPEN_WRITE) return -EINVAL;
    *stream = w->events[access == DOLLY_PROCESS_OPEN_WRITE];
    ++(*stream)->descriptors;
    return 1;
  }
  return 0;
}
