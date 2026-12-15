// Windows as files (docs/display.md). The kernel keeps what a window is and
// its window manager, a program, does everything else: placement, focus,
// decorations, composing the windows and routing input to them.
//
//   /dev/win/new      opened, a new window; the descriptor is its ctl, and the
//                     window lasts while one is open. Written: lines "title
//                     TEXT", "size WIDTH HEIGHT", "damage X Y WIDTH HEIGHT",
//                     "fill 0|1" (asks for the screen's size), "cursor
//                     WORD" (display@0's name of the pointer's shape over it)
//                     and "surface HANDLE" (the pixels are that gpu@0 buffer,
//                     which the manager imports; 0, the frame file), the last
//                     three stored for the manager and given no meaning here.
//                     Read: the state line "ID WIDTH HEIGHT FILL CURSOR
//                     SURFACE TITLE".
//   /dev/win/ID/frame the pixels, a file of WIDTH*HEIGHT*4 bytes: RGBA rows top
//                     to bottom, which the program writes and the manager reads.
//   /dev/win/ID/events  a pipe of input@0's 128-byte records, which the manager
//                     writes (opened for writing) and the program reads.
//   /dev/win/ID/ctl   opened, the state line once, as /proc/processes is read.
//   /dev/win/wm       opened by one process at a time, the manager: read, lines
//                     "new ID W H FILL CURSOR SURFACE TITLE", "ctl ID W H FILL
//                     CURSOR SURFACE TITLE", "damage ID X Y W H" and "gone ID", each window's
//                     changes merged until read. Written, "scanout ID": while
//                     the manager's display lease is shown at the window's
//                     size, the kernel presents each damage of the window
//                     itself, with no copy through the manager, until the
//                     window resizes or goes, the manager goes, or "scanout 0"
//                     (EINVAL where the lease is not at that size).
#include "process-kernel.h"

#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

enum { TITLE_BYTES = 256, CURSOR_BYTES = 16, LINE_BYTES = 512, STATE_BYTES = 344 };

typedef struct window {
  dolly_kernel_socket ctl; /* First: the descriptor table names it. */
  uint64_t id;
  uint32_t width, height;
  char title[TITLE_BYTES];
  char cursor[CURSOR_BYTES];
  unsigned char fill;
  uint64_t surface;
  char line[LINE_BYTES]; /* A command not yet ended by its newline. */
  size_t line_length;
  ino_t ctl_node, events_node;
  dolly_kernel_socket *events[2]; /* The pipe's reader and writer, held by the kernel. */
  /* What the manager has not read: the window itself, its state, the union of its damage. */
  unsigned char announced, changed;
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
/* The window the manager's display shows alone, presented here at each damage; its rows the last
 * presented, which the display's other buffer lacks. */
static uint64_t scanout_id;
static int scanout_pid;
static uint32_t scanout_rows[2];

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

/* The window's rows from top to bottom, and the last ones presented, into the display's next
 * buffer, which is then shown: 0, or EINVAL where the display is not the manager's at the window's
 * size, which ends the scanout. */
static int scan_out(window *w, uint32_t top, uint32_t bottom) {
  unsigned char *pixels = dolly_display_scanout_buffer(scanout_pid, w->width, w->height);
  if (pixels == NULL) {
    scanout_id = 0;
    return -EINVAL;
  }
  const uint32_t from = top < scanout_rows[0] ? top : scanout_rows[0];
  const uint32_t to = bottom > scanout_rows[1] ? bottom : scanout_rows[1];
  char path[64];
  path_of(path, sizeof(path), w->id, "frame");
  const int file = open(path, O_RDONLY);
  const size_t row = (size_t)w->width * 4;
  if (file >= 0) {
    (void)pread(file, pixels + from * row, (to - from) * row, (off_t)(from * row));
    close(file);
  }
  scanout_rows[0] = top, scanout_rows[1] = bottom;
  dolly_display_scanout_present(scanout_pid);
  return 0;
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
  if (w->id == scanout_id) (void)scan_out(w, y, bottom);
  dolly_kernel_wake();
}

static size_t state_line(const window *w, char *line, size_t capacity) {
  const int length = snprintf(line, capacity, "%llu %u %u %u %s %llu %s\n", (unsigned long long)w->id,
                              w->width, w->height, w->fill, w->cursor, (unsigned long long)w->surface, w->title);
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
  if (w->id == scanout_id) scanout_id = 0; /* Another size: the manager asks again. */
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
  if (sscanf(line, "size %u %u%c", &width, &height, &end) == 2) return resize(w, width, height);
  if (sscanf(line, "fill %u%c", &x, &end) == 1 && x <= 1) {
    w->fill = (unsigned char)x;
    w->changed = 1;
    dolly_kernel_wake();
    return 0;
  }
  if (strncmp(line, "cursor ", 7) == 0) {
    const size_t length = strlen(line + 7);
    if (length == 0 || length >= CURSOR_BYTES || strspn(line + 7, "abcdefghijklmnopqrstuvwxyz-") != length) return -EINVAL;
    memcpy(w->cursor, line + 7, length + 1);
    w->changed = 1;
    dolly_kernel_wake();
    return 0;
  }
  unsigned long long handle;
  if (sscanf(line, "surface %llu%c", &handle, &end) == 1) {
    w->surface = handle;
    w->changed = 1;
    dolly_kernel_wake();
    return 0;
  }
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
  if (w->id == scanout_id) scanout_id = 0;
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
  memcpy(w->cursor, "default", sizeof("default"));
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
    pending = !w->announced || w->changed || w->damage[2] != 0;
  }
  return pending ? requested & DOLLY_PROCESS_POLL_READ : 0;
}

static void manager_pid(int pid, int argument) {
  (void)argument;
  scanout_pid = pid;
}

/* The manager's one line, "scanout ID" (0: none), whole in one write. */
static int64_t manager_send(dolly_kernel_socket *socket, const unsigned char *bytes, size_t size, int wait) {
  char line[64];
  unsigned long long id;
  char end;
  (void)wait;
  if (size == 0 || size >= sizeof(line)) return -EINVAL;
  memcpy(line, bytes, size);
  line[size] = 0;
  if (sscanf(line, "scanout %llu%c", &id, &end) != 2 || end != '\n') return -EINVAL;
  scanout_id = 0;
  if (id == 0) return (int64_t)size;
  window *w = windows;
  while (w != NULL && w->id != id) w = w->next;
  if (w == NULL) return -ENOENT;
  dolly_kernel_socket_holders(socket, 0, manager_pid, 0);
  scanout_id = id;
  scanout_rows[0] = 0, scanout_rows[1] = w->height; /* Both buffers whole at first. */
  const int status = scan_out(w, 0, w->height);
  return status != 0 ? status : (int64_t)size;
}

/* The manager went: a new one is told of every window. */
static void manager_close(dolly_kernel_socket *socket) {
  (void)socket;
  scanout_id = 0;
  free(gone);
  gone = NULL;
  gone_count = 0;
  for (window *w = windows; w != NULL; w = w->next) w->announced = 0;
}

static const dolly_kernel_socket_kind ctl_kind = {
    DOLLY_PROCESS_FILE_CHARACTER_DEVICE, DOLLY_PROCESS_FD_STATUS_READ | DOLLY_PROCESS_FD_STATUS_WRITE,
    ctl_close, ctl_receive, ctl_send, ctl_poll, NULL};
static const dolly_kernel_socket_kind manager_kind = {
    DOLLY_PROCESS_FILE_CHARACTER_DEVICE, DOLLY_PROCESS_FD_STATUS_READ | DOLLY_PROCESS_FD_STATUS_WRITE,
    manager_close, manager_receive, manager_send, manager_poll, NULL};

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
    if (!(access & DOLLY_PROCESS_OPEN_READ)) return -EINVAL;
    manager_close(&manager);
    manager.nonblocking = 0;
    ++manager.descriptors;
    *stream = &manager;
    return 1;
  }
  for (window *w = windows; w != NULL; w = w->next) {
    if (opened.st_ino == w->ctl_node) return state_snapshot(w, stream);
    if (opened.st_ino != w->events_node) continue;
    /* Read by the window's program, written by the manager. */
    if (access != DOLLY_PROCESS_OPEN_READ && access != DOLLY_PROCESS_OPEN_WRITE) return -EINVAL;
    *stream = w->events[access == DOLLY_PROCESS_OPEN_WRITE];
    ++(*stream)->descriptors;
    return 1;
  }
  return 0;
}
