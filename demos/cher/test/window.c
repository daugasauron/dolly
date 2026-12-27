/* A window of aretha@0's (tina.h) for the window system's tests: a field of one colour, a white bar
 * that moves down one row each frame the manager says is shown (FRAME), and a mark for each key; the
 * size the manager asks for (RESIZE). Ctrl+C copies "copied by TITLE" to /dev/clip and
 * Ctrl+V reads it. Each event is a line of LOG: "key KEY", "press X Y CONTACT", "focus 0|1",
 * "size W H", "shown 0|1", "paste TEXT", "frames N" when it closes. With "whole" after LOG it draws
 * the whole window again each frame, shaded by the frame's count; with "captured" it asks for the
 * pointer (TINA_CAPTURED) and logs "motion X Y", its moves' sum in thousandths of a CSS pixel; with
 * "contacts" it reads every finger and logs "contact CONTACT down|move|up first|further" as each changes.
 * Usage: window TITLE RRGGBB WIDTH HEIGHT LOG [whole|captured|contacts] */
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include "tina.h"

static uint32_t width, height, colour, *pixels;
static tina_window window;
/* When the last damage was named, and how long each took to be shown (DOLLY_ARETHA_FRAME). */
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
  if (tina_window_rows(&window, top, rows, pixels + (size_t)top * width) != 0) perror("window: frame"), exit(1);
  tina_window_damage(&window, 0, top, width, rows);
  damaged = now();
}

/* The window at a size: its frame, all of one colour, named as damage. */
static void resize(uint32_t new_width, uint32_t new_height) {
  width = new_width, height = new_height;
  pixels = realloc(pixels, (size_t)width * height * 4);
  if (pixels == NULL) perror("window"), exit(1);
  tina_window_resize(&window, width, height);
  fill(0, height, colour);
  show(0, height);
}

/* Ctrl+C: this window's text to /dev/clip. Ctrl+V: what /dev/clip holds, to the log. */
static void clip(FILE *log, unsigned char key, const char *title) {
  char text[256];
  if (key == 'c') {
    const int length = snprintf(text, sizeof(text), "copied by %s", title);
    if (tina_clip_write(text, (size_t)length) != 0) perror("window: /dev/clip");
  } else if (key == 'v') {
    const long length = tina_clip_read(text, sizeof(text) - 1);
    fprintf(log, "paste %.*s\n", length > 0 ? (int)length : 0, text);
  }
}

int main(int argc, char **argv) {
  if (argc != 6 && !(argc == 7 && (strcmp(argv[6], "whole") == 0 || strcmp(argv[6], "captured") == 0 || strcmp(argv[6], "contacts") == 0)))
    return fputs("usage: window TITLE RRGGBB WIDTH HEIGHT LOG [whole|captured|contacts]\n", stderr), 2;
  const int whole = argc == 7 && strcmp(argv[6], "whole") == 0, captured = argc == 7 && strcmp(argv[6], "captured") == 0;
  int (*read_records)(tina_window *, tina_record *, int) =
      argc == 7 && strcmp(argv[6], "contacts") == 0 ? tina_window_read_contacts : tina_window_read;
  uint32_t moving = 0;
  colour = 0xff000000u | (uint32_t)strtoul(argv[2], NULL, 16);
  /* RGBA bytes: red first. */
  colour = (colour & 0xff00ff00u) | (colour >> 16 & 0xff) | (colour & 0xff) << 16;
  width = (uint32_t)atoi(argv[3]), height = (uint32_t)atoi(argv[4]);
  FILE *log = fopen(argv[5], "w");
  if (log == NULL || tina_window_open(&window, argv[1], width, height) != 0) return perror("window"), 1;
  if (captured && tina_window_command(&window, "cursor " TINA_CAPTURED) != 0) return perror("window: captured"), 1;
  resize(width, height);
  long long moved_x = 0, moved_y = 0;
  uint32_t bar = 0, marks = 0, frames = 0;
  dolly_aretha_record records[16];
  for (int got = 0, closed = 0; !closed;) {
    struct pollfd ready = {.fd = window.events, .events = POLLIN};
    if (poll(&ready, 1, -1) < 0 || (got = read_records(&window, records, 16)) < 0) break;
    for (int i = 0; i < got && !closed; ++i) {
      const dolly_aretha_record event = records[i];
      /* A finger's moves are one line. */
      if (read_records == tina_window_read_contacts && event.type == DOLLY_ARETHA_POINTER) {
        const char *phase = event.action == DOLLY_ARETHA_PRESS ? "down" : event.action == DOLLY_ARETHA_RELEASE ? "up" : "move";
        const uint32_t was = moving;
        moving = event.action == DOLLY_ARETHA_MOVE ? moving | 1u << event.a : moving & ~(1u << event.a);
        if (event.action != DOLLY_ARETHA_MOVE || was != moving)
          fprintf(log, "contact %u %s %s\n", event.a, phase, event.flags & DOLLY_ARETHA_PRIMARY ? "first" : "further"), fflush(log);
      }
      if (event.type == DOLLY_ARETHA_CLOSE) closed = 1;
      else if (event.type == DOLLY_ARETHA_FRAME) {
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
      } else if (event.type == DOLLY_ARETHA_KEY && event.action != DOLLY_ARETHA_RELEASE) {
        fprintf(log, "key %.*s\n", event.key_length, (const char *)event.data);
        if ((event.modifiers & DOLLY_ARETHA_CONTROL) && event.key_length == 1) clip(log, event.data[0], argv[1]);
        fflush(log);
        /* A white mark for the key in the bottom rows, left to right. */
        for (uint32_t y = height - 12; y < height - 4; ++y)
          for (uint32_t x = 4 + marks * 10; x < 12 + marks * 10 && x < width; ++x) pixels[y * width + x] = 0xffffffffu;
        ++marks;
        show(height - 12, 8);
      } else if (event.type == DOLLY_ARETHA_POINTER && event.action == DOLLY_ARETHA_PRESS) {
        fprintf(log, "press %d %d %u\n", event.x, event.y, event.a);
        fflush(log);
      } else if (event.type == DOLLY_ARETHA_MOTION) {
        moved_x += event.x, moved_y += event.y;
        fprintf(log, "motion %lld %lld\n", moved_x, moved_y);
        fflush(log);
      } else if (event.type == DOLLY_ARETHA_FOCUS || event.type == DOLLY_ARETHA_SHOWN) {
        fprintf(log, "%s %u\n", event.type == DOLLY_ARETHA_SHOWN ? "shown" : "focus", event.action);
        fflush(log);
      } else if (event.type == DOLLY_ARETHA_RESIZE && event.x > 0 && event.y > 0) {
        fprintf(log, "size %d %d\n", event.x, event.y);
        fflush(log);
        resize((uint32_t)event.x, (uint32_t)event.y);
        bar = marks = 0;
      }
    }
  }
  fprintf(log, "frames %u\n", frames);
  const uint32_t kept = frames < sizeof(shown) / sizeof(*shown) ? frames : sizeof(shown) / sizeof(*shown);
  qsort(shown, kept, sizeof(*shown), by_value);
  if (kept) fprintf(log, "shown after %.2f ms (median), %.2f ms (95th percentile)\n", shown[kept / 2], shown[kept * 95 / 100]);
  fclose(log);
  return 0;
}
