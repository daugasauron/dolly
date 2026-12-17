/* bar: a line across the screen, the window titled bar that cher keeps on every workspace (at the top,
 * or the bottom with the keys file's `bar bottom`). At its left the workspaces that have windows, the
 * shown one lit, and the shown one's layout as a button; at its right the frames cher showed in the
 * last second and the clock. cher's state is /tmp/cher/state, read four times a second; a click on a
 * workspace or the layout sends cher the command its key sends (written to /tmp/cher/command, then
 * SIGUSR1 to /tmp/cher/pid), so that a click does nothing a key does not. The clock's format is the
 * keys file's `bar-clock FORMAT` line (strftime; "%a %d %b %H:%M" without one). Usage: bar */
#include <dolly/input.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#include "text.h"
#include "win.h"

enum { HEIGHT = 24, SIZE = 15, PAD = 10, MAX_SPACES = 32 };
/* RGBA words, red in the low byte: the terminal's palette. */
enum { BACKGROUND = 0xff262626, FOREGROUND = 0xffd7e3e8, ACCENT = 0xff5cd4f2, QUIET = 0xff77736c, BUTTON = 0xff3a3a3a };

static uint32_t width = 640, height = HEIGHT, *pixels;
static int ctl, frame;
static char clock_format[128] = "%a %d %b %H:%M", shown[1024];
/* cher's state: the workspaces with windows, the shown one, its layout, the frames a second. */
static int spaces[MAX_SPACES], space_count, current, fps;
static char layout[16];
/* Where a click goes: each workspace's number, and the layout's button. */
static int space_left[MAX_SPACES], space_right[MAX_SPACES], button_left, button_right;

static void fill(int left, int top, int w, int h, uint32_t colour) {
  for (int y = top; y < top + h && y < (int)height; ++y)
    for (int x = left; x < left + w && x < (int)width; ++x)
      if (x >= 0 && y >= 0) pixels[(size_t)y * width + x] = colour;
}

static void draw(void) {
  fill(0, 0, (int)width, (int)height, BACKGROUND);
  const int top = (HEIGHT - SIZE) / 2 - 1;
  int x = PAD;
  for (int i = 0; i < space_count; ++i) {
    char number[16];
    snprintf(number, sizeof(number), "%d", spaces[i]);
    space_left[i] = x - 4;
    text_draw(pixels, width, height, x, top, SIZE, number, spaces[i] == current ? ACCENT : QUIET);
    x += text_width(SIZE, number);
    space_right[i] = x + 4;
    x += 10;
  }
  x += 6;
  button_left = x;
  const int label = text_width(SIZE, layout);
  fill(x, 3, label + 12, HEIGHT - 6, BUTTON);
  text_draw(pixels, width, height, x + 6, top, SIZE, layout, FOREGROUND);
  button_right = x + label + 12;
  char clock[128], right[192];
  const time_t now = time(NULL);
  strftime(clock, sizeof(clock), clock_format, localtime(&now));
  snprintf(right, sizeof(right), "%d fps", fps);
  const int clock_left = (int)width - PAD - text_width(SIZE, clock);
  text_draw(pixels, width, height, clock_left - 16 - text_width(SIZE, right), top, SIZE, right, QUIET);
  text_draw(pixels, width, height, clock_left, top, SIZE, clock, FOREGROUND);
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

/* The keys file's bar-clock line, where there is one. */
static void read_settings(void) {
  char path[512], line[256];
  snprintf(path, sizeof(path), "%s/.config/cher/keys", getenv("HOME") ? getenv("HOME") : "");
  FILE *file = fopen(path, "r");
  if (file == NULL) return;
  while (fgets(line, sizeof(line), file) != NULL)
    if (strncmp(line, "bar-clock ", 10) == 0) {
      line[strcspn(line, "\n")] = 0;
      snprintf(clock_format, sizeof(clock_format), "%s", line + 10);
    }
  fclose(file);
}

/* cher's state and the clock, drawn when they changed. */
static void refresh(void) {
  char text[1024] = "", line[256];
  FILE *state = fopen("/tmp/cher/state", "r");
  space_count = 0, current = 0, fps = 0;
  snprintf(layout, sizeof(layout), "windowed");
  if (state != NULL) {
    while (fgets(line, sizeof(line), state) != NULL) {
      strncat(text, line, sizeof(text) - strlen(text) - 1);
      if (strncmp(line, "workspaces", 10) == 0) {
        char *at = line + 10, *end;
        for (long n; space_count < MAX_SPACES && (n = strtol(at, &end, 10), end != at); at = end) spaces[space_count++] = (int)n;
      } else if (strncmp(line, "layout ", 7) == 0) {
        line[strcspn(line, "\n")] = 0;
        snprintf(layout, sizeof(layout), "%s", line + 7);
      } else if (sscanf(line, "shown %d", &current) != 1) {
        sscanf(line, "fps %d", &fps);
      }
    }
    fclose(state);
  }
  char clock[128];
  const time_t now = time(NULL);
  strftime(clock, sizeof(clock), clock_format, localtime(&now));
  strncat(text, clock, sizeof(text) - strlen(text) - 1);
  if (strcmp(text, shown) == 0) return;
  snprintf(shown, sizeof(shown), "%s", text);
  draw();
}

/* A command to cher, as its key sends it. */
static void tell(const char *command) {
  FILE *file = fopen("/tmp/cher/command", "w");
  if (file == NULL) return;
  fprintf(file, "%s\n", command);
  fclose(file);
  FILE *pid_file = fopen("/tmp/cher/pid", "r");
  int pid = 0;
  if (pid_file != NULL) {
    if (fscanf(pid_file, "%d", &pid) != 1) pid = 0;
    fclose(pid_file);
  }
  if (pid > 0) kill(pid, SIGUSR1);
}

static void click(int x) {
  char command[32];
  for (int i = 0; i < space_count; ++i)
    if (x >= space_left[i] && x < space_right[i]) {
      snprintf(command, sizeof(command), "workspace %d", spaces[i]);
      tell(command);
      return;
    }
  if (x >= button_left && x < button_right) tell("layout");
}

int main(void) {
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
  read_settings();
  resize(width, height);
  for (;;) {
    refresh();
    struct pollfd ready = {.fd = events, .events = POLLIN};
    if (poll(&ready, 1, 250) <= 0) continue;
    dolly_input_event event;
    if (read(events, &event, sizeof(event)) != (ssize_t)sizeof(event) || event.type == WIN_EVENT_CLOSE) break;
    /* The width asked; its height its own. */
    if (event.type == DOLLY_INPUT_EVENT_SURFACE && event.x > 0) resize((uint32_t)event.x, HEIGHT);
    if (event.type == DOLLY_INPUT_EVENT_POINTER && event.action == 1) click(event.x);
  }
  return 0;
}
