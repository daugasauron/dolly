// film.h: where the eye stands. It goes with whatever falls now, and stands back when much does.
#pragma once
#include "course.h"

struct Eye { V3 aim; float yaw = 0, lift = 0.5f, away = 20; };   // yaw 0 looks along -z; lift: how steeply down

// Where the chain is now: the stones touched last, else what else moves, else a thread over its flame.
class Front {
  double stays = -100;
  V3 stay;

 public:
  V3 at, way{1, 0, 0};
  float spread = 0;                                        // how far apart that is which falls at once
  bool alive = false;
  double quiet = 0;                                        // seconds in which nothing happened
  void follow(const Course &c, float dt) {
    // Everything that was touched just now; of several places where something begins the fullest, and rather the one it is at.
    std::vector<V3> begins;
    for (const Piece &p : c.pieces) if (p.moves && p.when >= 0 && c.time - p.when < 0.25) begins.push_back(p.at);
    if (begins.empty()) for (const Thread &t : c.threads) if (t.whole && t.heat > 0) begins.push_back(t.burnt_at);
    if (begins.empty()) {                                  // else what has begun last, as long as it moves
      const Piece *newest = nullptr;
      for (const Piece &p : c.pieces) if (p.moves && !p.stone && p.when >= 0 && p.speed > 0.5f && c.time - p.when < 9 && (!newest || p.when > newest->when)) newest = &p;
      if (newest) begins.push_back(newest->at);
    }
    if (begins.empty()) for (const Match &m : c.matches) if (const Piece &p = c.pieces[m.piece]; p.woke && c.time - p.when < 1.5) begins.push_back(p.at);
    if (begins.empty()) for (const Bell &b : c.bells) if (c.time - b.rung < 5) begins.push_back(c.pieces[b.piece].at);
    // Where very much begins at once one stays a moment and looks.
    int much = 0;
    V3 there;
    for (const Piece &p : c.pieces) if (p.moves && !p.stone && p.form == Box && p.when >= 0 && c.time - p.when < 0.25) much++, there = there + p.at;
    if (much > 30 && c.time > stays + 4) stays = c.time + 1.9, stay = there * (1.f / much);
    if (c.time < stays) begins = {stay, stay + V3{5, 0, 0}, stay - V3{5, 0, 0}};
    V3 centre = at;
    float best = 0;
    for (size_t i = 0; i < begins.size(); i += 1 + begins.size() / 24) {
      float near = 0;
      for (const V3 &p : begins) near += length(p - begins[i]) < 9;
      if (length(begins[i] - at) < 9 + spread) near = near * 3 + 4;
      if (near > best) best = near, centre = begins[i];
    }
    V3 sum, low{1e9f, 1e9f, 1e9f}, high{-1e9f, -1e9f, -1e9f};
    float many = 0;
    for (const V3 &p : begins) if (length(p - centre) < 11 + spread * 1.2f) sum = sum + p, many++, low = {std::min(low.x, p.x), 0, std::min(low.z, p.z)}, high = {std::max(high.x, p.x), 0, std::max(high.z, p.z)};
    alive = many > 0, quiet = alive ? 0 : quiet + dt;
    if (!alive) return;
    const V3 to = sum * (1 / many);
    const float wide_ = std::hypot(high.x - low.x, high.z - low.z), k = 1 - std::exp(-dt * 5);
    if (length(to - at) > 14) at = to;
    const V3 moved = to - at;
    at = at + moved * k, spread += (wide_ - spread) * k;
    if (dt > 0) way = way + (V3{moved.x, 0, moved.z} * (k / dt) - way) * (1 - std::exp(-dt * 0.8f));
  }
};

class Film {
 public:
  Eye eye;
  bool by_hand = false;
  // Where only a line falls, with no device or candle near, it steps back for some seconds and shows what still stands.
  float stepped_back(const Course &c, const Front &f, float dt) {
    bool calm = f.alive && f.spread < 5;
    for (const Piece &p : c.pieces) if (calm && p.moves && !p.stone && p.form != Bellshape && !p.fixed && length(p.at - f.at) < 13) calm = false;
    for (const Bell &b : c.bells) if (length(b.hung - f.at) < 24) calm = false;
    lasts = calm ? lasts + dt : 0, since += dt;
    if (lasts > 0.6f && since > 8) since = 0, back_for = 4.2f;
    if (!calm) back_for = std::min(back_for, 0.f);
    back_for -= dt;
    return back += ((back_for > 0 ? 1.f : 0.f) - back) * (1 - std::exp(-dt * 1.3f));
  }
  void see(const Course &c, const Front &f, float dt, bool upright) {
    const float fast = std::hypot(f.way.x, f.way.z);
    if (!by_hand) {
      // Beside and a little behind; the farther it spreads the higher.
      const float big = std::clamp((f.spread - 3) / 16, 0.f, 1.f);
      wander += dt;
      if (over && reads > 0) {                             // The picture it has made, to be read.
        const float k = 1 - std::exp(-dt * 1.1f);
        eye.away += (far - eye.away) * k, eye.lift += (0.95f - eye.lift) * k, eye.yaw += std::remainder(looks - eye.yaw, 2 * Pi) * k, eye.aim = eye.aim + (middle + before() - eye.aim) * k;
        return;
      }
      if (over) {                                          // All of it once more, from above.
        const float k = 1 - std::exp(-dt * 0.35f);
        eye.away += (far - eye.away) * k, eye.lift += (0.62f - eye.lift) * k, eye.yaw += 0.03f * dt * side, eye.aim = eye.aim + (middle - eye.aim) * k;
        return;
      }
      // A command being typed, and what it comes to: from before its screen, so that one can read.
      for (const Typed &t : c.typed) if (length(c.pieces[t.keys[0]].at - f.at) < 14 + 0.8f * t.keys.size() && (!t.done || c.time < t.ended + 1.8)) {
        const float k = 1 - std::exp(-dt * 2.4f);
        const float along = upright ? 0.04f : 0.2f;
        const V3 to{t.screen.x + (f.at.x - t.screen.x) * along, 1.6f, t.screen.z + (f.at.z - t.screen.z) * 0.4f};
        eye.away += ((upright ? 29.f : 16.f) - eye.away) * k, eye.lift += (0.30f - eye.lift) * k, eye.yaw += std::remainder(t.looks - 0.14f - eye.yaw, 2 * Pi) * k, eye.aim = eye.aim + (to - eye.aim) * k;
        return;
      }
      if (fast > 2) {
        const float along = std::atan2(-f.way.x, -f.way.z);  // the yaw that looks the way it goes
        const Course::Sign *sign = nullptr;
        for (const Course::Sign &s : c.signs) if (std::hypot(s.middle.x - f.at.x, s.middle.z - f.at.z) < s.large * 0.62f) sign = &s;
        float turn = std::remainder(sign ? sign->looks - eye.yaw : along + side * (0.95f - 0.75f * big) - eye.yaw, 2 * Pi);
        const float most = (sign ? 0.9f : 0.55f + 0.25f * big) * dt;
        eye.yaw += std::clamp(turn * dt * (sign ? 1.6f : 0.9f), -most, most), reads = sign ? sign->large : 0;
        if (sign) at = sign->middle;
      } else eye.yaw += 0.05f * dt * side;
      const float wide = stepped_back(c, f, dt);
      const float away = wide * (upright ? 52.f : 38.f) + (upright ? 15.f : 11.5f) + 1.6f * std::sin(wander * 0.23f) + std::max(f.spread * (upright ? 2.3f : 1.35f), reads * (upright ? 1.7f : 0.85f)), lift = 0.24f * wide + 0.36f + 0.08f * std::sin(wander * 0.31f + 2) + 0.42f * std::max(big, std::min(1.f, reads / 14));
      const float slow = 1 - std::exp(-dt * (away > eye.away ? 1.3f : 0.55f));
      eye.away += (away - eye.away) * slow, eye.lift += (lift - eye.lift) * slow;
    }
    V3 to = f.at + f.way * (0.10f * std::min(1.f, 8 / std::max(1.f, fast)) * 1.2f);
    if (reads > 0 && !by_hand) to = to + (at - to) * 0.45f + before();
    eye.aim = eye.aim + (V3{to.x, std::min(to.y * 0.85f, 7.f), to.z} - eye.aim) * (1 - std::exp(-dt * 2.6f));
  }
  float side = 1;
  bool over = false;
  V3 middle;                                               // of all that has fallen, and from how far one sees it
  float far = 78;
  float covers = 0, half = 0.376f;                         // so much of its height lies under words and buttons; the tangent of half its angle
  // How far to aim before a picture on the floor, so that it stands in the middle of what is free.
  V3 before() const { return V3{std::sin(eye.yaw), 0, std::cos(eye.yaw)} * (covers * half * eye.away / std::sin(std::max(0.3f, eye.lift))); }
  // It ends at this picture, seen upright: AWAY is how far off one reads all of it.
  void read(const Course::Sign &s, float away) { middle = s.middle, looks = s.looks, far = away, reads = s.large; }
  void survey() { reads = 0; }

 private:
  double wander = 0;
  float lasts = 0, since = 0, back_for = 0, back = 0;
  V3 at;
  float looks = 0;
  float reads = 0;                                         // a picture it is at, so large
};
