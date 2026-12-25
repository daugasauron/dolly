/* A window of one colour with a yellow square in each corner, drawn again and again by a thread of its own, while main
 * reads its records. NAME RED GREEN BLUE. Keys: c copies NAME and turns it green, v turns it white where the clipboard is "a", h holds
 * the pointer or lets it go. At the end it says why, and how many frames it showed a second. */
#include <dolly/display-abi.h>
#include <dolly-window.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

enum { CORNER = 20 };
static dolly_window *window;
static atomic_uint colour;
static atomic_int ended, frames;

static void *draw(void *unused) {
  uint32_t *pixels = NULL;
  for (unsigned step = 0; !ended; ++step) {
    uint32_t width, height;
    dolly_window_size(window, &width, &height);
    pixels = realloc(pixels, (size_t)width * height * 4);
    for (uint32_t y = 0; y < height; ++y)
      for (uint32_t x = 0; x < width; ++x) {
        const int corner = (x < CORNER || x >= width - CORNER) && (y < CORNER || y >= height - CORNER);
        const int moving = y / 8 == height / 16 && x / 8 == step % (width / 8);
        pixels[(size_t)y * width + x] = corner ? 0xffff00 : moving ? 0 : colour;
      }
    /* Blue first, as gpu@0's frames are. */
    if (dolly_window_present(window, pixels, width, height, (size_t)width * 4, 0) == 0) ++frames;
  }
  free(pixels);
  return unused;
}

int main(int argc, char **argv) {
  if (argc != 5 || dolly_window_place() == NULL) return 2;
  colour = (unsigned)atoi(argv[2]) << 16 | (unsigned)atoi(argv[3]) << 8 | (unsigned)atoi(argv[4]);
  window = dolly_window_open(argv[1], 320, 200);
  if (window == NULL) return perror("two"), 1;
  dolly_window_set_cursor(window, DOLLY_DISPLAY_CURSOR_CROSSHAIR);
  struct timespec from, to;
  clock_gettime(CLOCK_MONOTONIC, &from);
  pthread_t thread;
  if (pthread_create(&thread, NULL, draw, NULL) != 0) return 1;
  int held = 0, status;
  dolly_input_event event;
  while ((status = dolly_window_next_event(window, &event, -1)) > 0 && event.type != DOLLY_WINDOW_EVENT_CLOSE) {
    if (event.type != DOLLY_INPUT_EVENT_KEY || event.action != DOLLY_KEY_ACTION_PRESS || event.key_length != 1) continue;
    char text[16] = "";
    if (event.data[0] == 'c' && dolly_window_clipboard_write(argv[1], strlen(argv[1])) >= 0) colour = 0x28a028;
    if (event.data[0] == 'v' && dolly_window_clipboard_read(text, sizeof(text) - 1) >= 0 && strcmp(text, "a") == 0) colour = 0xffffff;
    if (event.data[0] == 'h') dolly_window_set_pointer_relative(window, held = !held);
  }
  ended = 1;
  pthread_join(thread, NULL);
  clock_gettime(CLOCK_MONOTONIC, &to);
  printf("%s: %s, %.0f frames a second\n", argv[1], status > 0 ? "closed" : strerror(-status),
         frames / ((double)(to.tv_sec - from.tv_sec) + (double)(to.tv_nsec - from.tv_nsec) / 1e9));
  dolly_window_close(window);
  return status <= 0;
}
