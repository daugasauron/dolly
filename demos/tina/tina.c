/* tina's C side (tina.h): aretha@0's client. Its object carries the module's record, so a program
 * that opens a window through tina, in C or Mojo, records aretha@0 without naming it. SDL's driver
 * carries tina compiled with TINA_NO_RECORD: most SDL programs run on X, and their images would
 * declare a window system they do not use. */
#include "tina.h"
#include <dolly/aretha-abi.h>
#include <dolly/host.h>
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#ifndef TINA_NO_RECORD
DOLLY_HOST_REQUIRE(aretha, 0, DOLLY_ARETHA_ABI_DIGEST);
#endif

const char *tina_space(void) {
  const char *space = getenv(DOLLY_ARETHA_SPACE_VARIABLE);
  return space != NULL && space[0] != 0 ? space : DOLLY_ARETHA_ROOT;
}

int tina_window_command(tina_window *window, const char *line) {
  return dprintf(window->ctl, "%s\n", line) < 0 ? -1 : 0;
}

int tina_window_open(tina_window *window, const char *title, uint32_t width, uint32_t height) {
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

int tina_window_resize(tina_window *window, uint32_t width, uint32_t height) {
  if (dprintf(window->ctl, "size %u %u\n", width, height) < 0) return -1;
  window->width = width, window->height = height;
  return 0;
}

int tina_window_rows(tina_window *window, uint32_t top, uint32_t rows, const uint32_t *pixels) {
  const size_t size = (size_t)rows * window->width * 4;
  return pwrite(window->frame, pixels, size, (off_t)top * window->width * 4) == (ssize_t)size ? 0 : -1;
}

int tina_window_damage(tina_window *window, uint32_t x, uint32_t y, uint32_t width, uint32_t height) {
  return dprintf(window->ctl, "damage %u %u %u %u\n", x, y, width, height) < 0 ? -1 : 0;
}

int tina_window_read_contacts(tina_window *window, tina_record *records, int capacity) {
  const ssize_t length = read(window->events, records, (size_t)capacity * sizeof(*records));
  if (length < 0) return errno == EAGAIN ? 0 : -1;
  return (int)(length / (ssize_t)sizeof(*records));
}

int tina_window_read(tina_window *window, tina_record *records, int capacity) {
  int kept = 0;
  for (int count; kept == 0 && (count = tina_window_read_contacts(window, records, capacity)) != 0;) {
    if (count < 0) return -1;
    for (int i = 0; i < count; ++i)
      if (records[i].type != DOLLY_ARETHA_POINTER || records[i].a == 0 || records[i].flags & DOLLY_ARETHA_PRIMARY)
        records[kept++] = records[i];
  }
  return kept;
}

void tina_window_close(tina_window *window) {
  if (window->events >= 0) close(window->events);
  if (window->frame >= 0) close(window->frame);
  if (window->ctl >= 0) close(window->ctl);
  window->ctl = window->frame = window->events = -1;
}

long tina_clip_read(char *text, size_t capacity) {
  const int file = open("/dev/clip", O_RDONLY | O_CLOEXEC);
  if (file < 0) return -1;
  size_t length = 0;
  for (ssize_t got; length < capacity && (got = read(file, text + length, capacity - length)) > 0;) length += (size_t)got;
  close(file);
  return (long)length;
}

int tina_clip_write(const char *text, size_t length) {
  const int file = open("/dev/clip", O_WRONLY | O_CLOEXEC);
  if (file < 0) return -1;
  size_t written = 0;
  for (ssize_t put; written < length && (put = write(file, text + written, length - written)) > 0;) written += (size_t)put;
  const int error = errno;
  close(file);
  errno = error;
  return written == length ? 0 : -1;
}

