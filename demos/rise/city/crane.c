#include "city.h"

/* Somebody welds up there. */
void welder(building b, int which) {
  const float t = city.time * 1.7f + which * 0.23f + b.number * 7;
  const float u = part(t);
  const float way = chance(floorf(t) + which * 3.1f + b.number) * 6.28f;
  const float along = b.half * (chance(floorf(t * 0.4f) + b.number) - 0.5f);
  const vec from = at(b.foot.x + along, b.tall + 1, b.foot.z);
  const vec thrown = at(cosf(way) * u * 4, 3 * u - 7 * u * u, sinf(way) * u * 4);
  spark(plus(from, thrown, 1), 0.55f * (1 - u) + 0.1f, light(5, 3.2f, 1.4f, 1), 0);
}

/* A crane stands at each house that the compiler is at work on. */
void crane(building b) {
  const float high = b.tall + 13 + 6 * b.number;
  const float turn = city.time * (0.25f + 0.3f * b.number) + b.number * 6;
  const float reach = 7 + b.half;
  const ink yellow = light(1.1f, 0.62f, 0.13f, 1);
  const vec foot = at(b.foot.x + b.half * 0.92f, 0, b.foot.z + b.deep * 0.92f);
  const vec top = at(foot.x, high, foot.z);
  const vec way = at(cosf(turn), 0, sinf(turn));
  const vec hook = plus(top, way, reach * (0.5f + 0.4f * sinf(city.time * 0.7f + b.number * 9)));
  line(foot, top, 0.35f, 0, yellow, -1);
  line(plus(top, way, -5), plus(top, way, reach), 0.3f, 0, yellow, -1);
  line(hook, at(hook.x, high * 0.45f + 4, hook.z), 0.08f, 0, light(0.5f, 0.45f, 0.35f, 1), -1);
  spark(plus(top, at(0, 1, 0), 1), 1.6f, light(3, 0.25f, 0.1f, 1), 0);
  for (int i = 0; i < 5; ++i) welder(b, i);
}
