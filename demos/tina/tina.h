/* tina for C and C++: Dolly's library for programs, the client of aretha@0's windows
 * (<dolly/aretha.h>) and of /dev/clip. The mirror of the Mojo side's tina/windows.mojo (space,
 * Window, read_records) and tina/clip.mojo, the same files and the same records
 * (demos/tina/tina.test.mjs pins the two). Header only; each call returns 0 or a count, or -1 with
 * errno, as libc does. A program waits for its records with poll on `events`. */
#ifndef TINA_H
#define TINA_H
#include <dolly/aretha.h>
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

typedef struct {
  int ctl, frame, events;
  uint64_t id;
  uint32_t width, height;
} tina_window;

/* The space a program's windows go to: the one its manager names, else the root. */
static inline const char *tina_space(void) {
  const char *space = getenv(DOLLY_ARETHA_SPACE_VARIABLE);
  return space != NULL && space[0] != 0 ? space : DOLLY_ARETHA_ROOT;
}

/* A window whose cursor is this asks its manager to hold the pointer (a game's aim): while it is
 * focused, its pointer's moves come as MOTION records and CAPTURE says when the page let go. */
#define TINA_CAPTURED "captured"

/* A ctl line, without its newline (`title TEXT`, `size W H`, `damage X Y W H`, `fill 0|1`,
 * `cursor WORD`); EINVAL where the kernel does not know it. */
static inline int tina_window_command(tina_window *window, const char *line) {
  return dprintf(window->ctl, "%s\n", line) < 0 ? -1 : 0;
}

static inline void tina_window_close(tina_window *window);

/* A new window of the size (1 to DOLLY_ARETHA_SIZE_LIMIT) and title, in the program's space. */
static inline int tina_window_open(tina_window *window, const char *title, uint32_t width, uint32_t height) {
  char path[256], state[DOLLY_ARETHA_STATE_SIZE + 1];
  window->ctl = window->frame = window->events = -1;
  snprintf(path, sizeof(path), "%s/new", tina_space());
  window->ctl = open(path, O_RDWR | O_CLOEXEC);
  if (window->ctl < 0) return -1;
  ssize_t length = -1;
  if (dprintf(window->ctl, "title %s\nsize %u %u\n", title, width, height) >= 0) length = read(window->ctl, state, sizeof(state) - 1);
  if (length > 0) {
    state[length] = 0;
    window->id = strtoull(state, NULL, 10);
    window->width = width, window->height = height;
    snprintf(path, sizeof(path), "%s/%llu/frame", tina_space(), (unsigned long long)window->id);
    window->frame = open(path, O_RDWR | O_CLOEXEC);
    snprintf(path, sizeof(path), "%s/%llu/events", tina_space(), (unsigned long long)window->id);
    window->events = open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC);
    if (window->frame >= 0 && window->events >= 0) return 0;
  }
  const int error = length == 0 ? EIO : errno;
  tina_window_close(window);
  errno = error;
  return -1;
}

/* The window at another size; its pixels black and all of it damaged. */
static inline int tina_window_resize(tina_window *window, uint32_t width, uint32_t height) {
  if (dprintf(window->ctl, "size %u %u\n", width, height) < 0) return -1;
  window->width = width, window->height = height;
  return 0;
}

/* `rows` rows of RGBA pixels (red in the low byte), the window's width each, from row `top`. */
static inline int tina_window_rows(tina_window *window, uint32_t top, uint32_t rows, const uint32_t *pixels) {
  const size_t size = (size_t)rows * window->width * 4;
  return pwrite(window->frame, pixels, size, (off_t)top * window->width * 4) == (ssize_t)size ? 0 : -1;
}

/* The rectangle's pixels changed: the manager shows them. */
static inline int tina_window_damage(tina_window *window, uint32_t x, uint32_t y, uint32_t width, uint32_t height) {
  return dprintf(window->ctl, "damage %u %u %u %u\n", x, y, width, height) < 0 ? -1 : 0;
}

/* The records that came, up to `capacity`: their count, 0 where none did (without waiting). */
static inline int tina_window_read(tina_window *window, dolly_aretha_record *records, int capacity) {
  const ssize_t length = read(window->events, records, (size_t)capacity * sizeof(*records));
  if (length < 0) return errno == EAGAIN ? 0 : -1;
  return (int)(length / (ssize_t)sizeof(*records));
}

static inline void tina_window_close(tina_window *window) {
  if (window->events >= 0) close(window->events);
  if (window->frame >= 0) close(window->frame);
  if (window->ctl >= 0) close(window->ctl);
  window->ctl = window->frame = window->events = -1;
}

/* Dolly's clipboard, text: its length read into `text` (at most `capacity`), or -1. */
static inline long tina_clip_read(char *text, size_t capacity) {
  const int file = open("/dev/clip", O_RDONLY | O_CLOEXEC);
  if (file < 0) return -1;
  size_t length = 0;
  for (ssize_t got; length < capacity && (got = read(file, text + length, capacity - length)) > 0;) length += (size_t)got;
  close(file);
  return (long)length;
}

/* The text the clipboard's (EFBIG past its 262,144 bytes). */
static inline int tina_clip_write(const char *text, size_t length) {
  const int file = open("/dev/clip", O_WRONLY | O_CLOEXEC);
  if (file < 0) return -1;
  size_t written = 0;
  for (ssize_t put; written < length && (put = write(file, text + written, length - written)) > 0;) written += (size_t)put;
  const int error = errno;
  close(file);
  errno = error;
  return written == length ? 0 : -1;
}

#endif
