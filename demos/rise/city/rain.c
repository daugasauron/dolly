#include "city.h"

void rain(void) {
  const int drops = 0; /* It does not rain. Pull this number up. */
  for (int i = 0; i < drops; ++i) {
    const float t = city.time * 1.6f + chance(i), n = floorf(t) + i * 3;
    const vec from = at((chance(n) - 0.5f) * 3 * city.side, 190 * (1 - part(t)), (chance(n + 7) - 0.5f) * 3 * city.side);
    line(from, plus(from, at(1.5f, -9, 0), 1), 0.12f, 0, light(0.5f, 0.65f, 0.9f, 0.6f), -1);
  }
}
