/* Where the eye and the sun stand: world.wgsl's World. */
#pragma once
typedef struct { float x, y, z; } vec;
static vec cross(vec a, vec b) { return (vec){a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x}; }
static float dot(vec a, vec b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static vec unit(vec a) { const float l = 1 / sqrtf(dot(a, a)); return (vec){a.x * l, a.y * l, a.z * l}; }

#ifndef WORDS
#define WORDS 19
#endif
static float words[WORDS][4]; /* world.wgsl's World. */
static void set(int at, float a, float b, float c, float d) { words[at][0] = a, words[at][1] = b, words[at][2] = c, words[at][3] = d; }
static vec eye, right, up, back;
static float wide, high;
static vec aim; /* The place on the ground the eye walks round. */
static void look(const float *from, unsigned width, unsigned height) {
  const vec to = {aim.x, from[3], aim.z};
  eye = (vec){to.x + from[2] * cosf(from[1]) * sinf(from[0]), to.y + from[2] * sinf(from[1]), to.z + from[2] * cosf(from[1]) * cosf(from[0])};
  if (eye.y < 1) eye.y = 1;
  back = unit((vec){eye.x - to.x, eye.y - to.y, eye.z - to.z}), right = unit(cross((vec){0, 1, 0}, back)), up = cross(back, right);
  high = tanf(0.40f), wide = high * width / height;
  if (width < height) wide = tanf(0.36f), high = wide * height / width;
  const float a = 1 / wide, b = 1 / high;
  set(0, right.x * a, up.x * b, 0, -back.x), set(1, right.y * a, up.y * b, 0, -back.y), set(2, right.z * a, up.z * b, 0, -back.z);
  set(3, -dot(right, eye) * a, -dot(up, eye) * b, 0.1f, dot(back, eye));
}
static void sun_from(vec sun, float reach, vec middle) {
  const vec x = unit(cross((vec){0, 1, 0}, sun)), y = cross(sun, x);
  const float k = 1 / reach;
  set(4, x.x * k, y.x * k, sun.x * k / 2, 0), set(5, x.y * k, y.y * k, sun.y * k / 2, 0), set(6, x.z * k, y.z * k, sun.z * k / 2, 0);
  set(7, -dot(x, middle) * k, -dot(y, middle) * k, 0.5f - dot(sun, middle) * k / 2, 1);
}

static vec sight(float x, float y, unsigned width, unsigned height) {
  const float a = (x / width * 2 - 1) * wide, b = (1 - y / height * 2) * high;
  return unit((vec){right.x * a + up.x * b - back.x, right.y * a + up.y * b - back.y, right.z * a + up.z * b - back.z});
}
