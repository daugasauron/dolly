/* bar: a line across the top of the screen, the window titled bar that cher keeps there on every
 * workspace. It shows the last line COMMAND printed (date when none is named), run again each second,
 * and draws only when that line changed. Usage: bar [COMMAND] */
#include <dolly/input.h>
#include <fcntl.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include "text.h"
#include "win.h"

enum { HEIGHT = 22 };
/* RGBA words: the terminal's text on cher's dark grey. */
enum { BACKGROUND = 0xff262626, FOREGROUND = 0xffd7e3e8 };

static uint32_t width = 640, height = HEIGHT, *pixels;
static int ctl, frame;
static char shown[512];

static void draw(void) {
  for (size_t i = 0; i < (size_t)width * height; ++i) pixels[i] = BACKGROUND;
  text_draw(pixels, width, height, 8, 4, 14, shown, FOREGROUND);
  if (pwrite(frame, pixels, (size_t)width * height * 4, 0) < 0) perror("bar: frame");
  dprintf(ctl, "damage 0 0 %u %u\n", width, height);
}

static void resize(uint32_t new_width, uint32_t new_height) {
  width = new_width, height = new_height;
  pixels = realloc(pixels, (size_t)width * height * 4);
  if (pixels == NULL) perror("bar"), exit(1);
  dprintf(ctl, "size %u %u\n", width, height);
  draw();
}

/* The command's last line, drawn when it differs from what is shown. */
static void refresh(const char *command) {
  FILE *output = popen(command, "r");
  if (output == NULL) return;
  char line[512], last[512] = "";
  while (fgets(line, sizeof(line), output) != NULL) {
    line[strcspn(line, "\n")] = 0;
    if (line[0]) strcpy(last, line);
  }
  pclose(output);
  if (strcmp(last, shown) == 0) return;
  strcpy(shown, last);
  draw();
}

int main(int argc, char **argv) {
  const char *command = argc > 1 ? argv[1] : "date";
  const char *space = getenv("DOLLY_WINDOWS") ? getenv("DOLLY_WINDOWS") : "/dev/win";
  char state[400], path[128];
  snprintf(path, sizeof(path), "%s/new", space);
  ctl = open(path, O_RDWR | O_CLOEXEC);
  const ssize_t n = ctl < 0 ? -1 : read(ctl, state, sizeof(state) - 1);
  if (n <= 0) return perror("bar: new window"), 1;
  state[n] = 0;
  const unsigned long long id = strtoull(state, NULL, 10);
  dprintf(ctl, "title bar\n");
  snprintf(path, sizeof(path), "%s/%llu/frame", space, id);
  frame = open(path, O_WRONLY | O_CLOEXEC);
  snprintf(path, sizeof(path), "%s/%llu/events", space, id);
  const int events = open(path, O_RDONLY | O_CLOEXEC);
  if (frame < 0 || events < 0) return perror("bar: files"), 1;
  if (text_open() != 0) fputs("bar: no font: the line goes without text\n", stderr);
  resize(width, height);
  for (;;) {
    refresh(command);
    struct pollfd ready = {.fd = events, .events = POLLIN};
    if (poll(&ready, 1, 1000) <= 0) continue;
    dolly_input_event event;
    if (read(events, &event, sizeof(event)) != (ssize_t)sizeof(event) || event.type == WIN_EVENT_CLOSE) break;
    /* The width asked; its height its own. */
    if (event.type == DOLLY_INPUT_EVENT_SURFACE && event.x > 0) resize((uint32_t)event.x, HEIGHT);
  }
  return 0;
}
