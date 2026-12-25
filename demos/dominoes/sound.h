// sound.h: the chain's knocks as what they are: struck.c's stones, wood, iron and brass in a room of this size.
#pragma once
#include "course.h"
extern "C" {
#include "struck.h"
void voice_room(void);
void voice_begin(void);
void voice_end(void);
void voice_bell(float loud);
void voice_mix(float *stereo, int frames);
void voice_late(float seconds);                            // how long the longest picture of late took: so much sound is kept ready, a third of a second at most
int voice_dry(void);                                       // how often the speakers waited since it was asked last
}
constexpr float Metre = 0.048f;                            // a unit
constexpr float Quick = 1.36f;                             // the room's time is so much slower than a real stone's

inline struck_thing thing_of(const Piece &p) {
  static constexpr struck_stuff stuffs[] = {STRUCK_DOMINO, STRUCK_WOOD, STRUCK_STEEL, STRUCK_BOOK, STRUCK_GLASS, STRUCK_STEEL, STRUCK_RUBBER, STRUCK_WOOD, STRUCK_WOOD, STRUCK_GLASS, STRUCK_DOMINO};
  float s[3] = {p.half.x * 2 * Metre, p.half.y * 2 * Metre, p.half.z * 2 * Metre};
  std::sort(s, s + 3, std::greater<float>());
  struck_thing t{stuffs[p.look.of], p.moves ? STRUCK_LOOSE : STRUCK_HELD, {s[0], s[1], s[2]}, 0};
  if (p.form == Bellshape) t.hold = STRUCK_VESSEL, t.size[0] = s[2], t.size[1] = s[0], t.size[2] = s[2], t.wall = 0.004f;
  return t;
}
// The knocks of one picture, each at its own moment; of very many the loudest.
// A picture of DT seconds may hold less of the chain than that: its knocks are spread over all of it, thinner, not bunched with holes between.
inline void sound(Course &c, double from, double dt) {
  static constexpr struck_thing boards{STRUCK_WOOD, STRUCK_HELD, {1.3f, 0.13f, 0.022f}, 0};
  std::vector<Knock> &k = c.knocks;
  if (k.size() > 160) std::nth_element(k.begin(), k.begin() + 160, k.end(), [](const Knock &a, const Knock &b) { return a.speed > b.speed; }), k.resize(160);
  static unsigned chance = 2463534242u;
  const double spread = std::clamp(dt / std::max(c.time - from, double(Step)), 1.0, 40.0);
  for (const Knock &one : k) {
    // Somewhere within its step: hits that all begin on a step's edge hum at 240 Hz.
    chance = chance * 1664525u + 1013904223u;
    const double within = (chance >> 8) / 16777216. * Step;
    const Piece &p = c.pieces[one.piece];
    const bool rings = p.form == Bellshape || (one.other > 0 && c.pieces[one.other].form == Bellshape);
    if (rings && one.speed > 1.5f) voice_bell(std::min(0.14f, one.speed * 0.017f));
    if (rings) continue;
    const struck_thing a = thing_of(p), b = one.other > 0 ? thing_of(c.pieces[one.other]) : boards;
    const float at[3] = {one.at.x * Metre, one.at.y * Metre, one.at.z * Metre}, corner[2] = {0.7f, 0.8f}, there[2] = {std::fmod(std::fabs(one.at.x) * 0.031f, 1.f), 0.3f};
    struck_hit(unsigned(one.piece + 1), &a, corner, one.other > 0 ? unsigned(one.other + 1) : unsigned(20000 + int(one.at.z + 60) / 3), &b, there, one.speed * Metre * Quick, at, float(std::max(0.0, one.when - from - within) * spread));
  }
  c.hushed();
}
