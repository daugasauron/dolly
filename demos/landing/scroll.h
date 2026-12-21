/* A page's scroll by a pointer held down (scroll.c): a finger's drag, or the mouse's. home tells it
 * each press, move and release with the time, and asks each turn where the page's top is; what a
 * drag does after the finger lifts (its momentum, and the spring back from past an end) is this
 * file's alone. Positions are the window's pixels, times milliseconds of one clock. */
#ifndef LANDING_SCROLL_H
#define LANDING_SCROLL_H

enum { SCROLL_MOVES = 16 };

typedef struct {
  int down, dragging; /* a press is held; it has moved far enough to be a scroll, not a tap */
  int press_y, press_top; /* where it went down, and the page's top then, as if no end held it */
  int top; /* the page's top it asks for: past an end while pulled or springing back */
  int slack; /* how far a press may move and still be a tap */
  int unit; /* a CSS pixel in the window's pixels, in thousandths (the screen's scale; 0: 1000) */
  int most; /* the page's largest top, as the last step said */
  /* After the lift: still, gliding (momentum) or springing back to an end. A glide's top is `from`
   * moved by `speed` (pixels a millisecond) decaying since `since`; a spring's is `edge` and an
   * offset from it (`from`) that goes to nothing, starting at `speed`. */
  int mode;
  double from, speed;
  long long since;
  int edge;
  /* A press that stopped the page moving lets go as no tap: one during it, or one where a pointer
   * stopped it (a finger set down, which the page shows as the pointer coming there) just before. */
  int caught, stopped_y;
  long long stopped_at;
  /* The pointer's last moves while held, a ring: velocity at the lift. */
  long long move_at[SCROLL_MOVES];
  int move_y[SCROLL_MOVES], moves;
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
