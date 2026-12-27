/* A WebP picture as pixels of the size it is shown at (picture.c). */
#ifndef LANDING_PICTURE_H
#define LANDING_PICTURE_H
#include <stdint.h>

#include "ui.h"

typedef struct {
  int width, height;
  uint32_t *pixels; /* RGBA, straight alpha; NULL: none */
} picture;
/* The file's picture at a size; none where it cannot be read. */
picture picture_read(const char *path, int width, int height);
/* It over the page, its top left at (x, y), on rows something was just drawn on (ui_fill). */
void picture_draw(ui_frame *frame, int x, int y, const picture *shown);
#endif
