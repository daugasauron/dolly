#include "city.h"

/* An empty lot. What you write here is drawn. */
void yours(void) {
  const int rings = 0; /* Pull this number up. */
  for (int i = 0; i < rings * 240; ++i) {
    const float turn = i / 240.0f * 6.283f, ring = i / 240;
    const float waves = 8 * sinf(turn * 6 + city.time * 3 + ring);
    spark(at(cosf(turn) * 90, 110 + 5 * ring + waves, sinf(turn) * 90), 3, light(0.4f, 1.6f, 0.8f, 1), 0);
  }
}
