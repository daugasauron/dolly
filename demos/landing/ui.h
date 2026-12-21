/* What the landing's two windows share (ui.c): a frame of pixels drawn with rectangles and text,
 * shown a band of rows at a time, and cher's state and commands. Colours are RGBA words, red in
 * the low byte, as a frame's pixels are: the terminal's palette. Sizes are in CSS pixels times the
 * screen's scale (px). */
#ifndef LANDING_UI_H
#define LANDING_UI_H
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
  uint32_t width, height, *pixels;
  uint32_t scale; /* the screen's, in thousandths */
  int dirty_top, dirty_bottom; /* rows drawn since they were last shown */
} ui_frame;

/* CSS pixels as the frame's. */
int ui_px(const ui_frame *frame, int css);

/* The terminal's font; -1 where it cannot be read: then no text is drawn. */
int ui_font_open(void);
/* The frame at a size, all of it to draw. */
int ui_resize(ui_frame *frame, uint32_t width, uint32_t height);
void ui_fill(ui_frame *frame, int x, int y, int width, int height, uint32_t colour);
/* A rectangle's outline, `line` pixels wide, inside it. */
void ui_border(ui_frame *frame, int x, int y, int width, int height, int line, uint32_t colour);
/* TEXT's width at a size in pixels. */
int ui_text_width(int size, const char *text);
/* TEXT with its top left at (x, y), cut at `limit` pixels wide (0: uncut); the x after it. */
int ui_text(ui_frame *frame, int x, int y, int size, const char *text, uint32_t colour, int limit);
/* The rows drawn since the last call, written to the window's frame and damaged. */
void ui_show(ui_frame *frame);

/* cher's state (/tmp/cher/state): the workspaces with windows, and the one shown. */
typedef struct {
  int spaces[32], count, shown;
} ui_cher;
void ui_cher_read(ui_cher *cher);
/* A command to cher, as its key sends it (man cher). */
void ui_cher_tell(const char *command);
#endif
