#include "city.h"

/* One ship on its way round the island, with its lamps and its wake. */
void ship(float n) {
  const float away = city.side * (1.35f + 0.22f * n), t = city.time * 0.035f / (1 + n * 0.3f) + n * 2.1f;
  const vec middle = at(cosf(t) * away, -5.5f, sinf(t) * away);
  const vec way = at(-sinf(t), 0, cosf(t));
  const ink lamps = light(1, 0.75f, 0.4f, 0.3f + 2 * city.night);
  for (int i = 0; i < 9; ++i) spark(plus(plus(middle, way, i * 2.4f - 10), at(0, 1, 0), 2 + (i == 6) * 5), 1.1f, lamps, 0);
  line(plus(middle, way, -12), plus(middle, way, 14), 1.4f, 0, light(0.5f, 0.45f, 0.4f, 1), -1);
  for (int side = -1; side < 2; side += 2) {
    const vec out = at(cosf(t) * side, 0, sinf(t) * side);
    line(plus(middle, way, 12), plus(plus(middle, way, -46), out, 13), 0.5f, 0, light(0.25f, 0.3f, 0.35f, 1), 0.1f);
  }
}

void ships(void) {
  for (int i = 0; i < 4; ++i) ship(i);
}
