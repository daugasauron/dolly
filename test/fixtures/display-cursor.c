#include <dolly/display.h>
#include <dolly/runtime.h>
#include <errno.h>
#include <stdio.h>
#include <string.h>

// Holds the display and shows each cursor the contract names, in order, each
// until a key, then asks for one it does not name.
int main(void) {
  dolly_display_surface surface;
  dolly_display_frame frame;
  const int saved = dolly_terminal_mode_get(0);
  if (saved < 0 || dolly_terminal_mode_set(0, 0) != 0) return 6;
  if (dolly_display_acquire(&surface) != 0) return 1;
  if (dolly_display_begin_frame(surface.generation, &frame) != 0) return 2;
  memset(frame.pixels, 0x60, (size_t)frame.stride * frame.height);
  if (dolly_display_present(surface.generation, frame.buffer_index) != 0) return 3;
  for (uint32_t cursor = 0; cursor <= DOLLY_DISPLAY_CURSOR_HELP; ++cursor) {
    if (dolly_display_set_cursor(surface.generation, cursor) != 0) return 4;
    if (dolly_terminal_read_raw_timeout(30000) != 'n') return 7;
  }
  int refused = dolly_display_set_cursor(surface.generation, DOLLY_DISPLAY_CURSOR_HELP + 1) == -EINVAL;
  if (dolly_display_release(surface.generation) != 0 || dolly_terminal_mode_set(0, (unsigned)saved) != 0) return 5;
  puts(refused ? "CURSORS-SHOWN" : "CURSOR-NOT-REFUSED");
  return !refused;
}
