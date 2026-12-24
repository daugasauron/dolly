/* fly.c: has a changed land.c compiled and its heights made about the eye, lets the old land become the new one, and flies. */
#include "fly.h"
#include "live.h"
#include "start.h"

#include <math.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static char folder[256];
int land_said, error_line = -1;
float land_took, land_filled;
char error_words[160];
static double clock_now, began, changed_when;                /* When the land that is being made was asked for, and the text now waiting. */

/* ---- the lands: the one that is seen and the one it was ---- */
static float field[2][LEVELS][POINTS];
static int from[2][LEVELS][2], changed[2][LEVELS], now_land;
static float centre[2][2], asked_at[2], top[2][LEVELS];           /* The highest of each level. */
static float becomes = 1;                                   /* From the one it was, 0, to this one, 1. */
static float is[4] = {9, 0.4f, 1.2f, 0.7f}, will[4] = {9, 0.4f, 1.2f, 0.7f};
static int walls[2];                                        /* Whether a land has any. */
static struct plate engine, coming;                         /* The land that answers, and one whose first heights are awaited. */
static struct live numbers_of, coming_numbers;               /* Of the land that answers, of the one awaited. */
static int waits, first = 1, drawn, anew, making_anew, quick; /* Whether numbers can be drawn; are to be sent; are sent; the last change was one. */
static double asked;

/* ---- the eye ---- */
static float eye[3] = {-6.0f, 0.2f, -78.4f}, yaw = 0, bank, pace = 0.05f, over = 0.05f, turning, rising, steer[3];
static float before[16];
static int frames;

static float at_level(int land, int level, float x, float z) {
  const float step = FINEST * (float)(1 << level), u = x / step, v = z / step, a = floorf(u), b = floorf(v), s = u - a, t = v - b;
  const int i = (int)a, j = (int)b;
  const float *f = field[land][level];
#define AT(I, J) f[((J) & (ACROSS - 1)) * ACROSS + ((I) & (ACROSS - 1))]
  return (AT(i, j) * (1 - s) + AT(i + 1, j) * s) * (1 - t) + (AT(i, j + 1) * (1 - s) + AT(i + 1, j + 1) * s) * t;
#undef AT
}

/* Drawn numbers follow each other: evenly. */
static float eased(void) { return quick ? becomes : becomes * becomes * (3 - 2 * becomes); }

static float ground(float x, float z) {
  float high[2] = {0, 0};
  for (int k = 0; k < 2; k++) {
    const int land = k ? now_land : 1 - now_land;
    if (!k && becomes >= 1) continue;
    const float d = fmaxf(fabsf(x - centre[land][0]), fabsf(z - centre[land][1]));
    int level = 3;
    while (level < LEVELS - 1 && d > FINEST * (float)(1 << level) * 112) level++;
    high[k] = at_level(land, level, x, z);
  }
  return becomes < 1 ? high[0] + (high[1] - high[0]) * eased() : high[1];
}

void land_steer(float ahead, float turn, float rise) { steer[0] = ahead, steer[1] = turn, steer[2] = rise; }

static int alone;
void land_alone(int on) { alone = on; }
void land_eye(float *x, float *z, float *to) { *x = eye[0], *z = eye[2], *to = yaw; }
void land_height(float high) { over = high; }

/* By itself: slowly about, to where the land is lower, as low as is safe. */
static void steer_alone(void) {
  float side[2];
  for (int k = 0; k < 2; k++) {
    const float to = yaw + (k ? 0.5f : -0.5f);
    side[k] = fmaxf(0, fmaxf(ground(eye[0] + sinf(to) * 0.6f, eye[2] - cosf(to) * 0.6f), ground(eye[0] + sinf(to) * 1.6f, eye[2] - cosf(to) * 1.6f)));
  }
  steer[0] = 0.55f, steer[1] = fmaxf(-0.6f, fminf(0.6f, (side[0] - side[1]) * 1.2f)) + 0.22f * sinf((float)clock_now * 0.17f), steer[2] = (0.16f - over) * 3;
}

static void fly(float dt) {
  if (alone) steer_alone();
  const float ease = 1 - expf(-dt * 1.8f);
  pace += ((steer[0] > 0 ? 0.75f * steer[0] : steer[0] < 0 ? -0.3f : 0.045f) * (0.5f + over * 2) - pace) * ease;
  turning += (steer[1] * 0.75f - turning) * (1 - expf(-dt * 3)), rising += (steer[2] - rising) * ease;
  yaw += turning * dt, bank += (-turning * 0.28f - bank) * ease;
  over = fminf(2.5f, fmaxf(0.02f, over * expf(rising * dt * 1.1f)));
  eye[0] += sinf(yaw) * pace * dt, eye[2] -= cosf(yaw) * pace * dt;
  float high = 0;                                           /* The highest of what comes, that it climbs in time. */
  for (int k = 0; k < 6; k++) {
    const float far = (float)k * (0.05f + fabsf(pace) * 0.35f) * (pace < 0 ? -1 : 1);
    high = fmaxf(high, ground(eye[0] + sinf(yaw) * far, eye[2] - cosf(yaw) * far) - (float)k * 0.01f);
  }
  eye[1] += (high + over - eye[1]) * (1 - expf(-dt * (high + over > eye[1] ? 2.6f : 0.9f)));
  const float least = fmaxf(0, ground(eye[0], eye[2])) + 0.012f;
  if (eye[1] < least) eye[1] = least;
}

/* ---- the engines ---- */
static int send_ask(struct plate *to, int all) {
  struct ask ask = {.anew = all};
  memcpy(ask.k, to == &coming ? coming_numbers.value : numbers_of.value, sizeof ask.k);
  for (int level = 0; level < LEVELS; level++) for (int a = 0; a < 2; a++) {
    const float step = FINEST * (float)(1 << level);
    ask.from[level][a] = (int)floorf(eye[a * 2] / step / SNAP) * SNAP - ACROSS / 2;
  }
  asked_at[0] = eye[0], asked_at[1] = eye[2], asked = clock_now, waits = 1;
  return write(to->in, &ask, sizeof ask) == sizeof ask;
}

static int hear_all(int out, void *data, size_t size) {
  for (char *at = data; size > 0;) {
    struct pollfd ready = {.fd = out, .events = POLLIN};
    if (poll(&ready, 1, 1500) <= 0) return 0;
    const ssize_t n = read(out, at, size);
    if (n <= 0) return 0;
    at += n, size -= (size_t)n;
  }
  return 1;
}

/* What an engine answers, into LAND: 1 where that was all of it, -1 where it is gone. */
static int hear(struct plate *of, int land) {
  int levels = 0;
  struct pollfd ready = {.fd = of->out, .events = POLLIN};
  while (poll(&ready, 1, 0) > 0) {
    struct answer answer;
    if (!hear_all(of->out, &answer, sizeof answer)) return -1;
    if (answer.level < 0) {
      centre[land][0] = asked_at[0], centre[land][1] = asked_at[1], waits = 0;
      will[0] = answer.sun, will[1] = answer.mist, will[2] = answer.snow, will[3] = answer.green;
      if (of == &coming) drawn = answer.drawn;
      if (of == &coming || making_anew) land_filled = answer.took, land_said = answer.torn ? TORN : making_anew ? DRAWN_ANEW : STANDS;
      return 1;
    }
    if (answer.level >= LEVELS || !hear_all(of->out, field[land][answer.level], sizeof field[0][0])) return -1;
    memcpy(from[land][answer.level], answer.from, sizeof answer.from), changed[land][answer.level] = 1;
    float most = 0.05f;
    for (int i = 0; i < POINTS; i++) most = fmaxf(most, field[land][answer.level][i]);
    top[land][answer.level] = most;
    if (answer.level == 4) {                                /* 24 m from point to point: where do they stand like walls? */
      int steep = 0;
      for (int i = 0; i < POINTS; i++) steep += (i & (ACROSS - 1)) && fabsf(field[land][4][i] - field[land][4][i - 1]) > 0.1f;
      walls[land] = steep > 700;
    }
    if (++levels == 3) break;                               /* A picture: each is a quarter of a megabyte. */
  }
  return 0;
}

static struct plate compiler;
static char *waiting;
static int numbers, warming;

static void run_compiler(const char *number) {
  char path[300];
  snprintf(path, sizeof path, "%s/build.sh", folder);
  char *argv[] = {"sh", path, folder, (char *)number, NULL};
  if (!start(argv, &compiler)) land_said = NOT_C;
}

void land_compile(const char *text) {
  free(waiting);
  waiting = strdup(text);
  changed_when = clock_now;
}

static void begin_compiler(void) {
  char path[300], number[16];
  snprintf(path, sizeof path, "%s/land.c", folder);
  FILE *file = fopen(path, "wb");
  if (file) fputs(waiting, file), fclose(file);
  live_read(waiting, &coming_numbers, NULL);
  free(waiting), waiting = NULL;
  snprintf(number, sizeof number, "%d", ++numbers);
  error_line = -1, error_words[0] = 0, land_said = COMPILING, began = changed_when;
  run_compiler(number);
}

static int start_land(int number, struct plate *out) {
  char path[300];
  snprintf(path, sizeof path, "%s/land.%d", folder, number);
  char *argv[] = {path, NULL};
  put_out(out);
  return start(argv, out) && send_ask(out, 0);
}

static void hear_compiler(void) {
  static char line[400];
  static size_t size;
  struct pollfd ready = {.fd = compiler.out, .events = POLLIN};
  while (compiler.pid > 0 && poll(&ready, 1, 0) > 0) {
    char bytes[512];
    const ssize_t got = read(compiler.out, bytes, sizeof bytes);
    for (ssize_t i = 0; i < got; i++) {
      if (bytes[i] != '\n') { if (size < sizeof line - 1) line[size++] = bytes[i]; continue; }
      line[size] = 0, size = 0;
      const char *at = strstr(line, "land.c:"), *mark = strstr(line, "error: ");
      if (at && mark && error_line < 0) error_line = atoi(at + 7) - 1, snprintf(error_words, sizeof error_words, "%s", mark + 7);
    }
    if (got > 0) continue;
    int status = 0;
    waitpid(compiler.pid, &status, 0);
    close(compiler.in), close(compiler.out);
    compiler = (struct plate){0};
    if (warming == 1) { warming = 2, error_line = -1; return; }
    if (status) land_said = NOT_C;
    else waits = 0, start_land(numbers, &coming);
    char old[300];
    snprintf(old, sizeof old, "%s/land.%d", folder, numbers - 2);
    if (numbers > 2) unlink(old);
  }
}

void land_tick(double now, double dt) {
  clock_now = now;
  if (waiting && compiler.pid <= 0 && coming.pid <= 0) {
    static struct live now_read;
    live_read(waiting, &now_read, NULL);
    if (engine.pid > 0 && drawn && !strcmp(now_read.shape, numbers_of.shape)) {
      if (memcmp(now_read.value, numbers_of.value, sizeof now_read.value)) numbers_of = now_read, anew = 1;
      if (land_said == COMPILING || land_said == NOT_C || land_said == FELL) land_said = QUIET;
      error_line = -1;
      free(waiting), waiting = NULL;
    } else begin_compiler();
  }
  hear_compiler();
  becomes = fminf(1, becomes + (float)dt / (quick ? 0.2f : coming.pid > 0 ? 0.6f : 1.2f));
  for (int k = 0; k < 4; k++) is[k] += (will[k] - is[k]) * (1 - expf(-(float)dt * (quick ? 9 : 2.2f)));
  if (coming.pid > 0) {                                     /* The land that is seen stands still until the new one is whole. */
    const int got = becomes < 1 ? 0 : hear(&coming, 1 - now_land);
    if (got > 0) {
      put_out(&engine);
      engine = coming, coming = (struct plate){0}, now_land = 1 - now_land, becomes = 0, quick = 0, numbers_of = coming_numbers;
      if (first) becomes = 1, memcpy(is, will, sizeof is), first = 0, land_said = QUIET;
      land_took = (float)(clock_now - began);
    } else if (got < 0 || (becomes >= 1 && clock_now - asked > 6)) {
      put_out(&coming);
      land_said = FELL, waits = 0;
    }
  } else if (engine.pid > 0) {
    const int got = !waits || (making_anew && becomes < 1) ? 0 : hear(&engine, making_anew ? 1 - now_land : now_land);
    if (got < 0 || (waits && clock_now - asked > 6)) put_out(&engine), land_said = FELL, waits = making_anew = 0;
    if (got > 0 && making_anew) now_land = 1 - now_land, becomes = 0, quick = 1, making_anew = 0;
    if (engine.pid > 0 && !waits && anew) send_ask(&engine, 1), making_anew = 1, anew = 0;
    else if (engine.pid > 0 && !waits && fmaxf(fabsf(eye[0] - centre[now_land][0]), fabsf(eye[2] - centre[now_land][1])) > FINEST * SNAP) send_ask(&engine, 0);
  }
  if (!first) fly((float)dt);
}

static float highest(void) {
  float most = 0.05f;
  for (int k = 0; k < LEVELS; k++) most = fmaxf(most, fmaxf(top[now_land][k], becomes < 1 ? top[1 - now_land][k] : 0));
  return most;
}

int land_level(const float **heights) {
  for (int k = 0; k < 2 * LEVELS; k++) {
    if (!changed[k / LEVELS][k % LEVELS]) continue;
    changed[k / LEVELS][k % LEVELS] = 0, *heights = field[k / LEVELS][k % LEVELS];
    return k;
  }
  return -1;
}

void land_head(float *head, int width, int height, float horizon) {
  memcpy(head + 16, before, sizeof before);
  const float c = cosf(yaw), s = sinf(yaw), b = cosf(bank), d = sinf(bank);
  const float now[16] = {eye[0], eye[1], eye[2], 0, c * b, d, s * b, (float)height * 0.5f - horizon, -c * d, b, -s * d, (float)(width > height ? height : width) * (width > height ? 0.92f : 1.05f), s, 0, -c, 0};
  memcpy(head, now, sizeof now), memcpy(before, now, sizeof now);
  if (!frames++) memcpy(head + 16, now, sizeof now);
  const float up = fmaxf(0.4f, fminf(is[0], 89)) * 0.0174533f;
  const float more[] = {eased(), 0, -0.95f * cosf(up), sinf(up), 0.312f * cosf(up), is[1], is[2], is[3], highest(), (float)fmod(clock_now, 1000),
    walls[now_land] || (becomes < 1 && walls[1 - now_land]) ? 0.03f : 9, 0, centre[now_land][0], centre[now_land][1], centre[1 - now_land][0], centre[1 - now_land][1]};
  memcpy(head + 40, more, sizeof more);
  ((int *)head)[41] = now_land;
  for (int k = 0; k < 2 * LEVELS; k++) memcpy((int *)head + 64 + k * 2, from[k / LEVELS][k % LEVELS], 2 * sizeof(int));
}

int land_open(const char *in) {
  static char text[SHAPE];
  char path[300];
  signal(SIGPIPE, SIG_IGN);
  snprintf(folder, sizeof folder, "%s", in), snprintf(path, sizeof path, "%s/land.c", in);
  FILE *file = fopen(path, "rb");
  if (!file) return 0;
  text[fread(text, 1, sizeof text - 1, file)] = 0, fclose(file);
  live_read(text, &coming_numbers, NULL);
  if (!start_land(0, &coming)) return 0;
  run_compiler("warm"), warming = 1;
  return 1;
}
