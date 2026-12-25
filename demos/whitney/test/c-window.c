/* A C program on whitney's C ABI (whitney.h): its text put on the clipboard and read back, then a
 * window with a fill, a triangle of three colours, a textured quad of two triangles and a line of
 * text, drawn again at each size it is given; `q` ends it. With a LOG it writes
 * "contact CONTACT down|move|up first|further" there as each finger changes, of every finger where
 * "contacts" follows. Usage: c-window [LOG [contacts]] */
#include <poll.h>
#include <stdint.h>
#include <stdio.h>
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

int main(int argc, char **argv) {
  FILE *log = argc > 1 ? fopen(argv[1], "w") : NULL;
  int32_t (*read_records)(whitney_window *, whitney_record *, int32_t) =
      argc > 2 && strcmp(argv[2], "contacts") == 0 ? whitney_read_contacts : whitney_read;
  uint32_t moving = 0;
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
    const int32_t count = read_records(window, records, 16);
    for (int32_t i = 0; i < count; i++) {
      const whitney_record *r = &records[i];
      if (log && r->type == DOLLY_ARETHA_POINTER) {
        // A finger's moves are one line.
        const uint32_t was = moving, one = 1u << r->a % 32;
        moving = r->action == DOLLY_ARETHA_MOVE ? moving | one : moving & ~one;
        if (r->action != DOLLY_ARETHA_MOVE || was != moving)
          fprintf(log, "contact %u %s %s\n", r->a, r->action == DOLLY_ARETHA_PRESS ? "down" : r->action == DOLLY_ARETHA_MOVE ? "move" : "up",
                  r->flags & DOLLY_ARETHA_PRIMARY ? "first" : "further"), fflush(log);
      }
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
