// What is heard: a music box's comb, glass under a finger, water swept along, the foot set down on wood.
#pragma once
#include <cmath>
#include <cstdint>
#include <mutex>
#include <vector>
#ifdef __wasm__
#include <dolly/audio.h>
#include <pthread.h>
#include <unistd.h>
#endif
namespace globe {
struct Sound {
  static constexpr float RATE = 48000;
  struct Bell { float pitch, loud, side, whole, dull, t = 0; double at[4] = {}; };           // dull: 0 a bar of bronze, 1 a gong
  struct Air { float left, whole, late, loud, low, high, side; float a = 0, b = 0, c = 0, d = 0; }; // noise between two pitches
  std::mutex lock; std::vector<Bell> bells; std::vector<Air> airs; uint32_t seed = 77; float mean = 0;
  float dice() { seed ^= seed << 13, seed ^= seed >> 17, seed ^= seed << 5; return (float)seed / 4294967296.0f; }
  // The comb of a music box, by semitones from the C above middle C; and glass that a finger taps.
  void tooth(float semi, float loud) { const std::lock_guard hold(lock); if (bells.size() < 28) bells.push_back({523.25f * exp2f(semi / 12), loud, 0, 1.9f, 0}); }
  void glass(float loud, float side) { const std::lock_guard hold(lock); if (bells.size() < 28) bells.push_back({1870, loud, side, 0.7f, 0}), bells.push_back({2630, loud * 0.5f, side, 0.4f, 0}); }
  void air(float seconds, float loud, float low, float high, float side = 0, float late = 0) { const std::lock_guard hold(lock); if (airs.size() < 40) airs.push_back({seconds, seconds, late, loud, low, high, side}); }
  void swash(float loud, float side) { air(0.5f, loud, 130, 900, side), air(0.7f, loud * 0.25f, 1800, 6500, side, 0.08f); }
  void set(float loud) { air(0.13f, loud * 2.4f, 40, 260), air(0.05f, loud * 0.6f, 500, 1800); }
  void click() { air(0.018f, 0.45f, 1400, 5200); }
  void fill(float *out, int frames) {
    const std::lock_guard hold(lock); for (int i = 0; i < frames * 2; i++) out[i] = 0; const float *parts, bar[4] = {1, 2.76f, 5.40f, 8.93f}, gong[4] = {1, 1.52f, 2.41f, 2.98f};
    for (size_t k = 0; k < bells.size(); k++) { Bell &v = bells[k]; parts = v.dull > 0 ? gong : bar; const float l = 1 - 0.55f * v.side, r = 1 + 0.55f * v.side; float loud[4], less[4]; for (int n = 0; n < 4; n++) { const float dies = v.whole / (1 + (float)n * (v.dull > 0 ? 0.7f : 2.2f)); loud[n] = v.loud * 0.16f / (1 + (float)n * (v.dull > 0 ? 0.6f : 1.8f)) * expf(-4.6f * v.t / dies), less[n] = expf(-4.6f / dies / RATE); }
      for (int i = 0; i < frames; i++) { float y = 0; for (int n = 0; n < 4; n++) { v.at[n] += v.pitch * parts[n] * (1 + (v.dull > 0 ? 0.0f : 0.0007f * (float)n)) / RATE; v.at[n] -= floor(v.at[n]); y += loud[n] * sinf(6.2832f * (float)v.at[n]); loud[n] *= less[n]; } v.t += 1 / RATE; y *= std::min(v.t * (v.dull > 0 ? 60.0f : 700.0f), 1.0f); out[i * 2] += y * l, out[i * 2 + 1] += y * r; }
      if (v.t > v.whole) bells.erase(bells.begin() + (long)k--); }
    for (size_t k = 0; k < airs.size(); k++) { Air &v = airs[k]; const float up = 1 - expf(-6.2832f * v.high / RATE), down = 1 - expf(-6.2832f * v.low / RATE); for (int i = 0; i < frames; i++) { if (v.late > 0) { v.late -= 1 / RATE; continue; } if (v.left <= 0) break; v.left -= 1 / RATE; const float t = 1 - v.left / v.whole, x = dice() * 2 - 1; v.a += (x - v.a) * up, v.b += (v.a - v.b) * up, v.c += (v.b - v.c) * down, v.d += (v.c - v.d) * down; const float y = (v.b - v.d) * v.loud * std::min(t * 18, 1.0f) * (1 - t) * 0.9f; out[i * 2] += y * (1 - 0.6f * v.side), out[i * 2 + 1] += y * (1 + 0.6f * v.side); } if (v.left <= 0) airs.erase(airs.begin() + (long)k--); }
    for (int i = 0; i < frames * 2; i++) out[i] = tanhf(out[i]);
  }
  void listen() {
#ifdef __wasm__
    pthread_t thread; pthread_create(&thread, nullptr, [](void *at) -> void * {
      Sound &s = *(Sound *)at; static dolly_audio audio; static float block[480 * 2]; if (dolly_audio_open(&audio) != 0) return nullptr;
      for (;;) { dolly_audio_status status; if (dolly_audio_get_status(&audio, &status) != 0) return nullptr; if (status.queued_frames > 2400) { usleep(5000); continue; } s.fill(block, 480); if (dolly_audio_write(&audio, block, 480) != 0) usleep(5000); }
    }, this);
#endif
  }
};
} // namespace globe
