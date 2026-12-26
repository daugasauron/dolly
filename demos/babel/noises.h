/* Sounds that no blow makes: a saw's motor, a spray, a bell, and a piano whose strings all sound at once. Added to struck.h's, 48 kHz stereo. */
#pragma once
#include <stdatomic.h>
static _Atomic float saw_runs, saw_bites, sprays, groans, winds, thuds; /* 0 to 1. */
static _Atomic float crackles; /* What is cut or bursts under current. */
static float hummed[8192]; static atomic_uint hums; /* The wall is heard as it is seen: how bright each line is that arrives, 5400 a second. */
static atomic_int bell_rung; static _Atomic float piano_fell;
typedef struct { float c, s, turn_c, turn_s, fades, left; } tone; /* A turning pointer that grows shorter. */
enum { STRINGS = 44, TONES = STRINGS * 6 };
static tone strings_[TONES], bells[9], thumps[5];
static uint32_t hiss_dice = 9;
static float hiss(void) { hiss_dice = hiss_dice * 1664525u + 1013904223u; return (int32_t)hiss_dice / 2147483648.f; }
static void pluck(tone *t, float hertz, float loud, float seconds, float pan) {
  if (hertz > 15000) return;
  const float w = 6.283185f * hertz / 48000;
  t->turn_c = cosf(w), t->turn_s = sinf(w), t->fades = expf(-6.9f / (seconds * 48000)), t->left = 0.5f + 0.5f * pan, t->s += loud;
}
static void ring(tone *t, int count, float *stereo, int frames) {
  for (int i = 0; i < count; i++, t++) {
    if (t->c * t->c + t->s * t->s < 1e-9f) continue;
    for (int f = 0; f < frames; f++) {
      const float c = (t->c * t->turn_c - t->s * t->turn_s) * t->fades, s = (t->s * t->turn_c + t->c * t->turn_s) * t->fades;
      t->c = c, t->s = s, stereo[2 * f] += c * t->left, stereo[2 * f + 1] += c * (1 - t->left);
    }
  }
}
static void noises(float *stereo, int frames) {
  static float runs, bites, sprayed, phase, low, lower, band, knock_; static int rung;
  const float to_run = saw_runs, to_bite = saw_bites, to_spray = sprays;
  for (int f = 0; f < frames; f++) {
    runs += (to_run - runs) * 0.00012f, bites += (to_bite - bites) * 0.0006f, sprayed += (to_spray - sprayed) * 0.0009f;
    if (runs > 0.002f) {
      /* Two strokes: a bark each turn, uneven, through a small box; under load it labours. */
      const float hertz = 34 + 96 * runs * runs - 30 * bites; phase += hertz / 48000 * (1 + 0.05f * hiss());
      if (phase >= 1) phase -= 1, knock_ = 0.75f + 0.25f * hiss();
      const float bark = knock_ * (expf(-phase * 9) * sinf(phase * 41) + 0.35f * expf(-phase * 22) * hiss());
      low += (bark - low) * 0.16f, lower += (low - lower) * 0.02f;
      const float teeth = bites * hiss() * (0.5f + 0.5f * sinf(phase * 113)); band += (teeth - band) * 0.35f;
      const float o = fminf(1, runs * 3) * (low - lower) * (0.20f + 0.13f * runs) + 0.12f * band; stereo[2 * f] += o * 0.8f, stereo[2 * f + 1] += o;
    }
    if (sprayed > 0.002f) { static float a, b; const float h = hiss(); a += (h - a) * 0.5f, b += (a - b) * 0.09f; const float o = sprayed * (a - b) * 0.16f; stereo[2 * f] += o * 0.85f, stereo[2 * f + 1] += o; }
  }
  static float crackled; static unsigned heard; static float between_, high_, low_, loud_; const float cracks = atomic_exchange(&crackles, 0); if (cracks > crackled) crackled = cracks;
  const unsigned come = hums; if (come - heard > 4000) heard = come - 600; /* It lagged: on with what is new. */
  for (int f = 0; f < frames; f++) {
    const int flows = come - heard > 1; loud_ += ((flows ? 1.f : 0) - loud_) * (flows ? 0.0004f : 0.02f);
    if (flows && (between_ += 5400.f / 48000) >= 1) between_ -= 1, heard++;
    const float a = hummed[heard % 8192], b = hummed[(heard + 1) % 8192], line = a + (b - a) * between_; high_ += (line - high_) * 0.004f, low_ += (line - high_ - low_) * 0.09f;
    float o = low_ * loud_ * 0.14f;
    if (crackled > 0.002f) { static float snap, ringing; crackled *= 0.99994f; if (fabsf(hiss()) < 0.0035f * crackled) snap = hiss(); snap *= 0.90f, ringing += (snap - ringing) * 0.6f, o += (snap - 0.4f * ringing) * 0.55f * fminf(1, crackled); }
    stereo[2 * f] += o, stereo[2 * f + 1] += o;
  }
  static float groaned, blew; const float to_groan = groans, to_blow = winds;
  if (to_groan + to_blow + groaned + blew > 0.002f) for (int f = 0; f < frames; f++) {
    /* What bears too much: it sticks and slips, ever a little otherwise, in a large hollow thing. */
    static float slip, rate = 30, a, b, c, d, r1, r2, r3, v1, v2, v3; groaned += (to_groan - groaned) * 0.00008f, blew += (to_blow - blew) * 0.00005f;
    if ((slip += rate / 48000) >= 1) slip -= 1, rate = 22 + 34 * fabsf(hiss()), c = 0.4f + 0.6f * fabsf(hiss());
    const float jerk = c * expf(-slip * 14) * (0.6f + 0.4f * hiss()), h = hiss();
#define HOLLOW(V, R, HERTZ, KEPT) (V += (jerk - R * (6.283185f * (HERTZ) / 48000) * 1.f) * (6.283185f * (HERTZ) / 48000), V *= KEPT, R += V)
    HOLLOW(v1, r1, 61, 0.9992f), HOLLOW(v2, r2, 97, 0.9990f), HOLLOW(v3, r3, 173, 0.9985f);
    a += (h - a) * (0.02f + 0.05f * blew), b += (a - b) * 0.006f, d += (jerk - d) * 0.2f;
    const float o = groaned * (fmaxf(-1, fminf(1, (r1 * 0.010f + r2 * 0.012f + r3 * 0.010f))) * 0.30f + d * 0.05f) + blew * (a - b) * 0.8f; stereo[2 * f] += o, stereo[2 * f + 1] += o * 0.92f;
  }
  const float thud = atomic_exchange(&thuds, 0);
  if (thud > 0) for (int i = 0; i < 5; i++) pluck(&thumps[i], (float[]){38, 52, 71, 103, 160}[i], thud * 0.30f / (1 + i * 0.6f), 0.9f / (1 + 0.5f * i), 0.2f * hiss());
  const int asked = bell_rung;
  if (asked != rung) { /* A small brass bell: its tones are no harmonics. */
    static const float at[9] = {1, 2.0f, 2.41f, 3.01f, 4.17f, 5.43f, 6.79f, 8.21f, 10.3f}; rung = asked;
    for (int i = 0; i < 9; i++) pluck(&bells[i], 1180 * at[i] * (1 + 0.004f * hiss()), 0.055f / (1 + i * 0.5f), 2.6f / (1 + 0.45f * i), 0.2f * hiss());
  }
  const float fell = atomic_exchange(&piano_fell, 0);
  if (fell > 0) for (int i = 0; i < STRINGS; i++) {
    const float hertz = 32.7f * powf(2, i / 12.f * 1.65f) * (1 + 0.006f * hiss()), loud = fell * (0.3f + 0.7f * fabsf(hiss())) * 0.020f / (1 + i * 0.03f);
    for (int k = 0; k < 6; k++) pluck(&strings_[i * 6 + k], hertz * (k + 1) * sqrtf(1 + 0.0006f * (k + 1) * (k + 1)), loud / (1 + k * 0.7f), (6.5f - i * 0.09f) / (1 + 0.5f * k), 0.7f * (i * 2.f / STRINGS - 1));
  }
  ring(strings_, TONES, stereo, frames), ring(bells, 9, stereo, frames), ring(thumps, 5, stereo, frames);
}
