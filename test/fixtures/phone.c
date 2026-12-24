#include <dolly/display.h>
#include <dolly/input.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

/* phone WIDTH HEIGHT: holds the display and input leases, as the X server does, and shows one
   frame of WIDTH by HEIGHT, whatever the canvas's size: a grey field with a white pixel every 100
   pixels. Until the key F10 it prints nothing; then each press and release it read as
   PRESS|RELEASE BUTTON X,Y, each key pressed as KEY CODE MODIFIERS, and each text as TEXT "...".
   phone WIDTH HEIGHT slow: stops reading for a second at the first event, then prints only how many keys were
   pressed, Shift aside, as KEYS N. */
static void check(int ok, const char *what) {
  if (ok) return;
  printf("PHONE-FAILED %s\n", what);
  exit(1);
}

int main(int argc, char **argv) {
  check(argc == 3 || argc == 4, "usage: phone WIDTH HEIGHT [slow]");
  dolly_display_surface surface;
  uint64_t input;
  check(dolly_display_acquire(&surface) == 0, "display");
  check(dolly_input_acquire(&input) == 0, "input");
  check(dolly_display_set_size(surface.generation, atoi(argv[1]), atoi(argv[2]), &surface) == 0, "size");
  dolly_display_frame frame;
  check(dolly_display_begin_frame(surface.generation, &frame) == 0, "a frame");
  for (uint32_t y = 0; y < frame.height; ++y) {
    uint32_t *row = (uint32_t *)(frame.pixels + (size_t)y * frame.stride);
    for (uint32_t x = 0; x < frame.width; ++x) row[x] = x % 100 || y % 100 ? 0xff404040 : 0xffffffff;
  }
  check(dolly_display_present(surface.generation, frame.buffer_index) == 0, "present");
  static char log[65536];
  size_t length = 0;
  unsigned keys = 0;
  for (;;) {
    dolly_input_event event;
    if (dolly_input_next_event(input, &event, -1) != 1) continue;
    const char *key = (const char *)event.data, *code = key + event.key_length, *text = code + event.code_length;
    if (event.type == DOLLY_INPUT_EVENT_KEY && event.code_length == 3 && !memcmp(code, "F10", 3)) break;
    if (argc == 4) {
      if (event.type != DOLLY_INPUT_EVENT_KEY || event.action != DOLLY_KEY_ACTION_PRESS) continue;
      if (!keys) sleep(1);
      if (event.code_length != 9 || memcmp(code, "ShiftLeft", 9)) ++keys;
      continue;
    }
    if (length > sizeof(log) - 256) continue;
    if (event.type == DOLLY_INPUT_EVENT_POINTER && event.action != DOLLY_POINTER_ACTION_DRAG)
      length += snprintf(log + length, sizeof(log) - length, "%s %u %d,%d\n",
        event.action == DOLLY_POINTER_ACTION_PRESS ? "PRESS" : "RELEASE", (event.flags >> 8) & 7, event.x, event.y);
    else if (event.type == DOLLY_INPUT_EVENT_KEY && event.action == DOLLY_KEY_ACTION_PRESS)
      length += snprintf(log + length, sizeof(log) - length, "KEY %.*s %u\n", event.code_length, code, event.modifiers);
    else if (event.type == DOLLY_INPUT_EVENT_TEXT)
      length += snprintf(log + length, sizeof(log) - length, "TEXT \"%.*s\"\n", event.text_length, text);
  }
  if (argc == 4) printf("KEYS %u\n", keys);
  fputs(log, stdout);
  return 0;
}
