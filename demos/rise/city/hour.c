#include "city.h"

/* What time it is here: 0 is noon, 0.5 the evening, 1 is night. */
float hour(void) {
  const float began = 0.34f; /* Pull it, and the sun goes round. */
  const float day = 150;     /* seconds */
  const float turn = cosf((city.time / day + began) * 6.2832f);
  return 0.5f - 0.5f * tanhf(turn * 2.2f) / 0.976f;
}

/* Where the sun stands, or the moon at night. */
vec sun_stands(float night) {
  if (night > 0.5f) return at(-0.45f, 0.62f, 0.40f);
  const float high = mixed(0.235f, 0.02f, night * 2);
  return at(-0.74f, high, 0.62f);
}

/* How strong its light is, and of what colour. */
float sun_shines(float night) {
  if (night > 0.5f) return 0.20f * (night * 2 - 1);
  return 3.4f * powf(1 - night * 2, 0.7f);
}

ink sun_colour(float night) {
  if (night > 0.5f) return light(0.55f, 0.72f, 1, 1);
  const float day = 1 - night * 2;
  return light(1, mixed(0.45f, 0.74f, day), mixed(0.16f, 0.43f, day), 1);
}
