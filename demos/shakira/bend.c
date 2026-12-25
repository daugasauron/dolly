/* bend: gives a window of shakira's room a shape, by writing its heights to /tmp/shakira/window/ID/shape again and again
 * until it ends; the window is flat again after. It shows that any program can: a shape is 25 by 17 floats.
 * Usage: bend ID flag|roll|drops|breath|wall */
#include <math.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

enum { COLUMNS = 25, ROWS = 17 };
static volatile sig_atomic_t ended;
static void end(int signal) { (void)signal; ended = 1; }

static float height(char kind, float x, float y, float t) {  /* x and y from -1 to 1, y down; pixels toward the eye */
  switch (kind) {
    case 'f': return (x + 1) * 45 * sinf(x * 4.5f - t * 5 + y * 0.7f) + (x + 1) * 14 * sinf(x * 9 - t * 8.3f + y * 2);
    case 'r': return 420 * (1 - cosf(x * 1.15f));                        /* a screen that curves about you */
    case 'b': return 90 * sinf(t * 1.6f) * (1 - x * x) * (1 - y * y);
    case 'w': return 130 * (roundf(fmodf((x + 1) * 4, 2)) - 0.5f);       /* folded as a screen is */
    default: {
      float h = 0;
      for (int drop = 0; drop < 4; drop++) {                             /* rain on it */
        const float turn = floorf((t + drop * 0.55f) / 2.2f), age = fmodf(t + drop * 0.55f, 2.2f);
        const float dx = x - 0.8f * sinf(turn * 12.9f + drop * 4), dy = (y - 0.7f * sinf(turn * 7.3f + drop * 9)) * 0.62f;
        const float r = sqrtf(dx * dx + dy * dy), front = r - age * 0.9f;
        h += 46 * expf(-age * 1.5f) * expf(-front * front * 30) * cosf(front * 16);
      }
      return h;
    }
  }
}

int main(int count, char **words) {
  if (count != 3 || !strchr("frdbw", words[2][0])) return fprintf(stderr, "usage: bend ID flag|roll|drops|breath|wall\n"), 2;
  char path[64];
  snprintf(path, sizeof path, "/tmp/shakira/window/%lu", strtoul(words[1], NULL, 10));
  mkdir(path, 0755);
  strcat(path, "/shape");
  FILE *file = fopen(path, "w");
  if (!file) return perror(path), 1;
  signal(SIGTERM, end), signal(SIGINT, end), signal(SIGHUP, end);
  struct timespec begun, now;
  clock_gettime(CLOCK_MONOTONIC, &begun);
  while (!ended) {
    clock_gettime(CLOCK_MONOTONIC, &now);
    const float t = (float)(now.tv_sec - begun.tv_sec) + (float)(now.tv_nsec - begun.tv_nsec) / 1e9f;
    float heights[ROWS][COLUMNS];
    for (int row = 0; row < ROWS; row++)
      for (int column = 0; column < COLUMNS; column++)
        heights[row][column] = fminf(t * 2, 1) * height(words[2][0], column / 12.0f - 1, row / 8.0f - 1, t);
    if (pwrite(fileno(file), heights, sizeof heights, 0) != sizeof heights) break;
    usleep(8000);
  }
  return unlink(path) != 0;
}
