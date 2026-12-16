/* launcher: a phone's home screen, a window titled launcher that the shell shows when no app is: a
 * tile for each command, its program's name on it; a tap starts it. Usage: launcher COMMAND... */
#include <dolly/input.h>
#include <fcntl.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include "text.h"
#include "win.h"

extern char **environ;

enum { COLUMNS = 3, GAP = 24 };
/* A colour each as RGBA words: the accent, then others of the terminal's palette; the labels in
 * the terminal's background, on its background. */
static const uint32_t colours[] = {0xff5cd4f2, 0xfff2a85c, 0xff6cd08c, 0xff6c6ce0};
enum { BACKGROUND = 0xff1c1c1c, LABEL = 0xff262626 };

static uint32_t width = 412, height = 800, *pixels;
static int ctl, frame, count;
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
  if (pwrite(frame, pixels, (size_t)width * height * 4, 0) < 0) perror("launcher: frame");
  dprintf(ctl, "damage 0 0 %u %u\n", width, height);
}

static void resize(uint32_t new_width, uint32_t new_height) {
  width = new_width, height = new_height;
  pixels = realloc(pixels, (size_t)width * height * 4);
  if (pixels == NULL) perror("launcher"), exit(1);
  dprintf(ctl, "size %u %u\n", width, height);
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
  /* Its window in its manager's space (DOLLY_WINDOWS), else in /dev/win. */
  const char *space = getenv("DOLLY_WINDOWS") ? getenv("DOLLY_WINDOWS") : "/dev/win";
  char state[400], path[128];
  snprintf(path, sizeof(path), "%s/new", space);
  ctl = open(path, O_RDWR | O_CLOEXEC);
  const ssize_t n = ctl < 0 ? -1 : read(ctl, state, sizeof(state) - 1);
  if (n <= 0) return perror("launcher: new window"), 1;
  state[n] = 0;
  const unsigned long long id = strtoull(state, NULL, 10);
  dprintf(ctl, "title launcher\n");
  snprintf(path, sizeof(path), "%s/%llu/frame", space, id);
  frame = open(path, O_WRONLY | O_CLOEXEC);
  snprintf(path, sizeof(path), "%s/%llu/events", space, id);
  const int events = open(path, O_RDONLY | O_CLOEXEC);
  if (frame < 0 || events < 0) return perror("launcher: files"), 1;
  if (text_open() != 0) fputs("launcher: no font: tiles go without names\n", stderr);
  resize(width, height);
  int pressed = -1;
  dolly_input_event event;
  while (read(events, &event, sizeof(event)) == (ssize_t)sizeof(event)) {
    if (event.type == WIN_EVENT_CLOSE) break;
    if (event.type == DOLLY_INPUT_EVENT_SURFACE && event.x > 0 && event.y > 0) resize((uint32_t)event.x, (uint32_t)event.y);
    if (event.type != DOLLY_INPUT_EVENT_POINTER) continue;
    /* A tap: down and up on one tile. */
    if (event.action == DOLLY_POINTER_ACTION_PRESS) pressed = tile_at(event.x, event.y);
    else if (event.action == DOLLY_POINTER_ACTION_RELEASE) {
      if (pressed >= 0 && pressed == tile_at(event.x, event.y)) start(commands[pressed]);
      pressed = -1;
    }
  }
  return 0;
}
