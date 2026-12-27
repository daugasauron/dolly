/* A whitney window of four colours, one a quarter, drawn again at each size it is given; from a
 * key on also at each FRAME. Usage: corners. */
#include <poll.h>
#include <whitney.h>

static void draw(whitney_window *window) {
  const int32_t width = whitney_width(window), height = whitney_height(window), x = width / 2, y = height / 2;
  whitney_fill(window, 0, 0, x, y, 0xFF2020E0);
  whitney_fill(window, x, 0, width - x, y, 0xFF20C020);
  whitney_fill(window, 0, y, x, height - y, 0xFFE04020);
  whitney_fill(window, x, y, width - x, height - y, 0xFF20C0E0);
  whitney_present(window, 0, 0, width, height);
}

int main(void) {
  whitney_window *window = whitney_open("corners", 320, 200);
  if (!window) return 1;
  draw(window);
  int moving = 0;
  for (;;) {
    struct pollfd ready = {whitney_fd(window), POLLIN, 0};
    poll(&ready, 1, -1);
    whitney_record records[16];
    const int32_t count = whitney_read(window, records, 16);
    int dirty = 0;
    for (int32_t i = 0; i < count; i++) {
      if (records[i].type == 12 && records[i].x > 0 && records[i].y > 0) {
        whitney_resize(window, records[i].x, records[i].y);
        dirty = 1;
      }
      if (records[i].type == 1) moving = dirty = 1;
      if (records[i].type == 65 && moving) dirty = 1;
    }
    if (dirty) draw(window);
  }
}
