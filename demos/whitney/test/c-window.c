/* A C program on whitney's C ABI (whitney.h): its text put on the clipboard and read back, then a
 * window with a fill, a triangle of three colours, a textured quad of two triangles and a line of
 * text, drawn again at each size it is given; `q` ends it. Usage: c-window. */
#include <poll.h>
#include <stdint.h>
#include <string.h>

#include "whitney.h"

static void draw(whitney_window *window, int32_t texture) {
  const int32_t width = whitney_width(window), height = whitney_height(window);
  whitney_fill(window, 0, 0, width, height, 0xFF5C3A1C);
  const whitney_vertex corners[] = {
      {20, 20, 0, 0, 0xFF0000FF}, {140, 40, 0, 0, 0xFF00FF00}, {40, 150, 0, 0, 0xFFFF0000},
      {200, 20, 0, 0, 0xFFFFFFFF}, {264, 20, 64, 0, 0xFFFFFFFF}, {264, 84, 64, 64, 0xFFFFFFFF}, {200, 84, 0, 64, 0xFFFFFFFF},
  };
  const uint32_t triangle[] = {0, 1, 2}, quad[] = {3, 4, 5, 3, 5, 6};
  whitney_triangles(window, corners, triangle, 3, -1, 0, 0, -1, -1);
  whitney_triangles(window, corners, quad, 6, texture, 0, 0, -1, -1);
  whitney_text(window, 20, 190, "whitney from C", 0xFFF2D45C, 24);
  whitney_present(window, 0, 0, width, height);
}

int main(void) {
  static const char text[] = "whitney from C";
  char back[64];
  if (whitney_clip_write(text, strlen(text)) != 0) return 2;
  const long length = whitney_clip_read(back, sizeof back);
  if (length != (long)strlen(text) || memcmp(back, text, strlen(text)) != 0) return 3;
  whitney_window *window = whitney_open("c-window", 320, 220);
  if (!window) return 1;
  // A texture of 64 by 64: squares of 8 in two colours.
  static uint32_t checks[64 * 64];
  for (int i = 0; i < 64 * 64; i++) checks[i] = ((i % 64 / 8 + i / 64 / 8) % 2) ? 0xFF2FD45C : 0xFFD43A2F;
  const int32_t texture = whitney_image(window, 8, 8);
  if (texture < 0 || whitney_image_resize(window, texture, 64, 64) != 0 ||
      whitney_image_rows(window, texture, 0, 64, checks) != 0) return 4;
  draw(window, texture);
  for (;;) {
    struct pollfd ready = {whitney_fd(window), POLLIN, 0};
    poll(&ready, 1, -1);
    whitney_record records[16];
    const int32_t count = whitney_read(window, records, 16);
    for (int32_t i = 0; i < count; i++) {
      const whitney_record *r = &records[i];
      if (r->type == 1 && r->action == 1 && r->key_length == 1 && r->data[0] == 'q') {
        if (whitney_image_release(window, texture) != 0 ||
            whitney_image_resize(window, texture, 16, 16) != -1 ||
            whitney_image_release(window, texture) != -1) return 5;
        whitney_close(window);
        return 0;
      }
      if (r->type == 12 && r->x > 0 && r->y > 0) {
        whitney_resize(window, r->x, r->y);
        draw(window, texture);
      }
    }
  }
}
