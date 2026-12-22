/* What the bar with tabs (tabs.c) and the landing's home share (ui.c): a page of pixels drawn with rectangles, text and
 * icons, of which the window shows the rows from `scroll` on, a band of rows at a time. The page may be taller than the window: a scroll draws nothing again, it
 * writes other rows of the same pixels. Colours are RGBA words, red in the low byte, as a frame's
 * pixels are: the terminal's palette. Sizes are in CSS pixels times the screen's scale (px). */
#ifndef CHER_UI_H
#define CHER_UI_H
#include <stdint.h>

#include "tina.h"

enum {
  UI_BACKGROUND = 0xff262626,
  UI_RAISED = 0xff2c3030,
  UI_SUNKEN = 0xff1c1c1c,
  UI_TEXT = 0xffd7e3e8,
  UI_QUIET = 0xff6c7377,
  UI_SOFT = 0xffa6b1b7,
  UI_ACCENT = 0xff5cd4f2,
  UI_ALERT = 0xff7387e9,
  UI_INK = 0xff262626, /* text on the accent */
};

typedef struct {
  tina_window window;
  uint32_t width, height, *pixels; /* the window's size; the page's pixels, `rows` rows of them */
  uint32_t rows; /* the page's height: the window's at least */
  int scroll; /* the page's row at the window's top */
  uint32_t scale; /* the screen's, in thousandths */
  int dirty_top, dirty_bottom; /* the page's rows drawn since they were last shown */
} ui_frame;

/* CSS pixels as the frame's. */
int ui_px(const ui_frame *frame, int css);

/* The terminal's font; -1 where it cannot be read: then no text is drawn. */
int ui_font_open(void);
/* The window at a size, its page as tall, all of it to draw. */
int ui_resize(ui_frame *frame, uint32_t width, uint32_t height);
/* The page `rows` tall (the window's height at least), its new rows to draw. */
void ui_rows(ui_frame *frame, uint32_t rows);
/* The window's top at the page's row `scroll`: every row of the window is shown anew. */
void ui_scroll(ui_frame *frame, int scroll);
void ui_fill(ui_frame *frame, int x, int y, int width, int height, uint32_t colour);
/* A rectangle's outline, `line` pixels wide, inside it. */
void ui_border(ui_frame *frame, int x, int y, int width, int height, int line, uint32_t colour);
/* TEXT's width at a size in pixels. */
int ui_text_width(int size, const char *text);
/* TEXT with its top left at (x, y), cut at `limit` pixels wide (0: uncut); the x after it. */
int ui_text(ui_frame *frame, int x, int y, int size, const char *text, uint32_t colour, int limit);
/* The rows drawn since the last call that the window shows, written to its frame and damaged. */
void ui_show(ui_frame *frame);

/* A picture: RGBA pixels, straight alpha. */
typedef struct {
  int size; /* its side, square */
  uint32_t *pixels; /* NULL: none */
} ui_icon;
/* The PNG or SVG file's picture, `size` pixels a side; none where it cannot be read. */
ui_icon ui_icon_read(const char *path, int size);
/* The picture over the page, its top left at (x, y). */
void ui_icon_draw(ui_frame *frame, int x, int y, const ui_icon *icon);
#endif
