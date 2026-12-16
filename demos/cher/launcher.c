/* launcher: a phone's home screen, a window titled launcher that the shell shows when no app is: a
 * tile for each command, its program's name on it; a tap starts it. Usage: launcher COMMAND... */
#include <poll.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "text.h"
#include "tina.h"

extern char **environ;

enum { COLUMNS = 3, GAP = 24 };
/* A colour each as RGBA words: the accent, then others of the terminal's palette; the labels in
 * the terminal's background, on its background. */
static const uint32_t colours[] = {0xff5cd4f2, 0xfff2a85c, 0xff6cd08c, 0xff6c6ce0};
enum { BACKGROUND = 0xff1c1c1c, LABEL = 0xff262626 };

static uint32_t width = 412, height = 800, *pixels;
static tina_window window;
static int count;
static char **commands;

static void tile(int index, int *x, int *y, int *size) {
  *size = ((int)width - GAP * (COLUMNS + 1)) / COLUMNS;
  *x = GAP + index % COLUMNS * (*size + GAP), *y = GAP * 4 + index / COLUMNS * (*size + GAP);
}

static int tile_at(int px, int py) {
  for (int i = 0; i < count; ++i) {
    int x, y, size;
    tile(i, &x, &y, &size);
    if (px >= x && px < x + size && py >= y && py < y + size) return i;
  }
  return -1;
}

/* The command's program: its first word without its directories. */
static void name_of(const char *command, char *name, size_t capacity) {
  const char *start = command, *end = command + strcspn(command, " ");
  for (const char *at = command; at < end; ++at)
    if (*at == '/') start = at + 1;
  snprintf(name, capacity, "%.*s", (int)(end - start), start);
}

static void draw(void) {
  for (size_t i = 0; i < (size_t)width * height; ++i) pixels[i] = BACKGROUND;
  for (int i = 0; i < count; ++i) {
    int x, y, size;
    tile(i, &x, &y, &size);
    for (int row = y; row < y + size && row < (int)height; ++row)
      for (int column = x; column < x + size && column < (int)width; ++column) pixels[row * width + column] = colours[i % 4];
    char name[128];
    name_of(commands[i], name, sizeof(name));
    text_draw(pixels, width, height, x + size / 12, y + size - size / 4, (float)size / 7, name, LABEL);
  }
  if (tina_window_rows(&window, 0, height, pixels) != 0) perror("launcher: frame");
  tina_window_damage(&window, 0, 0, width, height);
}

static void resize(uint32_t new_width, uint32_t new_height) {
  width = new_width, height = new_height;
  pixels = realloc(pixels, (size_t)width * height * 4);
  if (pixels == NULL) perror("launcher"), exit(1);
  tina_window_resize(&window, width, height);
  draw();
}

static void start(const char *command) {
  pid_t pid;
  char *argv[] = {"/bin/sh", "-c", (char *)command, NULL};
  if (posix_spawn(&pid, argv[0], NULL, NULL, argv, environ) != 0) perror("launcher: start");
}

int main(int argc, char **argv) {
  /* Its programs' ends need no waiting for. */
  signal(SIGCHLD, SIG_IGN);
  commands = argv + 1, count = argc - 1;
  if (tina_window_open(&window, "launcher", width, height) != 0) return perror("launcher: new window"), 1;
  if (text_open() != 0) fputs("launcher: no font: tiles go without names\n", stderr);
  resize(width, height);
  int pressed = -1;
  for (;;) {
    struct pollfd ready = {.fd = window.events, .events = POLLIN};
    if (poll(&ready, 1, -1) < 0) continue;
    dolly_aretha_record records[16];
    const int got = tina_window_read(&window, records, 16);
    if (got < 0) break;
    for (int i = 0; i < got; ++i) {
      const dolly_aretha_record *record = &records[i];
      if (record->type == DOLLY_ARETHA_CLOSE) return 0;
      if (record->type == DOLLY_ARETHA_RESIZE && record->x > 0 && record->y > 0) resize((uint32_t)record->x, (uint32_t)record->y);
      if (record->type != DOLLY_ARETHA_POINTER) continue;
      /* A tap: down and up on one tile. */
      if (record->action == DOLLY_ARETHA_PRESS) pressed = tile_at(record->x, record->y);
      else if (record->action == DOLLY_ARETHA_RELEASE) {
        if (pressed >= 0 && pressed == tile_at(record->x, record->y)) start(commands[pressed]);
        pressed = -1;
      }
    }
  }
  return 0;
}
