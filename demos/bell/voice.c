// bell-voice SAYS: sounds the bodies whose tones it is told, until SAYS ends with `end`. Others append lines to the file SAYS:
//   body TONES          what rings from now on (bell-tones wrote it); what rang before is let go
//   room X Y Z SECONDS  it stands in a room of that size which rings so long; `room 0 0 0 0` in the open
//   ear METRES PAN      how far off the ear is, and from -1 left to 1 right where it hears the bell
//   hit POINT SPEED     the clapper meets that point of the skin, in metres a second
//   one TONE LOUD       that tone alone, as if a hand had drawn it out of the bell
//   still               a hand is laid on it
// bell-voice --wav TONES WAV POINT SPEED SECONDS: the same into a file.
#include <fcntl.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#ifdef __wasm__
#include "speaker.h"
#else
#include <stdatomic.h>
#define SPEAKER_TICK 64
#endif
#define RATE 48000
#define TONES 64
typedef struct { float hertz, seconds, air, scale; } Tone;
typedef struct { int tones, points; float kilograms, cube, loud; Tone tone[TONES]; int16_t *shape; } Body;
typedef struct { float x, y, turn_x, turn_y, fade, left, right; } Swing; // a tone as a turning arrow
static Body body;
static Swing now[TONES], before[TONES];
static float leaves, far = 1, pan, hand; // `leaves`: of the body that rang before, what is left

static int read_body(const char *path, Body *b) {
  FILE *f = fopen(path, "rb"); int32_t n[2]; memset(b, 0, sizeof *b); if (!f) return 0;
  int good = fread(n, 4, 2, f) == 2 && n[0] > 0 && n[0] <= TONES && n[1] > 0 && n[1] < 4000000 && fread(&b->kilograms, 4, 2, f) == 2 && fread(b->tone, sizeof(Tone), (size_t)n[0], f) == (size_t)n[0];
  if (good) b->tones = n[0], b->points = n[1], b->shape = malloc(2 * (size_t)n[0] * n[1]), good = b->shape && fread(b->shape, 2 * (size_t)n[1], (size_t)n[0], f) == (size_t)n[0];
  fclose(f); return good;
}
// The clapper: an iron ball of a thirtieth of the bell's weight. How long the two touch is Hertz's (swarm/struck works alike).
static float ball(const Body *b) { return b->kilograms / 30; }
static float touches(const Body *b, float speed) {
  const float m = ball(b), radius = cbrtf(3 * m / (4 * 3.14159f * 7200)), give = (1 - 0.34f * 0.34f) / 105e9f + (1 - 0.27f * 0.27f) / 170e9f;
  return 2.87f * powf(m * m * give * give / (radius * speed), 0.2f);
}
// What a push gives a tone: less the quicker it swings while the two touch.
static float wakes(float hertz, float lasts) { const float x = 2 * hertz * lasts; return fabsf(x - 1) < 1e-3f ? 0.785f : fabsf(cosf(1.5708f * x) / (1 - x * x)); }
static float woken(const Body *b, int t, int point, float speed) {
  return b->tone[t].scale * b->shape[(size_t)t * b->points + point] * ball(b) * 1.5f * speed * wakes(b->tone[t].hertz, touches(b, speed)) * b->tone[t].air * 5.7f;
}
static void take(const char *path) {
  Body b; if (!read_body(path, &b)) { fprintf(stderr, "bell-voice: %s has no tones\n", path); free(b.shape); return; }
  // Chosen: a blow of 1 m/s where it wakes most fills half of the loudspeaker, whatever the bell weighs.
  float most = 1e-9f; for (int p = 0; p < b.points; p += 1 + b.points / 500) { float sum = 0; for (int t = 0; t < b.tones; t++) { const float w = woken(&b, t, p, 1); sum += w * w; } most = fmaxf(most, sqrtf(sum)); }
  b.loud = 0.22f / most;
  // More tones of the same body: those it has already ring on.
  const int same = b.points == body.points && b.tones > body.tones && body.tones && fabsf(b.tone[0].hertz - body.tone[0].hertz) < 0.01f; const int had = body.tones;
  free(body.shape), body = b, memcpy(before, now, sizeof now), leaves = same ? 0 : 1, hand = 0;
  for (int t = 0; t < TONES; t++) {
    Swing *s = &now[t]; const Tone *n = &b.tone[t]; *s = (Swing){0}; if (t >= b.tones || n->hertz > 20000) continue;
    const float a = 2 * 3.14159265f * n->hertz / RATE, f = expf(-6.91f / (fmaxf(n->seconds, 0.01f) * RATE)), side = 0.35f * sinf(2.4f * t);
    s->turn_x = cosf(a) * f, s->turn_y = sinf(a) * f, s->left = sqrtf(0.5f + side / 2), s->right = sqrtf(0.5f - side / 2); if (same && t < had) s->x = before[t].x, s->y = before[t].y; // each tone leaves the bell its own way
  }
}
static void hit(int point, float speed) {
  if (!body.tones || point < 0 || point >= body.points || !(speed > 0)) return;
  hand = 0; speed = fminf(speed, 8); for (int t = 0; t < body.tones; t++) now[t].y += woken(&body, t, point, speed) * body.loud;
}

// The room: eight echoes that feed each other, from swarm/struck's.
static struct { float *line[8], keep[8], dull[8], loud; int length[8], at; } room;
static void echo(float in, float *left, float *right) {
  float x[8], sum = 0;
  for (int i = 0; i < 8; i++) { const float v = room.line[i][room.at % room.length[i]]; room.dull[i] += 0.62f * (v - room.dull[i]); x[i] = room.dull[i] * room.keep[i], sum += x[i]; }
  *left = x[0] - x[1] + x[2] - x[3], *right = x[4] - x[5] + x[6] - x[7];
  for (int i = 0; i < 8; i++) room.line[i][room.at % room.length[i]] = x[i] - sum / 4 + (i % 2 ? in : -in) * 0.35f;
  room.at++;
}
static void make_room(float x, float y, float z, float seconds) {
  static const float spread[8] = {0.61f, 0.73f, 0.87f, 1.0f, 1.13f, 1.29f, 1.47f, 1.71f}; room.loud = 0; if (!(seconds > 0)) return;
  const float volume = x * y * z, mean = 4 * volume / (2 * (x * y + y * z + x * z)) / 343 * RATE;
  for (int i = 0; i < 8; i++) { room.length[i] = (int)(mean * spread[i]) | 1; room.line[i] = realloc(room.line[i], sizeof(float) * room.length[i]); if (!room.line[i]) return; memset(room.line[i], 0, sizeof(float) * room.length[i]), room.dull[i] = 0, room.keep[i] = powf(10, -3 * room.length[i] / (seconds * RATE)); }
  float l, r, energy = 0; for (int i = 0; i < seconds * RATE; i++) echo(i == 0, &l, &r), energy += l * l + r * r;
  for (int i = 0; i < 8; i++) memset(room.line[i], 0, sizeof(float) * room.length[i]), room.dull[i] = 0;
  room.loud = 1 / (0.057f * sqrtf(volume / seconds)) / sqrtf(energy);
}

static void sound(float *stereo) {
  for (int i = 0; i < SPEAKER_TICK; i++) {
    float left = 0, right = 0;
    for (int set = 0; set < (leaves > 1e-3f ? 2 : 1); set++) {
      Swing *s = set ? before : now; float l = 0, r = 0;
      for (int t = 0; t < TONES; t++) { const float x = s[t].x * s[t].turn_x - s[t].y * s[t].turn_y, y = s[t].x * s[t].turn_y + s[t].y * s[t].turn_x; s[t].x = x, s[t].y = y, l += x * s[t].left, r += x * s[t].right; }
      left += set ? l * leaves : l, right += set ? r * leaves : r;
    }
    leaves *= 0.999f; if (hand) for (int t = 0; t < TONES; t++) now[t].x *= hand, now[t].y *= hand;
    float wet_left = 0, wet_right = 0; if (room.loud > 0) echo((left + right) / 2 * room.loud, &wet_left, &wet_right);
    left = left / far * sqrtf(1 - pan) + wet_left, right = right / far * sqrtf(1 + pan) + wet_right;
    stereo[2 * i] = tanhf(left), stereo[2 * i + 1] = tanhf(right);
  }
}

static atomic_int ended;
static int says = -1;
static void hear(void) {
  static char line[1024]; static size_t have; char got[512]; ssize_t n;
  while ((n = read(says, got, sizeof got)) > 0) for (ssize_t i = 0; i < n; i++) {
    if (got[i] != '\n') { if (have < sizeof line - 1) line[have++] = got[i]; continue; }
    line[have] = 0, have = 0; float a, b, c, d; int p; char path[512];
    if (sscanf(line, "body %511s", path) == 1) take(path);
    else if (sscanf(line, "hit %d %f", &p, &a) == 2) hit(p, a);
    else if (sscanf(line, "one %d %f", &p, &a) == 2) { hand = 0; for (int t = 0; t < TONES; t++) now[t].x = 0, now[t].y = t == p && t < body.tones ? a : 0; }
    else if (sscanf(line, "ear %f %f", &a, &b) == 2) far = fmaxf(a, 0.3f), pan = fmaxf(-0.9f, fminf(0.9f, b));
    else if (sscanf(line, "room %f %f %f %f", &a, &b, &c, &d) == 4) make_room(a, b, c, d);
    else if (!strcmp(line, "still")) hand = 0.9995f;
    else if (!strcmp(line, "end")) ended = 1;
  }
}
#ifdef __wasm__
static void step(float *stereo, int first) { if (first) hear(); sound(stereo); }
#endif
int main(int argc, char **argv) {
  if (argc == 7 && !strcmp(argv[1], "--wav")) {
    take(argv[2]); if (!body.tones) return 1; leaves = 0, hit(atoi(argv[4]), atof(argv[5]));
    const uint32_t frames = (uint32_t)(atof(argv[6]) * RATE) / SPEAKER_TICK * SPEAKER_TICK, bytes = frames * 4, head[11] = {0x46464952, 36 + bytes, 0x45564157, 0x20746d66, 16, 0x20001, RATE, RATE * 4, 0x100004, 0x61746164, bytes};
    FILE *f = fopen(argv[3], "wb"); if (!f) return perror(argv[3]), 1; fwrite(head, 4, 11, f);
    for (uint32_t i = 0; i < frames; i += SPEAKER_TICK) { float s[2 * SPEAKER_TICK]; int16_t o[2 * SPEAKER_TICK]; sound(s); for (int k = 0; k < 2 * SPEAKER_TICK; k++) o[k] = (int16_t)lrintf(s[k] * 32000); fwrite(o, 2, 2 * SPEAKER_TICK, f); }
    return fclose(f) ? 1 : 0;
  }
  if (argc != 2 || (says = open(argv[1], O_RDONLY | O_CREAT, 0644)) < 0) return fprintf(stderr, "usage: bell-voice SAYS\n"), 2;
#ifdef __wasm__
  static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER; static speaker_world world = {step, &lock, &ended, 1536}; speaker_run(&world);
#endif
}
