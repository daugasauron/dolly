/* The page in its window (page.c): its pixels are ui.h's, drawn by the CPU once; the graphics card holds them in bands
 * of rows, and a scroll only draws those at another place. Without a card whitney does the same on the CPU. */
#ifndef LANDING_PAGE_H
#define LANDING_PAGE_H
#include "ui.h"

/* The window, titled, as large as the screen under the bar; -1 where it cannot be made. */
int page_open(ui_frame *frame, const char *title);
/* Its records' descriptor, and up to `capacity` of them as tina_window_read gives them. */
int page_events(void);
int page_read(tina_record *records, int capacity);
/* The window at a size, all of the page to draw. */
void page_resize(ui_frame *frame, uint32_t width, uint32_t height);
/* What was drawn since the last call, where the window shows it. */
void page_show(ui_frame *frame);
/* The page's row at the window's top: past an end what lies there is the background. */
void page_scroll(ui_frame *frame, int scroll);
/* The next band the window does not show yet, brought to the card before a scroll needs it: 0 once all are. */
int page_ahead(ui_frame *frame);
#endif
