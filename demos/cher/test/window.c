/* A window of /dev/win for the window system's tests: a field of one colour, a white bar that
 * moves down one row each frame the manager says is shown (WIN_EVENT_FRAME), and a mark for each
 * key; the size the manager asks for (SURFACE). Ctrl+C copies "copied by TITLE" to /dev/clip and
 * Ctrl+V reads it. Each event is a line of LOG: "key KEY", "press X Y CONTACT", "focus 0|1",
 * "size W H", "shown 0|1", "paste TEXT", "frames N" when it closes. With "whole" after LOG it draws
 * the whole window again each frame, shaded by the frame's count.
 * Usage: window TITLE RRGGBB WIDTH HEIGHT LOG [whole] */
#include <dolly/input.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#include "../win.h"

static uint32_t width, height, colour, *pixels;
static int ctl, frame;
/* When the last damage was named, and how long each took to be shown (WIN_EVENT_FRAME). */
static double damaged, shown[4096];

static double now(void) {
  struct timespec time;
  clock_gettime(CLOCK_MONOTONIC, &time);
  return time.tv_sec * 1e3 + time.tv_nsec / 1e6;
}

static int by_value(const void *a, const void *b) {
  const double x = *(const double *)a, y = *(const double *)b;
  return (x > y) - (x < y);
}

static void fill(uint32_t top, uint32_t rows, uint32_t value) {
  for (uint32_t i = top * width; i < (top + rows) * width && i < width * height; ++i) pixels[i] = value;
}

/* Rows [top, top+rows) of the frame written, and named as damage. */
static void show(uint32_t top, uint32_t rows) {
  if (top >= height) return;
  if (rows > height - top) rows = height - top;
  const size_t offset = (size_t)top * width * 4, bytes = (size_t)rows * width * 4;
  if (pwrite(frame, (char *)pixels + offset, bytes, (off_t)offset) != (ssize_t)bytes) perror("window: frame"), exit(1);
  dprintf(ctl, "damage 0 %u %u %u\n", top, width, rows);
  damaged = now();
}

/* The window at a size: its frame, all of one colour, named as damage. */
static void resize(uint32_t new_width, uint32_t new_height) {
  width = new_width, height = new_height;
  pixels = realloc(pixels, (size_t)width * height * 4);
  if (pixels == NULL) perror("window"), exit(1);
  dprintf(ctl, "size %u %u\n", width, height);
  fill(0, height, colour);
  show(0, height);
}

/* Ctrl+C: this window's text to /dev/clip. Ctrl+V: what /dev/clip holds, to the log. */
static void clip(FILE *log, unsigned char key, const char *title) {
  char text[256];
  if (key == 'c') {
    const int file = open("/dev/clip", O_WRONLY | O_CLOEXEC);
    const int length = snprintf(text, sizeof(text), "copied by %s", title);
    if (file < 0 || write(file, text, (size_t)length) != length) perror("window: /dev/clip");
    if (file >= 0) close(file);
  } else if (key == 'v') {
    const int file = open("/dev/clip", O_RDONLY | O_CLOEXEC);
    const ssize_t length = file < 0 ? -1 : read(file, text, sizeof(text) - 1);
    if (file >= 0) close(file);
    fprintf(log, "paste %.*s\n", length > 0 ? (int)length : 0, text);
  }
}

int main(int argc, char **argv) {
  if (argc != 6 && !(argc == 7 && strcmp(argv[6], "whole") == 0))
    return fputs("usage: window TITLE RRGGBB WIDTH HEIGHT LOG [whole]\n", stderr), 2;
  const int whole = argc == 7;
  colour = 0xff000000u | (uint32_t)strtoul(argv[2], NULL, 16);
  /* RGBA bytes: red first. */
  colour = (colour & 0xff00ff00u) | (colour >> 16 & 0xff) | (colour & 0xff) << 16;
  width = (uint32_t)atoi(argv[3]), height = (uint32_t)atoi(argv[4]);
  FILE *log = fopen(argv[5], "w");
  /* In its manager's space (DOLLY_WINDOWS), else in /dev/win. */
  const char *space = getenv("DOLLY_WINDOWS") ? getenv("DOLLY_WINDOWS") : "/dev/win";
  char path[128];
  snprintf(path, sizeof(path), "%s/new", space);
  ctl = open(path, O_RDWR);
  if (log == NULL || ctl < 0) return perror("window"), 1;
  char state[400];
  const ssize_t n = read(ctl, state, sizeof(state) - 1);
  if (n <= 0) return perror("window: ctl"), 1;
  state[n] = 0;
  const unsigned long long id = strtoull(state, NULL, 10);
  dprintf(ctl, "title %s\n", argv[1]);
  snprintf(path, sizeof(path), "%s/%llu/frame", space, id);
  frame = open(path, O_WRONLY);
  snprintf(path, sizeof(path), "%s/%llu/events", space, id);
  const int events = open(path, O_RDONLY);
  if (frame < 0 || events < 0) return perror("window: files"), 1;
  resize(width, height);
  uint32_t bar = 0, marks = 0, frames = 0;
  dolly_input_event event;
  while (read(events, &event, sizeof(event)) == (ssize_t)sizeof(event)) {
    if (event.type == WIN_EVENT_CLOSE) break;
    if (event.type == WIN_EVENT_FRAME) {
      /* The bar one row further down, wrapping above the marks' rows. */
      if (frames < sizeof(shown) / sizeof(*shown)) shown[frames] = now() - damaged;
      ++frames;
      if (whole) {
        fill(0, height, colour ^ (frames & 0x3f) << 8);
        show(0, height);
        continue;
      }
      fill(bar, 1, colour);
      show(bar, 1);
      bar = (bar + 1) % (height > 16 ? height - 16 : 1);
      fill(bar, 1, 0xffffffffu);
      show(bar, 1);
    } else if (event.type == DOLLY_INPUT_EVENT_KEY && event.action != DOLLY_KEY_ACTION_RELEASE) {
      fprintf(log, "key %.*s\n", event.key_length, (const char *)event.data);
      if ((event.modifiers & DOLLY_INPUT_MOD_CONTROL) && event.key_length == 1) clip(log, event.data[0], argv[1]);
      fflush(log);
      /* A white mark for the key in the bottom rows, left to right. */
      for (uint32_t y = height - 12; y < height - 4; ++y)
        for (uint32_t x = 4 + marks * 10; x < 12 + marks * 10 && x < width; ++x) pixels[y * width + x] = 0xffffffffu;
      ++marks;
      show(height - 12, 8);
    } else if (event.type == DOLLY_INPUT_EVENT_POINTER && event.action == DOLLY_POINTER_ACTION_PRESS) {
      fprintf(log, "press %d %d %u\n", event.x, event.y, event.reserved[WIN_CONTACT]);
      fflush(log);
    } else if (event.type == DOLLY_INPUT_EVENT_FOCUS || event.type == WIN_EVENT_SHOWN) {
      fprintf(log, "%s %u\n", event.type == WIN_EVENT_SHOWN ? "shown" : "focus", event.action);
      fflush(log);
    } else if (event.type == DOLLY_INPUT_EVENT_SURFACE && event.x > 0 && event.y > 0) {
      fprintf(log, "size %d %d\n", event.x, event.y);
      fflush(log);
      resize((uint32_t)event.x, (uint32_t)event.y);
      bar = marks = 0;
    }
  }
  fprintf(log, "frames %u\n", frames);
  const uint32_t kept = frames < sizeof(shown) / sizeof(*shown) ? frames : sizeof(shown) / sizeof(*shown);
  qsort(shown, kept, sizeof(*shown), by_value);
  if (kept) fprintf(log, "shown after %.2f ms (median), %.2f ms (95th percentile)\n", shown[kept / 2], shown[kept * 95 / 100]);
  fclose(log);
  return 0;
}
