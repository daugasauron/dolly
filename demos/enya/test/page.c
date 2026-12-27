/* A program that takes the page and its keys over whoever has them, green for two seconds; it notes in /tmp/pages how that went. */
#include <dolly/display.h>
#include <dolly/input.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

int main(void) {
  dolly_display_surface surface;
  dolly_display_frame frame;
  uint64_t keys;
  int status = dolly_display_acquire(&surface);
  if (status == 0) status = dolly_input_acquire(&keys);
  if (status == 0) status = dolly_display_begin_frame(surface.generation, &frame);
  if (status == 0) {
    for (uint32_t y = 0; y < frame.height; ++y)
      for (uint32_t x = 0; x < frame.width; ++x) memcpy(frame.pixels + (size_t)y * frame.stride + (size_t)x * 4, "\x10\xc0\x10\xff", 4);
    status = dolly_display_present(surface.generation, frame.buffer_index);
    sleep(2);
  }
  FILE *pages = fopen("/tmp/pages", "a");
  if (pages == NULL) return 1;
  fprintf(pages, "%s\n", status == 0 ? "shown" : strerror(-status));
  fclose(pages);
  return status != 0;
}
