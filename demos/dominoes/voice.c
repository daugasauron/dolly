/* The room's own sound: struck.c's things, mixed as the speakers ask for them, and a bell. */
#include "speaker.h"
#include "struck.h"
#include <math.h>
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static atomic_int ended;
/* A bell's partials: hum, prime, tierce, quint, nominal and above; the low ones last. */
enum { PARTIALS = 9 };
static const float ratio[PARTIALS] = {0.5f, 1.0f, 1.19f, 1.5f, 2.0f, 2.51f, 2.66f, 3.01f, 4.17f}, loud[PARTIALS] = {0.5f, 0.6f, 0.8f, 0.3f, 1.0f, 0.35f, 0.3f, 0.35f, 0.2f}, seconds[PARTIALS] = {9, 6, 4.5f, 3.2f, 3.4f, 2, 1.8f, 1.5f, 0.8f};
static float swing[PARTIALS][2], turn[PARTIALS][2], fades[PARTIALS];
static _Atomic float struck_now;
void voice_bell(float much) { float was = atomic_load(&struck_now); while (much > was && !atomic_compare_exchange_weak(&struck_now, &was, much)) {} }
/* What the bell adds comes after struck.c's own limit: bent once more, never over full scale. */
static float bent(float v) { float a = fabsf(v); return a < 0.8f ? v : copysignf(1 - 0.04f / (a - 0.6f), v); }
void voice_mix(float *stereo, int frames) {
  struck_mix(stereo, frames);
  const float much = atomic_exchange(&struck_now, 0);
  for (int k = 0; k < PARTIALS; k++) {
    if (!fades[k]) { const float w = 6.2831853f * 587.3f * ratio[k] / 48000; turn[k][0] = cosf(w), turn[k][1] = sinf(w), fades[k] = expf(-3 / (seconds[k] * 48000)); }
    swing[k][1] += much * loud[k];
    if (fabsf(swing[k][0]) + fabsf(swing[k][1]) < 1e-5f) continue;
    for (int i = 0; i < frames; i++) {
      const float c = (swing[k][0] * turn[k][0] - swing[k][1] * turn[k][1]) * fades[k], s = (swing[k][0] * turn[k][1] + swing[k][1] * turn[k][0]) * fades[k];
      swing[k][0] = c, swing[k][1] = s, stereo[2 * i] += c, stereo[2 * i + 1] += c;
    }
  }
  for (int i = 0; i < 2 * frames; i++) stereo[i] = bent(stereo[i]);
}
static void step(float *stereo, int first) { (void)first, voice_mix(stereo, SPEAKER_TICK); }
static speaker_world world = {step, &lock, &ended, 2400};
static pthread_t thread;
void voice_room(void) { struck_room((float[3]){8.6f, 3, 5.8f}, 0.7f), struck_loudness(3.2f); }  /* 3.2 Pa: a single line at about -31 dB */
void voice_begin(void) { voice_room(), pthread_create(&thread, NULL, speaker_run, &world); }
void voice_end(void) { ended = 1, pthread_join(thread, NULL); }
void voice_late(float seconds) { atomic_store(&world.least, (int)fminf(16384, 2400 + fmaxf(0, seconds - 0.030f) * 1.5f * 48000)); }
int voice_dry(void) { return speaker_said().dry; }
