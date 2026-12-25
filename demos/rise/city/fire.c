#include "city.h"

/* Tongues of fire, up the walls. */
void flames(building b, float wide) {
  for (int i = 0; i < 130; ++i) {
    const float t = city.time * (0.6f + 0.5f * chance(i)) + chance(i + b.number);
    const float u = part(t), n = floorf(t) + i * 7;
    const float way = chance(n) * 6.28f;
    const float out = sqrtf(chance(n + 0.5f)) * wide * 0.9f * (1 - u * 0.6f);
    const float high = chance(n + 0.25f) * b.tall + u * 22;
    const float hot = fminf(1, u * 6) * (1 - u);
    const float size = (1 - u * 0.7f) * wide * 0.5f + 1.6f;
    spark(at(b.foot.x + cosf(way) * out, high, b.foot.z + sinf(way) * out), size, light(2.4f, 0.8f, 0.14f, hot), 0);
  }
}

/* What glows and flies away with the smoke. */
void embers(building b, float wide) {
  for (int i = 0; i < 60; ++i) {
    const float t = city.time * (0.18f + 0.2f * chance(i)) + chance(i + 9 + b.number);
    const float u = part(t), way = chance(floorf(t) + i * 3) * 6.28f + u * 2;
    const float out = wide * (0.6f + u);
    const vec place = at(b.foot.x + cosf(way) * out + u * u * 60, b.tall * 0.6f + u * 95, b.foot.z + sinf(way) * out + u * u * 26);
    spark(place, 0.55f, light(6, 2.2f * (1 - u), 0.3f, 1 - u), 0);
  }
}

void smoke(building b, float wide) {
  for (int i = 0; i < 46; ++i) {
    const float u = part(city.time * 0.13f + i / 46.0f), way = chance(i * 1.7f + b.number) * 6.28f;
    const float lit = 0.4f * (1 - u) * (1 - u);
    const vec place = at(b.foot.x + cosf(way) * wide * 0.4f + u * u * 90, b.tall + 8 + u * 150, b.foot.z + sinf(way) * wide * 0.4f + u * u * 40);
    spark(place, wide * 0.5f + u * 34, light(0.10f + lit, 0.05f + lit * 0.2f, 0.03f, 1), 0.55f * (1 - u) * fminf(u * 8, 1));
  }
}

/* A house burns while its code does not compile. */
void fire(building b) {
  const float wide = fminf(fminf(b.half, b.deep), 15);
  flames(b, wide);
  embers(b, wide);
  smoke(b, wide);
}
