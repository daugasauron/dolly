/* sound.c: what the city sounds like, made here: a knock for each brick whose speed jumps, the rubble's rumble under it, the room
   about it, and what the program says without words (an engine that takes over, one that ends, a test that passes or fails).
   A program of its own (PLAYER) mixes it, so that a late picture tears no sound; gravity writes to it what happens. */
#include "gravity.h"

enum { KNOCK, RUBBLE, SAID };
struct happens { int what, said; float number[4]; };

#ifndef PLAYER
#include <fcntl.h>
#include <spawn.h>
#include <unistd.h>

extern char **environ;
static int player = -1;

void sound_open(char *program) {
  int in[2];
  if (pipe2(in, O_CLOEXEC)) return;
  pid_t pid;
  posix_spawn_file_actions_t acts;
  posix_spawn_file_actions_init(&acts);
  posix_spawn_file_actions_adddup2(&acts, in[0], 0);
  char *argv[] = {program, NULL};
  if (posix_spawnp(&pid, program, &acts, NULL, argv, environ)) close(in[1]); else player = in[1];
  posix_spawn_file_actions_destroy(&acts);
  close(in[0]);
}

static void tell(struct happens happens) {
  if (player >= 0 && write(player, &happens, sizeof happens) != sizeof happens) close(player), player = -1;
}

void sound_knock(float size, float jump, float pan, float far) { tell((struct happens){KNOCK, 0, {size, jump, pan, far}}); }
/* How much of it falls at once. */
void sound_rubble(float much) {
  static float before;
  if (much == before) return;
  before = much, tell((struct happens){RUBBLE, 0, {much}});
}
void sound_said(int what) { tell((struct happens){SAID, what, {0}}); }

#else
#include <math.h>
#include <poll.h>
#include <stdio.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#ifdef __wasm__
#include <dolly/audio.h>
#endif

enum { RATE = 48000, VOICES = 40, AHEAD = RATE / 8, BLOCK = 512 };
struct voice { float phase[3], step[3], level[3], fade[3], left, right, hiss, hiss_fade, bend; int wait; };
static struct voice voices[VOICES];
static int next_voice;
static float rumble, rumble_to, low, lower;
static uint32_t noise = 1;

static float random_unit(void) {
  noise ^= noise << 13, noise ^= noise >> 17, noise ^= noise << 5;
  return (float)noise * (1.0f / 2147483648.0f) - 1;
}

static struct voice *begin(float level, float pan) {
  struct voice *v = &voices[next_voice];
  next_voice = (next_voice + 1) % VOICES;
  memset(v, 0, sizeof *v);
  v->left = level * sqrtf(0.5f - pan * 0.45f), v->right = level * sqrtf(0.5f + pan * 0.45f), v->bend = 1;
  return v;
}

static void tone(struct voice *v, int i, float hertz, float level, float seconds) {
  v->step[i] = hertz / RATE, v->level[i] = level, v->fade[i] = expf(-1 / (seconds * RATE));
}

/* Stone on stone: three tones that don't fit each other, and a click. SIZE: half its height. */
static void knock(float size, float jump, float pan, float far) {
  const float level = fminf(1, jump / 9) * 7 / (7 + far), hertz = 205 / size * (1 + 0.16f * random_unit());
  if (level < 0.012f) return;
  struct voice *v = begin(level * 0.42f, pan);
  tone(v, 0, hertz * 0.42f, 1.0f, 0.060f);
  tone(v, 1, hertz, 0.55f, 0.034f);
  tone(v, 2, hertz * 2.71f, 0.30f * fminf(1, jump / 5), 0.015f);
  v->hiss = 0.5f * fminf(1, jump / 7), v->hiss_fade = expf(-1 / (0.006f * RATE));
  v->wait = (int)((random_unit() + 1) * 380);
}

static void said(int what) {
  static int passed;
  if (what == SOUND_TAKES_OVER) {
    struct voice *v = begin(0.30f, 0);
    tone(v, 0, 55, 1, 0.50f), tone(v, 1, 82.5f, 0.6f, 0.42f), tone(v, 2, 165, 0.2f, 0.25f);
    v->bend = 1.000012f, passed = 0;
  } else if (what == SOUND_ENDS) {
    struct voice *v = begin(0.50f, 0);
    tone(v, 0, 196, 1, 0.75f), tone(v, 1, 207, 0.8f, 0.75f), tone(v, 2, 98, 0.8f, 0.9f);
    v->bend = 0.99996f, v->hiss = 0.5f, v->hiss_fade = expf(-1 / (0.05f * RATE));
  } else if (what == SOUND_PASSED) {
    static const float steps[5] = {1, 9.0f / 8, 5.0f / 4, 3.0f / 2, 5.0f / 3};
    struct voice *v = begin(0.055f, -0.6f);
    const float hertz = 523.25f * steps[passed % 5] * (float)(1 << (passed / 5 % 3));
    passed++;
    tone(v, 0, hertz, 1, 0.16f), tone(v, 1, hertz * 2, 0.25f, 0.08f);
  } else {
    struct voice *v = begin(0.13f, -0.6f);
    tone(v, 0, 116.5f, 1, 0.20f), tone(v, 1, 123.5f, 1, 0.20f), tone(v, 2, 233, 0.3f, 0.1f);
  }
}

/* The room: four delays that feed themselves, longer to one side than to the other. */
static float delays[2][4][2600];
static int delay_at[2][4];
static float roomy(int side, float in) {
  static const int lengths[2][4] = {{1557, 1617, 1491, 1422}, {1580, 1640, 1514, 1445}};
  static float dull[2][4];
  float out = 0;
  for (int i = 0; i < 4; i++) {
    float *at = &delays[side][i][delay_at[side][i]];
    out += *at;
    dull[side][i] += (*at - dull[side][i]) * 0.45f;
    *at = in + dull[side][i] * 0.80f;
    delay_at[side][i] = (delay_at[side][i] + 1) % lengths[side][i];
  }
  return out * 0.25f;
}

static void mix(float *out, int frames) {
  for (int f = 0; f < frames; f++) {
    float left = 0, right = 0;
    for (int i = 0; i < VOICES; i++) {
      struct voice *v = &voices[i];
      if (v->wait > 0) { v->wait--; continue; }
      if (v->level[0] + v->level[1] + v->level[2] + v->hiss < 0.0004f) continue;
      float s = v->hiss * random_unit();
      v->hiss *= v->hiss_fade;
      for (int k = 0; k < 3; k++) {
        s += v->level[k] * sinf(v->phase[k] * 6.2831853f);
        v->level[k] *= v->fade[k];
        v->step[k] *= v->bend;
        v->phase[k] += v->step[k];
        v->phase[k] -= floorf(v->phase[k]);
      }
      left += s * v->left, right += s * v->right;
    }
    rumble += (rumble_to - rumble) * 0.0002f;
    low += (random_unit() * rumble - low) * 0.016f;
    lower += (low - lower) * 0.030f;
    left += lower * 5, right += lower * 5;
    const float wet_left = roomy(0, left * 0.5f + right * 0.2f), wet_right = roomy(1, right * 0.5f + left * 0.2f);
    out[2 * f] = tanhf(left * 0.8f + wet_left * 0.55f), out[2 * f + 1] = tanhf(right * 0.8f + wet_right * 0.55f);
  }
}

/* What happened, as gravity says it: 0 once gravity is gone. */
static int hear(void) {
  struct pollfd ready = {.fd = 0, .events = POLLIN};
  while (poll(&ready, 1, 0) > 0) {
    struct happens h;
    if (read(0, &h, sizeof h) != sizeof h) return 0;
    if (h.what == KNOCK) knock(h.number[0], h.number[1], h.number[2], h.number[3]);
    else if (h.what == RUBBLE) rumble_to = fminf(0.5f, h.number[0]);
    else said(h.said);
  }
  return 1;
}

/* Keeps an eighth of a second queued. */
int main(void) {
  static float block[2 * BLOCK];
#ifdef __wasm__
  static dolly_audio audio;
  dolly_audio_status status;
  if (dolly_audio_open(&audio) < 0) return 1;
  while (hear() && dolly_audio_get_status(&audio, &status) >= 0) {
    for (int queued = (int)status.queued_frames; queued < AHEAD; queued += BLOCK) {
      mix(block, BLOCK);
      if (dolly_audio_write(&audio, block, BLOCK) < 0) break;
    }
    usleep(8000);
  }
#else
  FILE *file = fopen("sound.raw", "wb");
  while (file && hear()) mix(block, BLOCK), fwrite(block, sizeof block, 1, file), usleep(BLOCK * 1000000L / RATE);
#endif
  return 0;
}
#endif
