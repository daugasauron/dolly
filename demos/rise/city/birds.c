#include "city.h"

/* Where bird number `n` is now: all follow one way round the towers, each a little late. */
vec bird_flies(float n) {
  const float t = city.time * 0.11f - n * 0.006f;
  const float round = city.side * (0.75f + 0.25f * sinf(t * 1.7f));
  const vec middle = at(cosf(t * 2) * round, 95 + 22 * sinf(t * 3.1f), sinf(t * 2) * round);
  const vec own = at(chance(n) - 0.5f, chance(n + 50) - 0.5f, chance(n + 90) - 0.5f);
  return plus(middle, own, 34);
}

/* A flock over the roofs, by day. */
void birds(void) {
  if (city.night > 0.8f) return;
  for (int i = 0; i < 40; ++i) {
    const vec body = bird_flies(i);
    const float beats = sinf(city.time * 9 + i * 1.3f) * 1.3f;
    const ink dark = light(-0.5f, -0.5f, -0.5f, 1);
    line(plus(body, at(-2, beats, 0), 1), body, 0.22f, 0, dark, -1);
    line(body, plus(body, at(2, beats, 0), 1), 0.22f, 0, dark, -1);
  }
}
