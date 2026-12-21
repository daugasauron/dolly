/* A page's scroll by a pointer held down (scroll.h): the page follows the pointer; it stops where
 * the press lets go. */
#include "scroll.h"

#include <stdlib.h>

void scroll_press(scroller *scroll, int y, int top, long long now) {
  (void)now;
  scroll->down = 1, scroll->dragging = 0, scroll->press_y = y, scroll->press_top = scroll->top = top;
}

int scroll_move(scroller *scroll, int y, long long now) {
  (void)now;
  if (!scroll->down) return 0;
  if (abs(y - scroll->press_y) > scroll->slack) scroll->dragging = 1;
  if (!scroll->dragging) return 0;
  const int before = scroll->top;
  scroll->top = scroll->press_top + scroll->press_y - y;
  return scroll->top != before;
}

int scroll_release(scroller *scroll, long long now) {
  (void)now;
  const int tap = scroll->down && !scroll->dragging;
  scroll->down = scroll->dragging = 0;
  return tap;
}

int scroll_step(scroller *scroll, int most, long long now, int *wait) {
  (void)scroll, (void)most, (void)now;
  *wait = -1;
  return 0;
}
