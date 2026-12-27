#include "page.h"

#include <stdio.h>
#include <stdlib.h>
#include <whitney.h>

enum { BAND = 256, MOST = 256 };

static whitney_window *window;
static struct { int image, rows, top, bottom; } bands[MOST]; /* rows top..bottom of it are newer in the page than on the card */
static int band_count, band_width;

int page_open(ui_frame *frame, const char *title) {
  window = whitney_open(title, (int32_t)frame->width, (int32_t)frame->height);
  return window == NULL ? -1 : whitney_command(window, "fill 1");
}

int page_events(void) { return whitney_fd(window); }
int page_read(tina_record *records, int capacity) { return whitney_read(window, records, capacity); }

void page_resize(ui_frame *frame, uint32_t width, uint32_t height) {
  frame->width = width, frame->height = height, frame->rows = height, frame->scroll = 0;
  frame->pixels = realloc(frame->pixels, (size_t)width * height * 4);
  if (frame->pixels == NULL || whitney_resize(window, (int32_t)width, (int32_t)height) != 0) perror("home: page"), exit(1);
  frame->dirty_top = 0, frame->dirty_bottom = (int)height;
}

/* The bands for the page's size, and in each the rows drawn since. */
static void bands_of(ui_frame *frame) {
  const int count = ((int)frame->rows + BAND - 1) / BAND;
  if (count > MOST) fputs("home: the page is too long\n", stderr), exit(1);
  if (band_width != (int)frame->width)
    while (band_count > 0) whitney_image_release(window, bands[--band_count].image);
  band_width = (int)frame->width;
  for (int i = 0; i < count; ++i) {
    const int rows = (int)frame->rows - i * BAND < BAND ? (int)frame->rows - i * BAND : BAND;
    if (i < band_count && bands[i].rows == rows) continue;
    const int image = i < band_count ? bands[i].image : whitney_image(window, band_width, rows);
    if (image < 0 || (i < band_count && whitney_image_resize(window, image, band_width, rows) != 0)) fputs("home: no room for the page\n", stderr), exit(1);
    bands[i].image = image, bands[i].rows = rows, bands[i].top = 0, bands[i].bottom = rows;
  }
  while (band_count > count) whitney_image_release(window, bands[--band_count].image);
  band_count = count;
  for (int i = frame->dirty_top / BAND; i < count && i * BAND < frame->dirty_bottom; ++i) {
    const int top = frame->dirty_top - i * BAND, bottom = frame->dirty_bottom - i * BAND;
    if (bands[i].top >= bands[i].bottom) bands[i].top = BAND, bands[i].bottom = 0;
    if (top < bands[i].top) bands[i].top = top < 0 ? 0 : top;
    if (bottom > bands[i].bottom) bands[i].bottom = bottom > bands[i].rows ? bands[i].rows : bottom;
  }
  frame->dirty_top = frame->dirty_bottom = 0;
}

/* The band's newer rows to the card: 0 where it had none. */
static int bring(const ui_frame *frame, int band) {
  const int top = bands[band].top, rows = bands[band].bottom - top;
  if (rows <= 0) return 0;
  whitney_image_rows(window, bands[band].image, top, rows, frame->pixels + (size_t)(band * BAND + top) * frame->width);
  bands[band].top = bands[band].bottom = 0;
  return 1;
}

/* The window's rows from TOP to BOTTOM, drawn and shown. */
static void present(ui_frame *frame, int top, int bottom) {
  if (top < 0) top = 0;
  if (bottom > (int)frame->height) bottom = (int)frame->height;
  if (top >= bottom) return;
  if (frame->scroll < 0 || frame->scroll + (int)frame->height > (int)frame->rows)
    whitney_fill(window, 0, 0, (int32_t)frame->width, (int32_t)frame->height, UI_BACKGROUND);
  for (int i = 0; i < band_count; ++i) {
    const int y = i * BAND - frame->scroll;
    if (y >= bottom || y + bands[i].rows <= top) continue;
    bring(frame, i);
    whitney_blit(window, 0, y, band_width, bands[i].rows, bands[i].image, 0);
  }
  whitney_present(window, 0, top, (int32_t)frame->width, bottom - top);
}

void page_show(ui_frame *frame) {
  const int top = frame->dirty_top - frame->scroll, bottom = frame->dirty_bottom - frame->scroll;
  if (frame->dirty_top >= frame->dirty_bottom) return;
  bands_of(frame);
  present(frame, top, bottom);
}

void page_scroll(ui_frame *frame, int scroll) {
  bands_of(frame);
  frame->scroll = scroll;
  present(frame, 0, (int)frame->height);
}

int page_ahead(ui_frame *frame) {
  for (int i = 0; i < band_count; ++i)
    if (bring(frame, i)) return 1;
  return 0;
}
