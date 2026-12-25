// evening.h: the prepared chain. A minute long, and nothing in it is told when to move.
#pragma once
#include "course.h"

// The field's picture, 40 wide and 36 deep, far to near: a night with a moon, firs, and a house with light in it.
inline Colour night(int i, int r, int wide, int rows) {
  const float x = (i + 0.5f) / wide, y = 1 - (r + 0.5f) / rows;   // y: 0 far... the picture stands on the side one comes from
  const float up = 1 - y;                                  // 1 at the far edge: the sky
  const auto in = [&](float cx, float cy, float w, float h) { return std::fabs(x - cx) < w && std::fabs(up - cy) < h; };
  const float mx = x - 0.72f, my = (up - 0.76f) * rows / wide * 1.07f;
  if (std::hypot(mx, my) < 0.115f && std::hypot(mx + 0.055f, my - 0.03f) > 0.095f) return {.98f, .80f, .32f};
  const auto fir = [&](float cx, float foot, float h, float w) { const float t = (up - foot) / h; return t > 0 && t < 1 && std::fabs(x - cx) < w * (1 - t) * (0.65f + 0.35f * (1 - std::fmod(t * 3, 1.f))); };
  if (fir(0.12f, 0.24f, 0.44f, 0.11f) || fir(0.90f, 0.20f, 0.36f, 0.09f)) return {.03f, .26f, .16f};
  if (in(0.44f, 0.36f, 0.028f, 0.05f) || in(0.60f, 0.36f, 0.028f, 0.05f)) return {1.f, .72f, .18f};
  if (in(0.52f, 0.29f, 0.032f, 0.09f)) return {.28f, .10f, .05f};
  if (in(0.52f, 0.33f, 0.17f, 0.13f)) return {.74f, .09f, .06f};
  const float roof = (up - 0.46f) / 0.20f;
  if (roof > 0 && roof < 1 && std::fabs(x - 0.52f) < 0.22f * (1 - roof)) return {.90f, .88f, .84f};
  if (up < 0.20f + 0.05f * std::sin(x * 7 + 1)) return {.86f, .88f, .92f};
  if ((i * 7 + r * 13) % 41 == 0) return {.95f, .92f, .80f};
  return mix({.05f, .13f, .34f}, {.02f, .04f, .16f}, up);
}

// Before it, from one stone to all: the evening's sky.
inline Colour dawn(float far, float side) {
  const float wave = 0.05f * std::sin(side * 9 + far * 4) + 0.04f * std::sin(side * 17 - far * 9), t = std::clamp(far + wave, 0.f, 0.999f) * 4;
  static constexpr Colour sky[] = {{.98f, .72f, .20f}, {.94f, .38f, .08f}, {.72f, .10f, .16f}, {.34f, .07f, .32f}, {.86f, .88f, .92f}};
  return mix(sky[int(t)], sky[int(t) + 1], t - std::floor(t));
}

// A colour that goes from one hue to another over so many stones' way.
inline std::function<Look(float)> ramp(float from, float to, float over) { return [=](float g) { return look(hue(from + (to - from) * g / over)); }; }
inline void evening(Course &c) {
  const Look oak = look(Oak, Wood), walnut = look(Walnut, Wood), maple = look(Maple, Wood), brass = look(Gold, Brass), iron = look({.09f, .09f, .10f}, Iron);
  const auto books = Course::cover;
  // Along the front, where one's finger is, and into a double spiral.
  c.pen = {-80, 0, 49}, c.yaw = 0, c.colours(ramp(0, 0.5f, 46));
  c.go(5);
  for (int i = 0; i < 2; i++) c.arc(4.5f, 70), c.arc(4.5f, -140), c.arc(4.5f, 70);
  c.to(-34, 45, 0), c.colours(ramp(0.5f, 2.0f, 160));
  c.spiral(8.8f, 3.4f, 1.35f, 1);
  // Beneath a bridge that is still to be crossed, and back.
  c.colours(ramp(0.0f, 0.55f, 75)), c.go(1), c.to(-13.2f, 14, 90, 1.2f), c.go(9), c.arc(3.4f, -180), c.go(9), c.to(20, 45, 0, 1.2f);
  c.rainbow(9, 1.25f, 13, [](int i, float along) { return look(hue(0.02f + i * 0.105f + 0.06f * along, 0.05f)); });
  // Up the stairs, over the bridge, and a ball down its run.
  c.colours(ramp(0.18f, 0.28f, 30)), c.to(8, 9, 180, 1.1f), c.go(1.5f);
  c.stairs(16, 0.34f, oak), c.deck(16.5f, oak), c.go(15.1f);
  c.zigzag(9, 3, maple, oak, brass);
  // A field that shows a picture once it lies.
  c.colours(ramp(0.40f, 0.62f, 60)), c.to(-60, 0, 150), c.to(-77, -33, 0, 1.5f), c.go(1);
  c.field(64, 46, [](float far, float side) { return dawn(far, side); }, [](int i, int r) { return night(i, r, 64, 46); }, {.80f, .74f, .62f});
  // Books, each larger. The last of them lets a pendulum go, which finds a tower; and the line goes on from its fall.
  c.colours(ramp(0.7f, 1.0f, 12)), c.go(3), c.wrecks(1);
  // It grows dark: a match, a candle, a thread that burns through, a ball, and the bell.
  c.colours(ramp(0.0f, 0.22f, 60)), c.to(52, -10, -90, 1.1f), c.go(3), c.candlelight(walnut, iron);
  c.colours(ramp(0.18f, 0.30f, 60)), c.go(3), c.to(60, 14, -60, 1.1f);
  for (int i = 0; i < 4; i++) c.lights(i % 2 ? 1 : -1), c.go(1.6f), c.arc(9, i % 2 ? 34 : -34), c.go(1.6f);
  c.lights(1);
  c.go(1), c.taller(5, 1.25f, books), c.finale(3.0f, walnut);
}

// Its field's other picture: the sun over the sea.
inline Colour day(int i, int r, int wide, int rows) {
  const float x = (i + 0.5f) / wide - 0.5f, up = (r + 0.5f) / rows, y = (up - 0.60f) * rows / wide * 1.07f, far = std::hypot(x, y);
  if (up < 0.30f) return std::fabs(x) < 0.05f + 0.35f * up && r % 3 ? Colour{.98f, .70f, .16f} : (r + int(3 * std::sin(i * 0.5f))) % 5 ? Colour{.02f, .20f, .42f} : Colour{.10f, .42f, .60f};
  if (far < 0.15f) return {.98f, .62f, .08f};
  if (far < 0.36f && far > 0.19f && std::fabs(std::remainder(std::atan2(y, x), Pi / 6)) < 0.11f) return {.98f, .72f, .20f};
  return mix({.86f, .80f, .62f}, {.16f, .46f, .66f}, std::clamp((up - 0.30f) * 1.5f, 0.f, 1.f));
}

inline void pictured(Course &c, Colour (*of)(int, int, int, int), float hue0) { c.field(40, 34, [=](float far, float side) { return hue(hue0 + 0.30f * far + 0.05f * std::sin(side * 8), 0.1f); }, [=](int i, int r) { return of(i, r, 40, 34); }, {.80f, .74f, .62f}); }
inline void rung(Course &c) { c.go(3), c.taller(5, 1.25f, Course::cover), c.finale(3, look(Walnut, Wood)); }
// From a field of letters on: a spiral, the sun, the bell.
inline void sunny(Course &c) {
  c.colours(ramp(0.10f, 1.0f, 90)), c.go(2), c.to(66, 36, 60), c.spiral(7.0f, 3.2f, 1.35f, 1), c.to(62, 6, 180), c.go(2);
  c.colours(ramp(0.0f, 0.10f, 40)), c.to(26, 12, 180), pictured(c, day, 0.05f), rung(c);
}
// The third: a name, so TALL and ALONG in stones, right after the first ones.
inline void greeting(Course &c, int tall, int along, std::function<bool(int, int)> letters) {
  const float long_ = 0.6f * (tall + along);
  c.pen = {-86, 0, 44}, c.yaw = 0, c.colours(ramp(0.45f, 0.75f, 20)), c.go(std::clamp(24 - long_ + 86, 10.f, 50.f));
  c.word(tall, along, letters), sunny(c);
}

// The second chain: its stones type a command, the shell runs it, and how it ends lets go one of two balls. Well: a field
// shows what it said, and another the sun. Not well: matches, candles and the night.
inline void question(Course &c, const std::string &command, bool upright) {
  const Look walnut = look(Walnut, Wood), iron = look({.09f, .09f, .10f}, Iron);
  c.pen = {-84, 0, 44}, c.yaw = 0, c.colours(ramp(0.45f, 0.75f, 20)), c.go(2), c.arc(4, 50), c.arc(4, -100), c.arc(4, 50), c.go(1);
  const int asks = c.types(command, 1);
  const V3 fork = c.pen;
  for (const bool well : {true, false}) {
    const size_t from = c.pieces.size();
    c.yaw = well ? -0.35f : 0.35f, c.pen = fork, c.pen = c.beside(0, well ? -1.5f : 1.5f);
    c.waits_for(asks, well, walnut, iron);
    if (well) {
      c.colours(ramp(0.05f, 0.15f, 20)), c.to(std::max(upright ? -28.f : -36.f, c.pen.x + 6.5f), 44, 0), c.answer(asks, 44, upright ? 45 : 71), sunny(c);
    } else {
      c.colours(ramp(0.55f, 0.95f, 70)), c.to(-34, 16, 90), c.go(2);
      for (int i = 0; i < 3; i++) c.lights(i % 2 ? 1 : -1), c.go(1.6f), c.arc(9, i % 2 ? 34 : -34), c.go(1.6f);
      c.to(-18, -34, 0), pictured(c, night, 0.55f), c.lights(1), rung(c);
    }
    c.ways.push_back({from, c.pieces.size(), asks, well});
  }
}
