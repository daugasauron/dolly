/* What moves in the city beside its houses: cranes, fire, fireworks, birds; and the sun. */
typedef struct { float red, green, blue; } ink;
typedef struct { vec foot; float half, deep, tall, number; } building;
static struct { float time, night, side; } city; /* seconds since it began, 0 by day and 1 by night, half the island's side */

/* A line in the air: how wide, how high it arches, where on it its bright end is (-1: all of it). */
static void line(vec from, vec to, float wide, float arch, ink colour, float head);
/* A point of light; what hides more than 0 is smoke. */
static void spark(vec at, float size, ink colour, float hides);
static ink light(float red, float green, float blue, float by) { return (ink){red * by, green * by, blue * by}; }
static float part(float x) { return x - floorf(x); }

/* Somebody welds up there. */
static void welder(building b, int which) {
  const float t = city.time * 1.7f + which * 0.23f + b.number * 7;
  const float u = part(t);
  const float way = hash(floorf(t) + which * 3.1f + b.number) * 6.28f;
  const float along = b.half * (hash(floorf(t * 0.4f) + b.number) - 0.5f);
  const vec from = vec3(b.foot.x + along, b.tall + 1, b.foot.z);
  const vec thrown = vec3(cosf(way) * u * 4, 3 * u - 7 * u * u, sinf(way) * u * 4);
  spark(plus(from, thrown, 1), 0.55f * (1 - u) + 0.1f, light(5, 3.2f, 1.4f, 1), 0);
}

/* A crane stands at each house that the compiler is at work on. */
static void crane(building b) {
  const float high = b.tall + 13 + 6 * b.number;
  const float turn = city.time * (0.25f + 0.3f * b.number) + b.number * 6;
  const float reach = 7 + b.half;
  const ink yellow = light(1.1f, 0.62f, 0.13f, 1);
  const vec foot = vec3(b.foot.x + b.half * 0.92f, 0, b.foot.z + b.deep * 0.92f);
  const vec top = vec3(foot.x, high, foot.z);
  const vec way = vec3(cosf(turn), 0, sinf(turn));
  const vec hook = plus(top, way, reach * (0.5f + 0.4f * sinf(city.time * 0.7f + b.number * 9)));
  line(foot, top, 0.35f, 0, yellow, -1);
  line(plus(top, way, -5), plus(top, way, reach), 0.3f, 0, yellow, -1);
  line(hook, vec3(hook.x, high * 0.45f + 4, hook.z), 0.08f, 0, light(0.5f, 0.45f, 0.35f, 1), -1);
  spark(plus(top, vec3(0, 1, 0), 1), 1.6f, light(3, 0.25f, 0.1f, 1), 0);
  for (int i = 0; i < 5; ++i) welder(b, i);
}

/* Tongues of fire, up the walls. */
static void flames(building b, float wide) {
  for (int i = 0; i < 130; ++i) {
    const float t = city.time * (0.6f + 0.5f * hash(i)) + hash(i + b.number);
    const float u = part(t), n = floorf(t) + i * 7;
    const float way = hash(n) * 6.28f;
    const float out = sqrtf(hash(n + 0.5f)) * wide * 0.9f * (1 - u * 0.6f);
    const float high = hash(n + 0.25f) * b.tall + u * 22;
    const float hot = fminf(1, u * 6) * (1 - u);
    const float size = (1 - u * 0.7f) * wide * 0.5f + 1.6f;
    spark(vec3(b.foot.x + cosf(way) * out, high, b.foot.z + sinf(way) * out), size, light(2.4f, 0.8f, 0.14f, hot), 0);
  }
}

/* What glows and flies away with the smoke. */
static void embers(building b, float wide) {
  for (int i = 0; i < 60; ++i) {
    const float t = city.time * (0.18f + 0.2f * hash(i)) + hash(i + 9 + b.number);
    const float u = part(t), way = hash(floorf(t) + i * 3) * 6.28f + u * 2;
    const float out = wide * (0.6f + u);
    const vec place = vec3(b.foot.x + cosf(way) * out + u * u * 60, b.tall * 0.6f + u * 95, b.foot.z + sinf(way) * out + u * u * 26);
    spark(place, 0.55f, light(6, 2.2f * (1 - u), 0.3f, 1 - u), 0);
  }
}

static void smoke(building b, float wide) {
  for (int i = 0; i < 46; ++i) {
    const float u = part(city.time * 0.13f + i / 46.0f), way = hash(i * 1.7f + b.number) * 6.28f;
    const float lit = 0.4f * (1 - u) * (1 - u);
    const vec place = vec3(b.foot.x + cosf(way) * wide * 0.4f + u * u * 90, b.tall + 8 + u * 150, b.foot.z + sinf(way) * wide * 0.4f + u * u * 40);
    spark(place, wide * 0.5f + u * 34, light(0.10f + lit, 0.05f + lit * 0.2f, 0.03f, 1), 0.55f * (1 - u) * fminf(u * 8, 1));
  }
}

/* A house burns while its code does not compile. */
static void fire(building b) {
  const float wide = fminf(fminf(b.half, b.deep), 15);
  flames(b, wide);
  embers(b, wide);
  smoke(b, wide);
}

/* One of them, `age` seconds after it went off. */
static void flower(vec from, float age, ink colour, float size) {
  const float fades = (1 - age / 2.2f) * (1 - age / 2.2f);
  for (int i = 0; i < 90; ++i) {
    const float up = 1 - 2 * (i + 0.5f) / 90, turn = i * 2.39996f, wide = sqrtf(1 - up * up);
    const vec way = vec3(cosf(turn) * wide, up, sinf(turn) * wide);
    for (int tail = 0; tail < 4; ++tail) {
      const float then = fmaxf(age - tail * 0.05f, 0);
      const float far = 46 * size * (1 - expf(-then * 2.4f));
      const vec star = plus(plus(from, way, far), vec3(0, -1, 0), then * then * 6 * size);
      const float bright = 2.4f * fades / (1 + tail);
      spark(star, (1.5f - 0.25f * tail) * size, light(colour.red, colour.green, colour.blue, bright), 0);
    }
  }
}

/* `age` seconds since a house that burnt stands again. */
static void fireworks(building b, float age) {
  for (int i = 0; i < 9; ++i) {
    const float since = age - i * 0.35f, n = i * 3.7f + b.number * 50;
    if (since < 0 || since > 2.2f) continue;
    const vec from = vec3(b.foot.x + (hash(n) - 0.5f) * 90, b.tall + 30 + 70 * hash(n + 1), b.foot.z + (hash(n + 2) - 0.5f) * 90);
    flower(from, since, light(0.3f + hash(n + 3), 0.3f + 0.7f * hash(n + 4), 0.3f + hash(n + 5), 1), 0.7f);
  }
}

/* Where bird number `n` is now: all follow one way round the towers, each a little late. */
static vec bird_flies(float n) {
  const float t = city.time * 0.11f - n * 0.006f;
  const float round = city.side * (0.75f + 0.25f * sinf(t * 1.7f));
  const vec middle = vec3(cosf(t * 2) * round, 95 + 22 * sinf(t * 3.1f), sinf(t * 2) * round);
  const vec own = vec3(hash(n) - 0.5f, hash(n + 50) - 0.5f, hash(n + 90) - 0.5f);
  return plus(middle, own, 34);
}

/* A flock over the roofs, by day. */
static void birds(void) {
  if (city.night > 0.8f) return;
  for (int i = 0; i < 40; ++i) {
    const vec body = bird_flies(i);
    const float beats = sinf(city.time * 9 + i * 1.3f) * 1.3f;
    const ink dark = light(-0.5f, -0.5f, -0.5f, 1);
    line(plus(body, vec3(-2, beats, 0), 1), body, 0.22f, 0, dark, -1);
    line(body, plus(body, vec3(2, beats, 0), 1), 0.22f, 0, dark, -1);
  }
}

/* Where the sun stands, or the moon at night. */
static vec sun_stands(float night) {
  if (night > 0.5f) return vec3(-0.45f, 0.62f, 0.40f);
  const float high = mixed(0.235f, 0.02f, night * 2);
  return vec3(-0.74f, high, 0.62f);
}

/* How strong its light is, and of what colour. */
static float sun_shines(float night) {
  if (night > 0.5f) return 0.20f * (night * 2 - 1);
  return 3.4f * powf(1 - night * 2, 0.7f);
}

static ink sun_colour(float night) {
  if (night > 0.5f) return light(0.55f, 0.72f, 1, 1);
  const float day = 1 - night * 2;
  return light(1, mixed(0.45f, 0.74f, day), mixed(0.16f, 0.43f, day), 1);
}
