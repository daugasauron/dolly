#include "city.h"

/* One of them, `age` seconds after it went off. */
void flower(vec from, float age, ink colour, float size) {
  const float fades = (1 - age / 2.2f) * (1 - age / 2.2f);
  for (int i = 0; i < 90; ++i) {
    const float up = 1 - 2 * (i + 0.5f) / 90, turn = i * 2.39996f, wide = sqrtf(1 - up * up);
    const vec way = at(cosf(turn) * wide, up, sinf(turn) * wide);
    for (int tail = 0; tail < 4; ++tail) {
      const float then = fmaxf(age - tail * 0.05f, 0);
      const float far = 46 * size * (1 - expf(-then * 2.4f));
      const vec star = plus(plus(from, way, far), at(0, -1, 0), then * then * 6 * size);
      const float bright = 2.4f * fades / (1 + tail);
      spark(star, (1.5f - 0.25f * tail) * size, light(colour.red, colour.green, colour.blue, bright), 0);
    }
  }
}

/* `age` seconds since a house that burnt stands again. */
void fireworks(building b, float age) {
  for (int i = 0; i < 9; ++i) {
    const float since = age - i * 0.35f, n = i * 3.7f + b.number * 50;
    if (since < 0 || since > 2.2f) continue;
    const vec from = at(b.foot.x + (chance(n) - 0.5f) * 90, b.tall + 30 + 70 * chance(n + 1), b.foot.z + (chance(n + 2) - 0.5f) * 90);
    flower(from, since, light(0.3f + chance(n + 3), 0.3f + 0.7f * chance(n + 4), 0.3f + chance(n + 5), 1), 0.7f);
  }
}

/* For no reason at all. */
void festival(void) {
  const int rockets = 0; /* Pull this number up. */
  for (int i = 0; i < rockets; ++i) {
    const float t = city.time * 0.4f + chance(i), n = floorf(t) * 7 + i * 3;
    const vec from = at((chance(n) - 0.5f) * 1.6f * city.side, 130 + 160 * chance(n + 1), (chance(n + 2) - 0.5f) * 1.6f * city.side);
    flower(from, part(t) * 2.2f, light(0.3f + chance(n + 3), 0.3f + 0.7f * chance(n + 4), 0.3f + chance(n + 5), 1), 1);
  }
}
