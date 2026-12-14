/* taskbar: a desktop's taskbar, a window of kind dock that the manager lays along the bottom at the
 * screen's width. A button for each window, its title on it; a click raises that window (a
 * "raise" written to its ctl), restoring it where it was minimized. It reads the windows from
 * /dev/win as any program may, again every half second. Usage: taskbar */
#include <dirent.h>
#include <dolly/input.h>
#include <fcntl.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include "text.h"
#include "win.h"

enum { HEIGHT = 28, BUTTON = 160, GAP = 4, MOST = 64 };
enum { BAR = 0xff262626, FACE = 0xff6c7377, TEXT = 0xffd7e3e8 };

typedef struct {
  unsigned long long id;
  char title[256];
} entry;

static uint32_t width = 640, *pixels;
static int ctl, frame;
static unsigned long long self;
static entry shown[MOST];
static int shown_count;

/* The other ordinary windows, from their ctl files' state lines "ID WIDTH HEIGHT KIND TITLE". */
static int list(entry *entries) {
  int count = 0;
  DIR *dir = opendir("/dev/win");
  if (dir == NULL) return 0;
  for (struct dirent *item; (item = readdir(dir)) != NULL && count < MOST;) {
    const unsigned long long id = strtoull(item->d_name, NULL, 10);
    if (id == 0 || id == self) continue;
    char path[64], state[400], kind[16];
    snprintf(path, sizeof(path), "/dev/win/%llu/ctl", id);
    const int fd = open(path, O_RDONLY | O_CLOEXEC);
    const ssize_t n = fd < 0 ? -1 : read(fd, state, sizeof(state) - 1);
    if (fd >= 0) close(fd);
    if (n <= 0) continue;
    state[n] = 0;
    state[strcspn(state, "\n")] = 0;
    int title = 0;
    if (sscanf(state, "%*u %*u %*u %15s %n", kind, &title) != 1 || title == 0 || strcmp(kind, "normal") != 0) continue;
    entries[count].id = id;
    snprintf(entries[count++].title, sizeof(entries->title), "%s", state + title);
  }
  closedir(dir);
  /* By age, as the windows were made. */
  for (int i = 1; i < count; ++i)
    for (int j = i; j > 0 && entries[j - 1].id > entries[j].id; --j) {
      const entry swap = entries[j];
      entries[j] = entries[j - 1], entries[j - 1] = swap;
    }
  return count;
}

static void draw(void) {
  for (size_t i = 0; i < (size_t)width * HEIGHT; ++i) pixels[i] = BAR;
  for (int b = 0; b < shown_count; ++b) {
    const uint32_t left = GAP + (uint32_t)b * (BUTTON + GAP);
    for (uint32_t y = GAP; y < HEIGHT - GAP; ++y)
      for (uint32_t x = left; x < left + BUTTON && x < width; ++x) pixels[y * width + x] = FACE;
    /* The title clipped to its button: drawn into the button's own rows, then copied. */
    uint32_t face[BUTTON * HEIGHT];
    for (size_t i = 0; i < sizeof(face) / sizeof(*face); ++i) face[i] = FACE;
    text_draw(face, BUTTON - 8, HEIGHT - 2 * GAP, 4, 3, 14, shown[b].title, TEXT);
    for (uint32_t y = 0; y < HEIGHT - 2 * GAP; ++y)
      for (uint32_t x = 0; x < BUTTON - 8 && left + 4 + x < width; ++x) pixels[(y + GAP) * width + left + 4 + x] = face[y * (BUTTON - 8) + x];
  }
  if (pwrite(frame, pixels, (size_t)width * HEIGHT * 4, 0) < 0) perror("taskbar: frame");
  dprintf(ctl, "damage 0 0 %u %u\n", width, HEIGHT);
}

static void resize(uint32_t new_width) {
  width = new_width;
  pixels = realloc(pixels, (size_t)width * HEIGHT * 4);
  if (pixels == NULL) perror("taskbar"), exit(1);
  dprintf(ctl, "size %u %u\n", width, HEIGHT);
  draw();
}

static void raise_window(unsigned long long id) {
  char path[64];
  snprintf(path, sizeof(path), "/dev/win/%llu/ctl", id);
  const int fd = open(path, O_WRONLY | O_CLOEXEC);
  if (fd < 0 || write(fd, "raise\n", 6) != 6) perror("taskbar: raise");
  if (fd >= 0) close(fd);
}

int main(void) {
  ctl = open("/dev/win/new", O_RDWR | O_CLOEXEC);
  char state[400], path[64];
  const ssize_t n = ctl < 0 ? -1 : read(ctl, state, sizeof(state) - 1);
  if (n <= 0) return perror("taskbar: /dev/win/new"), 1;
  state[n] = 0;
  self = strtoull(state, NULL, 10);
  dprintf(ctl, "kind dock\ntitle taskbar\n");
  snprintf(path, sizeof(path), "/dev/win/%llu/frame", self);
  frame = open(path, O_WRONLY | O_CLOEXEC);
  snprintf(path, sizeof(path), "/dev/win/%llu/events", self);
  const int events = open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC);
  if (frame < 0 || events < 0) return perror("taskbar: files"), 1;
  if (text_open() != 0) fputs("taskbar: no font: buttons go without titles\n", stderr);
  resize(width);
  for (;;) {
    struct pollfd ready = {.fd = events, .events = POLLIN};
    poll(&ready, 1, 500);
    dolly_input_event event;
    while (read(events, &event, sizeof(event)) == (ssize_t)sizeof(event)) {
      if (event.type == WIN_EVENT_CLOSE) return 0;
      if (event.type == DOLLY_INPUT_EVENT_SURFACE && event.x > 0) resize((uint32_t)event.x);
      if (event.type == DOLLY_INPUT_EVENT_POINTER && event.action == DOLLY_POINTER_ACTION_PRESS) {
        const int b = (event.x - GAP) / (BUTTON + GAP);
        if (event.x >= GAP && b < shown_count) raise_window(shown[b].id);
      }
    }
    entry now[MOST];
    const int count = list(now);
    if (count != shown_count || memcmp(now, shown, sizeof(*now) * (size_t)count) != 0) {
      memcpy(shown, now, sizeof(*now) * (size_t)count);
      shown_count = count;
      draw();
    }
  }
}
