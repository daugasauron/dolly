/* A page's scroll by a pointer held down (scroll.c): a finger's drag, or the mouse's. home tells it
 * each press, move and release with the time, and asks each turn where the page's top is; what a
 * drag does after the finger lifts (its momentum) is this file's alone. Positions are the window's
 * pixels, times milliseconds of one clock. */
#ifndef LANDING_SCROLL_H
#define LANDING_SCROLL_H

typedef struct {
  int down, dragging; /* a press is held; it has moved far enough to be a scroll, not a tap */
  int press_y, press_top; /* where it went down, and the page's top then */
  int top; /* the page's top it asks for */
  int slack; /* how far a press may move and still be a tap */
} scroller;

/* A press at y, with the page's top as it is. */
void scroll_press(scroller *scroll, int y, int top, long long now);
/* The pointer at y: 1 where the page's top changed (scroll->top). */
int scroll_move(scroller *scroll, int y, long long now);
/* The press let go: 1 where it was a tap (it never became a scroll). */
int scroll_release(scroller *scroll, long long now);
/* A turn of the loop: 1 where the page's top changed by itself (scroll->top), and *wait is the
 * milliseconds until it wants the next turn (-1: none). `most` is the page's largest top. */
int scroll_step(scroller *scroll, int most, long long now, int *wait);
#endif
