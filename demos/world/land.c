/* How high the land is, in km. The sea is at 0. */
float height(float x, float z) {
  float high = -1.7, size = 2, close = 0.12, rough = 1;
  for (int i = 0; i < 12; i++) {
    float ridge = 1 - fabsf(noise(x * close, z * close));
    ridge *= ridge * rough;
    high  += size * ridge;
    rough  = fminf(1, ridge * 2);
    size  *= 0.5;
    close *= 2.07;
  }
  if (high > 0) high *= fminf(1, 0.2 + high);
  return high;
}

float sun    = 7;     /* degrees over the horizon */
float mist   = 0.4;   /* in the valleys */
float snow   = 0.9;   /* lies above this, in km */
float green  = 0.7;   /* how much grows */
float clouds = 0.45;  /* how much of the sky */
