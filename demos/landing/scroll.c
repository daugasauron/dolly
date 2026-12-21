/* A page's scroll by a pointer held down (scroll.h), as a phone's: the page follows the pointer
 * pixel for pixel; let go while moving, it glides on and slows as iOS's does; past an end it
 * follows a third of the pull and springs back. A press while it moves stops it, and is no tap. */
#include "scroll.h"

#include <math.h>
#include <stdlib.h>

enum { STILL, GLIDE, SPRING };

/* The glide keeps this much of its speed each millisecond (iOS's normal deceleration). */
static const double DECAY = 0.998;
/* Past an end, the page follows a third of the pointer. */
enum { BAND = 3 };
/* The spring back: critically damped, at this rate a millisecond (settled in about 400 ms). */
static const double SPRING_RATE = 0.02;
/* Speeds in CSS pixels a millisecond: a lift slower than START does not glide, a glide stops under
 * STOP, and none is faster than FASTEST. */
static const double START = 0.05, STOP = 0.008, FASTEST = 8;
/* The velocity at the lift is the pointer's over its last 100 ms of moves (at least 20 ms of them
 * where it has them), and nothing where it has not moved for 80 ms: it was held still. */
enum { RECENT_MS = 100, SPAN_MS = 20, STILL_MS = 80 };
/* A press within this of a pointer that stopped the glide where it came is that finger's. */
enum { CATCH_MS = 1000 };
/* The turn after a step, where no frame of the display's comes sooner. */
enum { FRAME_MS = 16 };

static double css(const scroller *scroll) { return (scroll->unit > 0 ? scroll->unit : 1000) / 1000.0; }

/* The top shown for a top as if no end held it, and back. */
static int banded(const scroller *scroll, int top) {
  if (top < 0) return top / BAND;
  if (top > scroll->most) return scroll->most + (top - scroll->most) / BAND;
  return top;
}
static int unbanded(const scroller *scroll, int top) {
  if (top < 0) return top * BAND;
  if (top > scroll->most) return scroll->most + (top - scroll->most) * BAND;
  return top;
}

/* The pointer's speed down the window, pixels a millisecond: the least squares line through its
 * recent moves. */
static double velocity(const scroller *scroll, long long now) {
  const int count = scroll->moves < SCROLL_MOVES ? scroll->moves : SCROLL_MOVES;
  if (count < 2) return 0;
  const long long last = scroll->move_at[(scroll->moves - 1) % SCROLL_MOVES];
  if (now - last > STILL_MS) return 0;
  double st = 0, sy = 0, stt = 0, sty = 0;
  long long first = last;
  int n = 0;
  for (int back = 0; back < count; ++back) {
    const int i = (scroll->moves - 1 - back) % SCROLL_MOVES;
    if (last - scroll->move_at[i] > RECENT_MS && last - first >= SPAN_MS) break;
    const double t = (double)(scroll->move_at[i] - last), y = scroll->move_y[i];
    st += t, sy += y, stt += t * t, sty += t * y, ++n;
    first = scroll->move_at[i];
  }
  const double spread = n * stt - st * st;
  return n < 2 || spread <= 0 ? 0 : (n * sty - st * sy) / spread;
}

/* Back to the end it is past (or crossed), from `offset` past it at `speed`, from `now` on. */
static void spring(scroller *scroll, int edge, double offset, double speed, long long now) {
  scroll->mode = SPRING, scroll->edge = edge, scroll->from = offset, scroll->speed = speed, scroll->since = now;
}

/* The end a top is past, or -1. */
static int past(const scroller *scroll, int top) { return top < 0 ? 0 : top > scroll->most ? scroll->most : -1; }

void scroll_press(scroller *scroll, int y, int top, long long now) {
  scroll->caught = scroll->mode != STILL || (scroll->stopped_at != 0 && now - scroll->stopped_at < CATCH_MS && y == scroll->stopped_y);
  scroll->mode = STILL, scroll->stopped_at = 0;
  scroll->down = 1, scroll->dragging = 0, scroll->press_y = y, scroll->top = top;
  scroll->press_top = unbanded(scroll, top);
  scroll->moves = 0;
}

int scroll_move(scroller *scroll, int y, long long now) {
  if (!scroll->down) {
    /* The pointer came with nothing held: where the page shows a finger set down so, it stops the
     * glide where it is, and the press it makes at its lift is no tap. */
    if (scroll->mode == GLIDE) scroll->mode = STILL, scroll->stopped_at = now, scroll->stopped_y = y;
    return 0;
  }
  scroll->move_at[scroll->moves % SCROLL_MOVES] = now, scroll->move_y[scroll->moves % SCROLL_MOVES] = y, ++scroll->moves;
  if (!scroll->dragging && abs(y - scroll->press_y) <= scroll->slack) return 0;
  scroll->dragging = 1;
  const int before = scroll->top;
  scroll->top = banded(scroll, scroll->press_top + scroll->press_y - y);
  return scroll->top != before;
}

int scroll_release(scroller *scroll, long long now) {
  const int tap = scroll->down && !scroll->dragging && !scroll->caught;
  if (scroll->down) {
    double speed = scroll->dragging ? -velocity(scroll, now) : 0;
    const double fastest = FASTEST * css(scroll);
    speed = speed > fastest ? fastest : speed < -fastest ? -fastest : speed;
    const int edge = past(scroll, scroll->top);
    if (edge >= 0) {
      spring(scroll, edge, scroll->top - edge, speed / BAND, now);
    } else if (fabs(speed) >= START * css(scroll)) {
      scroll->mode = GLIDE, scroll->from = scroll->top, scroll->speed = speed, scroll->since = now;
    }
  }
  scroll->down = scroll->dragging = scroll->caught = 0;
  return tap;
}

int scroll_step(scroller *scroll, int most, long long now, int *wait) {
  scroll->most = most > 0 ? most : 0;
  *wait = -1;
  if (scroll->down) return 0;
  /* The page grew shorter under it, or a press let go past an end. */
  if (scroll->mode == STILL && past(scroll, scroll->top) >= 0) {
    spring(scroll, past(scroll, scroll->top), scroll->top - past(scroll, scroll->top), 0, now);
  }
  if (scroll->mode == STILL) return 0;
  const int before = scroll->top;
  if (scroll->mode == GLIDE) {
    const double elapsed = (double)(now - scroll->since), kept = pow(DECAY, elapsed);
    const double at = scroll->from + scroll->speed * (kept - 1) / log(DECAY), speed = scroll->speed * kept;
    if (at < 0 || at > scroll->most) {
      /* Over the end: the spring takes it from the moment it crossed, at the speed it had then. */
      const int edge = at < 0 ? 0 : scroll->most;
      const double crossed = log(1 + (edge - scroll->from) * log(DECAY) / scroll->speed) / log(DECAY);
      const int known = isfinite(crossed) && crossed >= 0 && crossed <= elapsed;
      spring(scroll, edge, known ? 0 : at - edge, known ? scroll->speed * pow(DECAY, crossed) : speed,
             known ? scroll->since + (long long)crossed : now);
    } else {
      scroll->top = (int)lround(at);
      if (fabs(speed) < STOP * css(scroll)) scroll->mode = STILL;
    }
  }
  if (scroll->mode == SPRING) {
    /* x(t) = (x0 + (v0 + w x0) t) e^(-w t): from the offset and speed it began with, to the end. */
    const double t = (double)(now - scroll->since), fade = exp(-SPRING_RATE * t);
    const double rise = scroll->speed + SPRING_RATE * scroll->from;
    const double offset = (scroll->from + rise * t) * fade, speed = (scroll->speed - SPRING_RATE * rise * t) * fade;
    if (fabs(offset) < 0.5 && fabs(speed) < STOP * css(scroll)) scroll->mode = STILL, scroll->top = scroll->edge;
    else scroll->top = scroll->edge + (int)lround(offset);
  }
  *wait = scroll->mode == STILL ? -1 : FRAME_MS;
  return scroll->top != before;
}
