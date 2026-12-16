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
//   /dev/win/space    opened, a new window space, /dev/win/sN (N rising), with
//                     the same files as /dev/win (`new`, `wm`, a directory per
//                     window) but `scanout`, which is the display's: a program
//                     runs its children in it (DOLLY_WINDOWS=/dev/win/sN) and
//                     manages it, composing them into its own window. The
//                     descriptor is the space's handle; read, its path, once.
//                     Closed, each window of the space is told CLOSE, and the
//                     space goes with its last window.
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
  struct space *space;
  struct window *next;
} window;

/* A window space: /dev/win itself (`root`), or /dev/win/sN, made by opening /dev/win/space and kept
 * while that handle is open. */
typedef struct space {
  dolly_kernel_socket manager; /* First: its manager's file, as the descriptor table names it. */
  dolly_kernel_socket handle; /* A made space's. */
  uint64_t number; /* 0: /dev/win itself. */
  int held, told; /* A made space's handle is open; its path was read. */
  ino_t new_node, manager_node;
  window *windows;
  uint64_t *gone; /* Windows gone that its manager has not been told of. */
  size_t gone_count;
  struct space *next;
} space;

static uint64_t last_window, last_space;
static ino_t space_node;
static const dolly_kernel_socket_kind ctl_kind, manager_kind, handle_kind;
static space root = {.manager = {&manager_kind, 0, 0}};
static space *spaces = &root;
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

/* The space's directory, and in it a file or a window's directory or file. */
static void space_path(char *path, size_t capacity, const space *s, const char *name) {
  if (s->number == 0) snprintf(path, capacity, "/dev/win%s%s", name[0] ? "/" : "", name);
  else snprintf(path, capacity, "/dev/win/s%llu%s%s", (unsigned long long)s->number, name[0] ? "/" : "", name);
}

static void path_of(char *path, size_t capacity, const window *w, const char *name) {
  char window_name[48];
  snprintf(window_name, sizeof(window_name), "%llu%s%s", (unsigned long long)w->id, name[0] ? "/" : "", name);
  space_path(path, capacity, w->space, window_name);
}

/* The space's `new` and `wm`, in its directory. */
static int space_files(space *s) {
  char path[64];
  space_path(path, sizeof(path), s, "new");
  int status = make_file(path, &s->new_node);
  space_path(path, sizeof(path), s, "wm");
  return status != 0 ? status : make_file(path, &s->manager_node);
}

int dolly_windows_boot(void) {
  int status = dolly_kernel_make_device("/dev/win", 1, NULL);
  if (status == 0) status = space_files(&root);
  return status != 0 ? status : make_file("/dev/win/space", &space_node);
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
  path_of(path, sizeof(path), w, "frame");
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
  path_of(path, sizeof(path), w, "frame");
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

/* A made space with no handle, no window and no manager: its files go. */
static void space_end(space *s) {
  if (s == &root || s->held || s->windows != NULL || s->manager.descriptors != 0) return;
  space **link = &spaces;
  while (*link != s) link = &(*link)->next;
  *link = s->next;
  char path[64];
  space_path(path, sizeof(path), s, "new");
  unlink(path);
  space_path(path, sizeof(path), s, "wm");
  unlink(path);
  space_path(path, sizeof(path), s, "");
  rmdir(path);
  free(s->gone);
  free(s);
}

/* The window's last descriptor closed: its files go, and the manager is told. */
static void ctl_close(dolly_kernel_socket *socket) {
  window *w = (window *)socket, **link = &w->space->windows;
  space *s = w->space;
  if (w->id == scanout_id) scanout_id = 0;
  while (*link != w) link = &(*link)->next;
  *link = w->next;
  char path[64];
  static const char *const names[] = {"frame", "events", "ctl"};
  for (size_t index = 0; index < sizeof(names) / sizeof(*names); ++index) {
    path_of(path, sizeof(path), w, names[index]);
    unlink(path);
  }
  path_of(path, sizeof(path), w, "");
  rmdir(path);
  dolly_kernel_socket_release(w->events[0]);
  dolly_kernel_socket_release(w->events[1]);
  if (s->manager.descriptors != 0 && w->announced) {
    uint64_t *grown = realloc(s->gone, (s->gone_count + 1) * sizeof(*s->gone));
    if (grown != NULL) {
      s->gone = grown;
      s->gone[s->gone_count++] = w->id;
    }
  }
  free(w);
  space_end(s);
  dolly_kernel_wake();
}

static window *window_new(space *s, int *status) {
  window *w = calloc(1, sizeof(*w));
  if (w == NULL) {
    *status = -ENOMEM;
    return NULL;
  }
  w->ctl = (dolly_kernel_socket){&ctl_kind, 1, 0};
  w->id = ++last_window;
  w->space = s;
  memcpy(w->cursor, "default", sizeof("default"));
  char path[64];
  path_of(path, sizeof(path), w, "");
  *status = mkdir(path, 0755) == 0 ? dolly_kernel_pipe_open(w->events) : -errno;
  if (*status != 0) {
    free(w);
    return NULL;
  }
  path_of(path, sizeof(path), w, "ctl");
  *status = make_file(path, &w->ctl_node);
  path_of(path, sizeof(path), w, "events");
  if (*status == 0) *status = make_file(path, &w->events_node);
  path_of(path, sizeof(path), w, "frame");
  if (*status == 0) *status = make_file(path, NULL);
  window **last = &s->windows;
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
  space *s = (space *)socket;
  size_t length = 0;
  char line[STATE_BYTES + 16];
  if (size < sizeof(line)) return -EINVAL;
  while (s->gone_count != 0 && size - length >= sizeof(line)) {
    length += (size_t)snprintf((char *)bytes + length, sizeof(line), "gone %llu\n",
                               (unsigned long long)s->gone[--s->gone_count]);
  }
  for (window *w = s->windows; w != NULL && size - length >= sizeof(line); w = w->next) {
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
  return wait && !s->manager.nonblocking ? DOLLY_PROCESS_DISPATCH_DEFERRED : -EAGAIN;
}

static uint16_t manager_poll(const dolly_kernel_socket *socket, uint16_t requested) {
  const space *s = (const space *)socket;
  int pending = s->gone_count != 0;
  for (const window *w = s->windows; w != NULL && !pending; w = w->next) {
    pending = !w->announced || w->changed || w->damage[2] != 0;
  }
  return pending ? requested & DOLLY_PROCESS_POLL_READ : 0;
}

static void manager_pid(int pid, int argument) {
  (void)argument;
  scanout_pid = pid;
}

/* The manager's one line, "scanout ID" (0: none), whole in one write: the root space's, whose
 * manager holds the display. */
static int64_t manager_send(dolly_kernel_socket *socket, const unsigned char *bytes, size_t size, int wait) {
  char line[64];
  unsigned long long id;
  char end;
  (void)wait;
  if (socket != &root.manager || size == 0 || size >= sizeof(line)) return -EINVAL;
  memcpy(line, bytes, size);
  line[size] = 0;
  if (sscanf(line, "scanout %llu%c", &id, &end) != 2 || end != '\n') return -EINVAL;
  scanout_id = 0;
  if (id == 0) return (int64_t)size;
  window *w = root.windows;
  while (w != NULL && w->id != id) w = w->next;
  if (w == NULL) return -ENOENT;
  dolly_kernel_socket_holders(socket, 0, manager_pid, 0);
  scanout_id = id;
  scanout_rows[0] = 0, scanout_rows[1] = w->height; /* Both buffers whole at first. */
  const int status = scan_out(w, 0, w->height);
  return status != 0 ? status : (int64_t)size;
}

/* No manager: the next one is told of every window. */
static void manager_reset(space *s) {
  if (s == &root) scanout_id = 0;
  free(s->gone);
  s->gone = NULL;
  s->gone_count = 0;
  for (window *w = s->windows; w != NULL; w = w->next) w->announced = 0;
}

/* The manager went: a made space with nothing else goes with it. */
static void manager_close(dolly_kernel_socket *socket) {
  manager_reset((space *)socket);
  space_end((space *)socket);
}

/* A made space's handle: read, its path, once; closed, each of its windows is told CLOSE (a record
 * of type 64 in its events), and the space goes with its last window. */
static space *handle_space(const dolly_kernel_socket *socket) {
  return (space *)((char *)socket - offsetof(space, handle));
}

static int64_t handle_receive(dolly_kernel_socket *socket, unsigned char *bytes, size_t size, int wait) {
  space *s = handle_space(socket);
  char path[64];
  (void)wait;
  if (s->told) return 0;
  space_path(path, sizeof(path), s, "");
  const size_t length = strlen(path);
  if (size <= length) return -EINVAL;
  memcpy(bytes, path, length);
  bytes[length] = '\n';
  s->told = 1;
  return (int64_t)length + 1;
}

static int64_t handle_send(dolly_kernel_socket *socket, const unsigned char *bytes, size_t size, int wait) {
  (void)socket, (void)bytes, (void)size, (void)wait;
  return -EBADF;
}

static uint16_t handle_poll(const dolly_kernel_socket *socket, uint16_t requested) {
  (void)socket;
  return requested & DOLLY_PROCESS_POLL_READ;
}

static void handle_close(dolly_kernel_socket *socket) {
  space *s = handle_space(socket);
  unsigned char close_record[128] = {64};
  s->held = 0;
  for (window *w = s->windows; w != NULL; w = w->next) {
    (void)w->events[1]->kind->send(w->events[1], close_record, sizeof(close_record), 0);
  }
  space_end(s);
  dolly_kernel_wake();
}

static int space_new(dolly_kernel_socket **stream) {
  space *s = calloc(1, sizeof(*s));
  if (s == NULL) return -ENOMEM;
  s->manager = (dolly_kernel_socket){&manager_kind, 0, 0};
  s->handle = (dolly_kernel_socket){&handle_kind, 1, 0};
  s->number = ++last_space;
  s->held = 1;
  char path[64];
  space_path(path, sizeof(path), s, "");
  int status = mkdir(path, 0755) == 0 ? space_files(s) : -errno;
  if (status != 0) {
    free(s);
    return status;
  }
  s->next = spaces;
  spaces = s;
  *stream = &s->handle;
  return 1;
}

static const dolly_kernel_socket_kind ctl_kind = {
    DOLLY_PROCESS_FILE_CHARACTER_DEVICE, DOLLY_PROCESS_FD_STATUS_READ | DOLLY_PROCESS_FD_STATUS_WRITE,
    ctl_close, ctl_receive, ctl_send, ctl_poll, NULL};
static const dolly_kernel_socket_kind manager_kind = {
    DOLLY_PROCESS_FILE_CHARACTER_DEVICE, DOLLY_PROCESS_FD_STATUS_READ | DOLLY_PROCESS_FD_STATUS_WRITE,
    manager_close, manager_receive, manager_send, manager_poll, NULL};
static const dolly_kernel_socket_kind handle_kind = {
    DOLLY_PROCESS_FILE_CHARACTER_DEVICE, DOLLY_PROCESS_FD_STATUS_READ,
    handle_close, handle_receive, handle_send, handle_poll, NULL};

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
  if (root.new_node == 0 || fstat(kernel_fd, &opened) != 0) return 0;
  const uint32_t access = flags & (DOLLY_PROCESS_OPEN_READ | DOLLY_PROCESS_OPEN_WRITE);
  if (opened.st_ino == space_node) return space_new(stream);
  for (space *s = spaces; s != NULL; s = s->next) {
    if (opened.st_ino == s->new_node) {
      if (s != &root && !s->held) return -ENOENT; /* Its maker closed it: it goes with its windows. */
      int status;
      window *w = window_new(s, &status);
      if (w == NULL) return status;
      *stream = &w->ctl;
      return 1;
    }
    if (opened.st_ino == s->manager_node) {
      if (s->manager.descriptors != 0) return -EBUSY;
      if (!(access & DOLLY_PROCESS_OPEN_READ)) return -EINVAL;
      manager_reset(s);
      s->manager.nonblocking = 0;
      ++s->manager.descriptors;
      *stream = &s->manager;
      return 1;
    }
    for (window *w = s->windows; w != NULL; w = w->next) {
      if (opened.st_ino == w->ctl_node) return state_snapshot(w, stream);
      if (opened.st_ino != w->events_node) continue;
      /* Read by the window's program, written by the manager. */
      if (access != DOLLY_PROCESS_OPEN_READ && access != DOLLY_PROCESS_OPEN_WRITE) return -EINVAL;
      *stream = w->events[access == DOLLY_PROCESS_OPEN_WRITE];
      ++(*stream)->descriptors;
      return 1;
    }
  }
  return 0;
}
