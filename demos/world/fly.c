/* fly.c: has a changed land.c compiled and its heights made about the eye, lets the old land become the new one, and flies. */
#include "fly.h"
#include "live.h"
#include "start.h"

#include <math.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static char folder[256];
int land_said, error_line = -1;
float land_took, land_filled;
int land_known;
char error_words[160];
static double clock_now, began, changed_when;                /* When the land that is being made was asked for, and the text now waiting. */

/* ---- the lands: the one that is seen and the one it was ---- */
static float field[2][LEVELS][POINTS];
static int from[2][LEVELS][2], changed[2][LEVELS], now_land;
static float highs[2][LEVELS][SIDE * SIDE];                 /* The highest of each 8 by 8 points and those they meet. */
static float centre[2][2], lean[2][2], asked_at[2], asked_lean[2], top[2][LEVELS];           /* The highest of each level. */
static float becomes = 1;                                   /* From the one it was, 0, to this one, 1. */
static float is[5], will[5];                                /* Its sun, mist, snow, green, clouds; those that are shown and those that come. */
static int walls[2], steeps[2][LEVELS];                                        /* Whether a land has any. */
static struct plate engine, coming;                         /* The land that answers, and one whose first heights are awaited. */
static struct live numbers_of, coming_numbers;               /* Of the land that answers, of the one awaited. */
static int sketched;                                        /* The land was drawn in haste: once the hand rests it is made whole. */
static int waits, first = 1, rises, drawn, anew, making_anew, quick; /* Whether numbers can be drawn; are to be sent; are sent; the last change was one. */
static double waited;

/* ---- the eye ---- */
static float home[4] = {-43.1f, 0.36f, 81.7f, 0.06f};       /* Where it begins: a summit in the sun over a shore. */
static float eye[3] = {-43.1f, 0.36f, 81.7f}, yaw = 0.06f, bank, pace, over = 0.36f, turning, rising, steer[3];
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

/* How large half a square must be to reach AWAY, when it lies LEAN of that before the eye. */
static float half_of(float away, float by) { return away > 0 ? away / (0.92f + by) : away / (by - 0.92f); }
static void leaning_now(float *to) { to[0] = 0.6f * sinf(yaw), to[1] = -0.6f * cosf(yaw); }

static float height_in(int land, float x, float z) {
  const float half = fmaxf(half_of(x - centre[land][0], lean[land][0]), half_of(z - centre[land][1], lean[land][1]));
  int level = 3;
  while (level < LEVELS - 1 && half > FINEST * (float)(1 << level) * ACROSS / 2) level++;
  return at_level(land, level, x, z);
}

static float ground(float x, float z) {
  const float is = height_in(now_land, x, z);
  if (becomes >= 1) return is;
  const float was = height_in(1 - now_land, x, z);
  return was + (is - was) * eased();
}

static int aims, holds, rests;                              /* Whether it is held; whether the eye stays where the hand left it. */
static float way;                                           /* Where it goes on to. */

/* A changed land may stand far higher: the eye goes up with it until its peaks are no higher in the picture than those before were. */
static double placed = -9;                                  /* When a button last said where the eye is to be. */
static float sees, sees_from, peaks, own = -1;                        /* How long it still goes; to which height; how steeply it looked up at the peaks, and how high it was over its land, before the first change. */

/* Over all that is ahead in LAND: how steeply FROM looks up at it, or, with a STEEP, from how high it looks up no steeper than that. */
static float ahead_in(int land, float from, float steep) {
  float most = steep > 0 ? -9 : 0;
  for (int k = -4; k <= 4; k++) for (float far = 0.1f; far < 12; far *= 1.06f) {
    const float to = yaw + (float)k * 0.12f, high = height_in(land, eye[0] + sinf(to) * far, eye[2] - cosf(to) * far), deep = far * cosf((float)k * 0.12f);
    most = fmaxf(most, steep > 0 ? high - steep * deep : (high - from) / deep);
  }
  return most;
}

static void see(void) {
  if (first || rises || changed_when - placed < 0.2) return;   /* A button has its own place for the eye. */
  if (own < 0) own = over, peaks = fmaxf(0.35f, fminf(0.6f, ahead_in(1 - now_land, eye[1], 0)));
  rests = 1, way = yaw;                                     /* It stays before what was changed. */
  sees = 4, sees_from = fmaxf(ahead_in(now_land, 0, peaks), fmaxf(0, height_in(now_land, eye[0], eye[2])) + own);
}

void land_steer(float ahead, float turn, float rise) { steer[0] = ahead, steer[1] = turn, steer[2] = rise; }

static float aim[2];                                        /* Where the hand points, right and up of the middle, in lengths of the eye. */
static float held_at[3], held_up, held_right, cruise, ends;                           /* The spot of the land under it, and how high in the picture it stays. */
void land_aim(int on, float right, float up) {
  if (!on || !aims || hypotf(right - aim[0], up - aim[1]) > 0.02f) holds = on ? -1 : 0;
  if (holds < 0 || !on) aim[0] = right, aim[1] = up;
  aims = on;
}

/* How far off the land lies in the direction right and up of the middle, its place in AT; 0: only sky. */
static float land_at(float to, float right, float up, float *at) {
  const float dx = sinf(to) + cosf(to) * right, dz = -cosf(to) + sinf(to) * right;
  for (float far = 0.1f; far < 30; far *= 1.04f) {
    at[0] = eye[0] + dx * far, at[1] = eye[1] + up * far, at[2] = eye[2] + dz * far;
    if (at[1] < fmaxf(0, ground(at[0], at[2]))) return far;
  }
  return 0;
}

/* The spot that is meant: the land under the hand; where only sky or sea is there, the first land that way, or the nearest way that has any. */
static int hold(void) {
  for (int k = 0; k < 24; k++) {
    held_right = aim[0] + (float)((k + 1) / 2) * (k % 2 ? 0.15f : -0.15f), held_up = aim[1];
    while (!land_at(yaw, held_right, held_up, held_at)) held_up -= 0.01f;   /* Ever lower: at last there is the sea. */
    const float dx = sinf(yaw) + cosf(yaw) * held_right, dz = -cosf(yaw) + sinf(yaw) * held_right;
    for (float far = 0.3f; far < 20 && ground(held_at[0], held_at[2]) < 0.004f; far *= 1.03f) {
      held_at[0] = eye[0] + dx * far, held_at[2] = eye[2] + dz * far, held_at[1] = ground(held_at[0], held_at[2]);
      held_up = (held_at[1] - eye[1]) / (far * hypotf(1, held_right));
    }
    if (ground(held_at[0], held_at[2]) >= 0.004f) return 1;
  }
  return 0;
}

/* The eye goes to a place, unless a hand steers. */
enum { GLIDES = 6 };
static float turns_to, goes_to[2], turns;
void land_to(float x, float z, float to, float high) { placed = clock_now, turns = GLIDES, turns_to = to, goes_to[0] = x, goes_to[1] = z, over = high; }
void land_height(float high) { placed = clock_now, own = -1, turns = 0, over = high; }     /* It stays where it is. */
void land_home(void) { land_to(home[0], home[2], home[3], home[1]); }

static int alone;
void land_alone(int on) { alone = on; }
void land_eye(float *x, float *z, float *to) { *x = eye[0], *z = eye[2], *to = yaw; }
void land_go(float x, float z, float to, float high) { eye[0] = x, eye[1] = high, eye[2] = z, yaw = to, over = high, home[0] = x, home[1] = high, home[2] = z, home[3] = to; }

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
  float stops = 0;
  if (steer[0] || steer[1] || steer[2] || aims || alone) turns = sees = 0, own = -1;
  if (turns > 0) sees = 0, own = -1;
  if (holds < 0 && (holds = hold())) cruise = hypotf(held_at[0] - eye[0], held_at[2] - eye[2]), ends = fmaxf(0.3f, cruise * 0.25f), cruise = fmaxf(0.4f, cruise / 3.2f);   /* However far, it is there within six seconds. */
  float lifts = 0, to = yaw;
  if (holds > 0) {                                          /* That spot stays under the hand and comes nearer. */
    const float dx = held_at[0] - eye[0], dz = held_at[2] - eye[2], far = hypotf(dx, dz);
    steer[0] = 1, steer[1] = fmaxf(-1, fminf(1, remainderf(atan2f(dx, -dz) - atanf(aim[0]) - yaw, 6.2831853f) * 2)), steer[2] = 0;
    /* Straight along the line it is seen on, which no land crosses. */
    stops = fmaxf(0, fminf(cruise, (far - ends) * 1.6f)), to = way = atan2f(dx, -dz), lifts = held_at[1] - (held_at[1] - eye[1]) / far * (far - pace * dt), rests = 1;
  } else if (steer[0] || steer[1] || steer[2] || alone || turns > 0) rests = 0;
  if (rests && holds <= 0) stops = 0, to = way;
  const float ease = 1 - expf(-dt * 1.8f), wants = holds > 0 || rests ? stops : (steer[0] > 0 ? 0.75f * steer[0] : steer[0] < 0 ? -0.3f : 0.02f) * (0.5f + over * 2);
  pace += (wants - pace) * (rests && wants < pace ? 1 - expf(-dt * 9) : ease);
  turning += (steer[1] * 0.75f - turning) * (1 - expf(-dt * 3)), rising += (steer[2] - rising) * ease;
  if (turns > 0) {                                          /* Half a turn takes two seconds and a half: the land is there before that. */
    const float starts = fminf(1, (GLIDES - turns) * 2.5f + 0.05f), part = 1 - expf(-dt * 1.6f * starts);
    turns -= dt, yaw += fmaxf(-1.8f, fminf(1.8f, remainderf(turns_to - yaw, 6.2831853f) * 2.5f)) * starts * dt;
    eye[0] += (goes_to[0] - eye[0]) * part, eye[2] += (goes_to[1] - eye[2]) * part;
  }
  yaw += turning * dt, bank += (-turning * 0.28f - bank) * ease;
  over = fminf(6, fmaxf(0.02f, over * expf(rising * dt * 1.1f)));
  eye[0] += sinf(to) * pace * dt, eye[2] -= cosf(to) * pace * dt;
  float high = 0;                                           /* The highest of what comes, that it climbs in time. */
  for (int k = 0; k < 6; k++) {
    const float far = (float)k * (0.05f + fabsf(pace) * 0.35f) * (pace < 0 ? -1 : 1);
    high = fmaxf(high, ground(eye[0] + sinf(to) * far, eye[2] - cosf(to) * far) - (float)k * 0.01f);
  }
  if (holds > 0) eye[1] = lifts, over = fmaxf(0.03f, fminf(2.5f, eye[1] - fmaxf(0, ground(eye[0], eye[2]))));
  else if (sees > 0) sees -= dt, eye[1] += (sees_from - eye[1]) * (1 - expf(-dt * fminf(3, (4 - sees) * 6))), over = fmaxf(0.02f, sees_from - high);
  else if (rests) over = eye[1] - fmaxf(0, ground(eye[0], eye[2]));
  else eye[1] += (high + over - eye[1]) * (1 - expf(-dt * (high + over > eye[1] || turns > 0 ? 2.6f : 0.9f)));
  const float least = fmaxf(0, ground(eye[0], eye[2])) + 0.022f;
  if (eye[1] < least) eye[1] = least;
}

/* ---- the engines ---- */
static void first_points(int *to, int level) {
  const float step = FINEST * (float)(1 << level);
  for (int a = 0; a < 2; a++) to[a] = (int)floorf((eye[a * 2] / step + asked_lean[a] * ACROSS / 2) / SNAP) * SNAP - ACROSS / 2;
}

static int send_ask(struct plate *to, int all) {
  struct ask ask = {.anew = all, .upright = walls[now_land]};
  memcpy(ask.k, to == &coming ? coming_numbers.value : numbers_of.value, sizeof ask.k);
  leaning_now(asked_lean);
  for (int level = 0; level < LEVELS; level++) first_points(ask.from[level], level);
  asked_at[0] = eye[0], asked_at[1] = eye[2], waited = 0, waits = 1;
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
      centre[land][0] = asked_at[0], centre[land][1] = asked_at[1], memcpy(lean[land], asked_lean, sizeof asked_lean), waits = 0;
      will[0] = answer.sun, will[1] = answer.mist, will[2] = answer.snow, will[3] = answer.green, will[4] = answer.clouds;
      if (of == &coming) drawn = answer.drawn;
      if (of == &coming || making_anew) land_filled = answer.took, land_said = answer.torn ? TORN : making_anew ? DRAWN_ANEW : STANDS;
      return 1;
    }
    if (answer.level >= LEVELS || !hear_all(of->out, field[land][answer.level], sizeof field[0][0])) return -1;
    memcpy(from[land][answer.level], answer.from, sizeof answer.from), changed[land][answer.level] = 1;
    float most = 0.05f;
    for (int b = 0; b < SIDE * SIDE; b++) {
      float high = -2;                                      /* As world.mojo's FLOOR. */
      for (int j = 0; j <= SNAP; j++) for (int i = 0; i <= SNAP; i++)
        high = fmaxf(high, field[land][answer.level][((b / SIDE * SNAP + j) & (ACROSS - 1)) * ACROSS + ((b % SIDE * SNAP + i) & (ACROSS - 1))]);
      highs[land][answer.level][b] = high, most = fmaxf(most, high);
    }
    top[land][answer.level] = most;
    /* How often does a wall stand between two flat places? */
    if (answer.level >= 1 && answer.level <= 4) {
      const float *h = field[land][answer.level];
      int steep = 0;
      for (int i = 2; i < POINTS - 2; i++) steep += fabsf(h[i] - h[i - 1]) > 0.012f && fabsf(h[i] - h[i - 1]) < 5 && fabsf(h[i + 1] - h[i]) < 0.0005f && fabsf(h[i - 1] - h[i - 2]) < 0.0005f;
      steeps[land][answer.level] = steep;
      walls[land] = 0;
      for (int k = 1; k <= 4; k++) walls[land] |= steeps[land][k] > 200;
      if (making_anew && sketched) walls[land] = walls[1 - land];   /* A sketch's points are half made up. */
    }
    if (++levels == 3) break;                               /* A picture: each is a quarter of a megabyte. */
  }
  return 0;
}

static struct plate compiler;
static char *waiting;
static int warming, warmed, loaded;                         /* LOADED: it has run once, so it need not be fetched again. */
static char making[9];                                      /* The program that is awaited: named after its text without numbers, so one made before takes the new ones. */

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
  if (compiler.pid > 0 && warming == 1) land_said = LOADING;
}

static int start_land(const char *name, struct plate *out) {
  char path[300];
  snprintf(path, sizeof path, "%s/land.%s", folder, name);
  char *argv[] = {path, NULL};
  put_out(out);
  return start(argv, out) && send_ask(out, 0);
}

static void begin_compiler(void) {
  char path[300];
  snprintf(path, sizeof path, "%s/land.c", folder);
  FILE *file = fopen(path, "wb");
  if (file) fputs(waiting, file), fclose(file);
  live_read(waiting, &coming_numbers, NULL);
  free(waiting), waiting = NULL;
  live_name(&coming_numbers, making), snprintf(path, sizeof path, "%s/land.%s", folder, making);
  error_line = -1, error_words[0] = 0, land_said = loaded ? COMPILING : LOADING, began = changed_when;
  if ((land_known = !access(path, X_OK))) land_said = HEIGHTS, waits = 0, start_land(making, &coming);
  else run_compiler(making), warmed = 1;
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
    compiler = (struct plate){0}, loaded = 1;
    if (warming == 1) { warming = 2, error_line = -1; return; }
    if (status) land_said = NOT_C;
    else land_said = HEIGHTS, waits = 0, start_land(making, &coming);
  }
}

static int fell;                                            /* How many lands were given up. */
float land_since(void) { return (float)(clock_now - changed_when); }
int land_fell(void) { return fell; }

void land_tick(double now, double dt) {
  clock_now = now;
  waited += dt;                                             /* Turns of this loop, not the clock: a card that compiles holds it for seconds. */
  if (waiting && compiler.pid <= 0 && coming.pid <= 0) {
    static struct live now_read;
    live_read(waiting, &now_read, NULL);
    if (engine.pid > 0 && drawn && !strcmp(now_read.shape, numbers_of.shape)) {
      if (land_said == LOADING || land_said == NOT_C || land_said == FELL) land_said = QUIET;
      for (int k = 0; k < now_read.count; k++) {
        const int light = now_read.light[k];
        if (now_read.value[k] == numbers_of.value[k]) continue;
        if (light) will[abs(light) - 1] = light < 0 ? -now_read.value[k] : now_read.value[k], land_said = LIT;
        else anew = 1;
      }
      numbers_of = now_read;
      error_line = -1;
      free(waiting), waiting = NULL;
    } else begin_compiler();
  }
  hear_compiler();
  becomes = fminf(1, becomes + (float)dt / (rises ? 4.0f : quick ? 0.2f : coming.pid > 0 ? 0.6f : 1.2f));
  for (int k = 0; k < 5 && !first; k++) is[k] += (will[k] - is[k]) * (1 - expf(-(float)dt * (quick || land_said == LIT ? 9 : rises ? 0.9f : 2.2f)));
  if (rises && becomes >= 1) rises = 0;
  if (!first && !warmed && compiler.pid <= 0) run_compiler("warm"), warmed = 1, warming = 1;   /* The first picture is there: a change is not to wait for the compiler to be fetched. */
  if (coming.pid > 0) {                                     /* The land that is seen stands still until the new one is whole. */
    const int got = becomes < 1 ? 0 : hear(&coming, 1 - now_land);
    if (got > 0) {
      put_out(&engine);
      engine = coming, coming = (struct plate){0}, now_land = 1 - now_land, becomes = 0, quick = 0, numbers_of = coming_numbers, sketched = 0, see();
      if (!drawn) { char own[300]; snprintf(own, sizeof own, "%s/land.%s", folder, making); unlink(own); }
      if (first) first = 0, rises = 1, land_said = QUIET;
      land_took = (float)(clock_now - began);
    } else if (got < 0 || (becomes >= 1 && waited > 6)) {
      put_out(&coming);
      land_said = FELL, waits = 0, fell++;
    }
  } else if (engine.pid > 0) {
    const int got = !waits || (making_anew && becomes < 1) ? 0 : hear(&engine, making_anew ? 1 - now_land : now_land);
    if (got < 0 || (waits && waited > 6)) put_out(&engine), land_said = FELL, waits = making_anew = 0, fell++;
    if (got > 0 && making_anew) now_land = 1 - now_land, becomes = 0, quick = 1, making_anew = 0, see();
    float lies[2];
    leaning_now(lies);
    const float turned = fmaxf(fabsf(lies[0] - lean[now_land][0]), fabsf(lies[1] - lean[now_land][1])) * FINEST * ACROSS / 2;
    if (engine.pid > 0 && !waits && anew) send_ask(&engine, 2), making_anew = sketched = 1, anew = 0;
    else if (engine.pid > 0 && !waits && sketched && clock_now - changed_when > 0.3) send_ask(&engine, 1), making_anew = 1, sketched = 0;
    else if (engine.pid > 0 && !waits && fmaxf(turned, fmaxf(fabsf(eye[0] - centre[now_land][0]), fabsf(eye[2] - centre[now_land][1]))) > FINEST * SNAP) send_ask(&engine, 0);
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

const float *land_highs(int level) { return highs[level / LEVELS][level % LEVELS]; }

void land_head(float *head, int width, int height, float horizon) {
  memcpy(head + 16, before, sizeof before);
  const float c = cosf(yaw), s = sinf(yaw), b = cosf(bank), d = sinf(bank);
  const float now[16] = {eye[0], eye[1], eye[2], 0, c * b, d, s * b, (float)height * 0.5f - horizon, -c * d, b, -s * d, (float)(width > height ? height : width) * (width > height ? 0.92f : 1.05f), s, 0, -c, 0};
  memcpy(head, now, sizeof now), memcpy(before, now, sizeof now);
  if (!frames++) memcpy(head + 16, now, sizeof now);
  const float up = fmaxf(0.4f, fminf(is[0], 89)) * 0.0174533f;
  const float more[] = {eased(), 0, -0.95f * cosf(up), sinf(up), 0.312f * cosf(up), is[1], is[2], is[3], highest(), (float)fmod(clock_now, 1000),
    (float)((walls[now_land] ? 1 : 0) + (becomes < 1 && walls[1 - now_land] ? 2 : 0)), is[4], centre[now_land][0], centre[now_land][1], centre[1 - now_land][0], centre[1 - now_land][1], 0,
    lean[now_land][0], lean[now_land][1], lean[1 - now_land][0], lean[1 - now_land][1]};
  const float dome = head[56];                              /* The picture's own. */
  memcpy(head + 40, more, sizeof more), head[56] = dome;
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
  live_name(&coming_numbers, making);
  if (!start_land(making, &coming)) return 0;
  /* Until it is here there is only the sea about the eye, just before sunrise. */
  for (int land = 0; land < 2; land++) {
    centre[land][0] = asked_at[0], centre[land][1] = asked_at[1], memcpy(lean[land], asked_lean, sizeof asked_lean);
    for (int level = 0; level < LEVELS; level++) first_points(from[land][level], level);
  }
  for (int k = 0; k < coming_numbers.count; k++) if (coming_numbers.light[k] > 0) will[coming_numbers.light[k] - 1] = coming_numbers.value[k];
  memcpy(is, will, sizeof is), is[0] = fminf(will[0], 1.5f), land_said = OPENS;
  return 1;
}
