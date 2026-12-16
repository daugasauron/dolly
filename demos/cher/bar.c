/* bar: a line across the top of the screen, the window titled bar that wm keeps there on every
 * workspace. It shows the last line COMMAND printed (date when none is named), run again each second,
 * and draws only when that line changed. Usage: bar [COMMAND] */
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "text.h"
#include "tina.h"

enum { HEIGHT = 22 };
/* RGBA words: the terminal's text on wm's dark grey. */
enum { BACKGROUND = 0xff262626, FOREGROUND = 0xffd7e3e8 };

static uint32_t width = 640, height = HEIGHT, *pixels;
static tina_window window;
static char shown[512];

static void draw(void) {
  for (size_t i = 0; i < (size_t)width * height; ++i) pixels[i] = BACKGROUND;
  text_draw(pixels, width, height, 8, 4, 14, shown, FOREGROUND);
  if (tina_window_rows(&window, 0, height, pixels) != 0) perror("bar: frame");
  tina_window_damage(&window, 0, 0, width, height);
}

static void resize(uint32_t new_width, uint32_t new_height) {
  width = new_width, height = new_height;
  pixels = realloc(pixels, (size_t)width * height * 4);
  if (pixels == NULL) perror("bar"), exit(1);
  tina_window_resize(&window, width, height);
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
  if (tina_window_open(&window, "bar", width, height) != 0) return perror("bar: new window"), 1;
  if (text_open() != 0) fputs("bar: no font: the line goes without text\n", stderr);
  resize(width, height);
  for (;;) {
    refresh(command);
    struct pollfd ready = {.fd = window.events, .events = POLLIN};
    if (poll(&ready, 1, 1000) <= 0) continue;
    dolly_aretha_record records[16];
    const int got = tina_window_read(&window, records, 16);
    if (got < 0) break;
    for (int i = 0; i < got; ++i) {
      if (records[i].type == DOLLY_ARETHA_CLOSE) return 0;
      /* The width asked; its height its own. */
      if (records[i].type == DOLLY_ARETHA_RESIZE && records[i].x > 0) resize((uint32_t)records[i].x, HEIGHT);
    }
  }
  return 0;
}
