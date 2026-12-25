/* A program that shows another's surface (whitney_image_surface). The other, this program again in a
 * window space of its own, fills its window red, and blue once told. The first shows the image over
 * all of its window: its own rows, green, then the surface, the surface again after `n`, and its rows
 * again after `0`; `q` ends it. Usage: surface */
#define _GNU_SOURCE
#include <fcntl.h>
#include <poll.h>
#include <spawn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

#include "whitney.h"

enum { WIDTH = 200, HEIGHT = 150 };
extern char **environ;

static int shown(void) {
  whitney_window *window = whitney_open("shown", WIDTH, HEIGHT);
  if (!window) return 1;
  whitney_fill(window, 0, 0, WIDTH, HEIGHT, 0xFF2020E0);
  whitney_present(window, 0, 0, WIDTH, HEIGHT);
  char told;
  while (read(0, &told, 1) == 1) {
    whitney_fill(window, 0, 0, WIDTH, HEIGHT, 0xFFE02020);
    whitney_present(window, 0, 0, WIDTH, HEIGHT);
  }
  whitney_close(window);
  return 0;
}

static void draw(whitney_window *window, int32_t image) {
  const int32_t width = whitney_width(window), height = whitney_height(window);
  whitney_blit(window, 0, 0, width, height, image, 0);
  whitney_present(window, 0, 0, width, height);
}

int main(int argc, char **argv) {
  if (argc > 1) return shown();
  whitney_window *window = whitney_open("surface", 320, 220);
  if (!window) return 1;
  static uint32_t rows[WIDTH * HEIGHT];
  for (int i = 0; i < WIDTH * HEIGHT; ++i) rows[i] = 0xFF20E020;
  const int32_t image = whitney_image(window, WIDTH, HEIGHT);
  if (image < 0 || whitney_image_rows(window, image, 0, HEIGHT, rows) != 0) return 2;

  char space[64] = {0}, path[96], lines[4096];
  const int handle = open("/dev/win/space", O_RDONLY | O_CLOEXEC);
  if (handle < 0 || read(handle, space, sizeof(space) - 1) <= 0) return 3;
  space[strcspn(space, "\n")] = 0;
  snprintf(path, sizeof(path), "%s/wm", space);
  const int changes = open(path, O_RDWR | O_NONBLOCK | O_CLOEXEC);
  int tell[2];
  pid_t other;
  posix_spawn_file_actions_t actions;
  if (changes < 0 || pipe2(tell, O_CLOEXEC) != 0 || setenv("DOLLY_WINDOWS", space, 1) != 0 ||
      posix_spawn_file_actions_init(&actions) != 0 || posix_spawn_file_actions_adddup2(&actions, tell[0], 0) != 0 ||
      posix_spawn(&other, argv[0], &actions, NULL, (char *[]){argv[0], "shown", NULL}, environ) != 0) return 4;

  uint64_t surface = 0;
  for (;;) {
    struct pollfd ready[] = {{whitney_fd(window), POLLIN, 0}, {changes, POLLIN, 0}};
    poll(ready, 2, -1);
    for (ssize_t length; (length = read(changes, lines, sizeof(lines) - 1)) > 0;) {
      lines[length] = 0;
      for (char *line = strtok(lines, "\n"); line; line = strtok(NULL, "\n")) {
        unsigned long long named;
        if (strncmp(line, "damage ", 7) == 0) {
          if (surface == 0) continue; /* A new window's own, before anything is drawn. */
          if (whitney_image_surface(window, image, surface) != 0) return 5;
          draw(window, image);
        } else if (sscanf(line, "%*s %*d %*d %*d %*d %*s %llu", &named) == 1) surface = named; /* `new` or `ctl`, whose state is one */
      }
    }
    whitney_record records[16];
    const int32_t count = whitney_read(window, records, 16);
    for (int32_t i = 0; i < count; ++i) {
      const whitney_record *r = &records[i];
      const char key = r->type == DOLLY_ARETHA_KEY && r->action == DOLLY_ARETHA_PRESS && r->key_length == 1 ? r->data[0] : 0;
      if (key == 'n' && write(tell[1], "n", 1) != 1) return 6;
      if (key == '0') {
        if (whitney_image_surface(window, image, 0) != 0) return 7;
        draw(window, image);
      }
      if (key == 'q') {
        int status;
        close(tell[1]);
        waitpid(other, &status, 0);
        whitney_close(window);
        return status;
      }
      if (r->type == DOLLY_ARETHA_RESIZE && r->x > 0 && r->y > 0) {
        whitney_resize(window, r->x, r->y);
        draw(window, image);
      }
    }
  }
}
