// chain.h: what stands in the room and how it falls. Box3D moves all of it; nothing here knows what comes next.
// One unit is a stone's height, 4.8 cm. x and z along the floor, y up.
#pragma once
#include <box3d/box3d.h>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <vector>

constexpr float Pi = 3.14159265f;
struct V3 { float x = 0, y = 0, z = 0; };
inline V3 operator+(V3 a, V3 b) { return {a.x + b.x, a.y + b.y, a.z + b.z}; }
inline V3 operator-(V3 a, V3 b) { return {a.x - b.x, a.y - b.y, a.z - b.z}; }
inline V3 operator*(V3 a, float s) { return {a.x * s, a.y * s, a.z * s}; }
inline float dot(V3 a, V3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
inline float length(V3 a) { return std::sqrt(dot(a, a)); }

constexpr float High = 1, Wide = 0.5f, Deep = 0.16f;       // a stone
constexpr float Gravity = 110;                             // the room as a somewhat larger one: a chain one can follow
constexpr float Step = 1 / 240.f;
constexpr int Substeps = 2;

enum Of : uint8_t { Lacquer, Wood, Brass, Paper, Glass, Iron, Wax, Dark, Stick, Screen, Key };   // as the shaders have them
struct Look { float colour[3] = {1, 1, 1}, back[3] = {1, 1, 1}; Of of = Lacquer; };  // back: the face that lies up once it has fallen
enum Form : uint8_t { Box, Ball, Candlestick, Bellshape };   // the last two are boxes to the physics
struct Piece {
  b3BodyId body{};
  V3 half, at;                                             // a box's half sizes, or a ball's radius in x
  float q[4] = {0, 0, 0, 1}, yaw = 0;
  Look look;
  Form form = Box;
  bool stone = false, fixed = false, moves = false;        // stone: one of the chain's; moves: it isn't part of the room
  bool woke = false, fallen = false;
  uint32_t mark = 0;                                       // a key's letter, or which screen
  float when = -1, still = 0, speed = 0;                              // when it was first touched; how long it has hardly moved
};
struct Knock { V3 at; float speed; int piece, other; float when; };   // for the ear; other: -1 the floor

class Chain {
 public:
  std::vector<Piece> pieces;
  std::vector<Knock> knocks;
  std::vector<int> touched;                                // what moved since whoever draws it emptied this
  double time = 0;
  int falls = 0, stones = 0, awake = 0;                    // stones that lie, that there are, bodies that move now
  int last = -1;                                           // the stone touched last

  explicit Chain(int threads = 1) {
    b3WorldDef d = b3DefaultWorldDef();
    d.gravity = {0, -Gravity, 0}, d.workerCount = threads, d.hitEventThreshold = 1.2f, d.restitutionThreshold = 6, d.maximumLinearSpeed = 400;
    world = b3CreateWorld(&d);
  }
  ~Chain() { b3DestroyWorld(world); }
  Chain(const Chain &) = delete;

  int box(V3 at, V3 half, float yaw, Look look, bool moves, float density = 1, float friction = 0.35f, float pitch = 0) {
    Piece p;
    p.half = half, p.at = at, p.yaw = yaw, p.look = look, p.moves = moves;
    const float cy = std::cos(yaw / 2), sy = std::sin(yaw / 2), cp = std::cos(pitch / 2), sp = std::sin(pitch / 2);
    p.q[0] = -sy * sp, p.q[1] = sy * cp, p.q[2] = cy * sp, p.q[3] = cy * cp;      // pitch: x upwards
    p.q[0] = sy * sp;
    b3BodyDef b = b3DefaultBodyDef();
    b.type = moves ? b3_dynamicBody : b3_staticBody, b.position = {at.x, at.y, at.z}, b.rotation = {{p.q[0], p.q[1], p.q[2]}, p.q[3]}, b.isAwake = false, b.sleepThreshold = 0.35f;
    b.userData = reinterpret_cast<void *>(pieces.size() + 1);
    p.body = b3CreateBody(world, &b);
    const b3BoxHull hull = b3MakeBoxHull(half.x, half.y, half.z);
    b3ShapeDef s = shape(density, friction, moves);
    b3CreateHullShape(p.body, &s, &hull.base);
    pieces.push_back(p);
    return int(pieces.size()) - 1;
  }
  int ball(V3 at, float radius, Look look, float density = 3) {
    Piece p;
    p.half = {radius, radius, radius}, p.at = at, p.look = look, p.form = Ball, p.moves = true;
    b3BodyDef b = b3DefaultBodyDef();
    b.type = b3_dynamicBody, b.position = {at.x, at.y, at.z}, b.isAwake = false, b.sleepThreshold = 0.05f, b.isBullet = true;
    b.userData = reinterpret_cast<void *>(pieces.size() + 1);
    p.body = b3CreateBody(world, &b);
    b3ShapeDef s = shape(density, 0.4f, true);
    s.baseMaterial.rollingResistance = 0.004f;
    const b3Sphere ball = {{0, 0, 0}, radius};
    b3CreateSphereShape(p.body, &s, &ball);
    pieces.push_back(p);
    return int(pieces.size()) - 1;
  }
  // A stone whose foot is at FOOT, that will fall the way YAW goes (0: along x, and a quarter turn on along -z).
  int stone(V3 foot, float yaw, Look look, float size = 1) {
    const int i = box(foot + V3{0, size * High / 2, 0}, {size * Deep / 2, size * High / 2, size * Wide / 2}, yaw, look, true, 1, 0.22f);
    pieces[i].stone = true, stones++;
    return i;
  }
  static V3 way(float yaw) { return {std::cos(yaw), 0, -std::sin(yaw)}; }

  void push(int i, float much = 1) {                       // a finger at its upper edge
    const Piece &p = pieces[i];
    const V3 w = way(p.yaw), at = p.at + V3{0, p.half.y * 0.8f, 0};
    const float m = b3Body_GetMass(p.body);
    b3Body_ApplyLinearImpulse(p.body, {w.x * m * 5 * much, 0, w.z * m * 5 * much}, {at.x, at.y, at.z}, true);
  }
  void step() {
    b3World_Step(world, Step, Substeps), time += Step;
    const b3BodyEvents moved = b3World_GetBodyEvents(world);
    awake = moved.moveCount;
    for (int e = 0; e < moved.moveCount; e++) {
      const b3BodyMoveEvent &m = moved.moveEvents[e];
      const int i = int(reinterpret_cast<uintptr_t>(m.userData)) - 1;
      Piece &p = pieces[i];
      const V3 to = {float(m.transform.p.x), float(m.transform.p.y), float(m.transform.p.z)};
      const float q[4] = {m.transform.q.v.x, m.transform.q.v.y, m.transform.q.v.z, m.transform.q.s};
      const float far = length(to - p.at) + p.half.y * (std::fabs(q[0] - p.q[0]) + std::fabs(q[1] - p.q[1]) + std::fabs(q[2] - p.q[2]) + std::fabs(q[3] - p.q[3]));
      p.speed += (length(to - p.at) / Step - p.speed) * 0.05f, p.at = to, std::copy(q, q + 4, p.q), touched.push_back(i);
      if (!p.stone) {
        if (p.when < 0 && far > 0.002f) p.when = float(time);
        p.still = far < 0.12f * Step * 20 ? p.still + Step : 0;
        if (p.form == Box && p.when >= 0 && p.still > 1.5f) resting.push_back(i);
        continue;
      }
      const float up = 1 - 2 * (q[0] * q[0] + q[2] * q[2]);   // its own up against the world's
      if (!p.woke && up < 0.995f) p.woke = true, p.when = float(time), last = i;
      if (!p.fallen && up < 0.7f) p.fallen = true, falls++;
      p.still = far < 0.12f * Step * 20 ? p.still + Step : 0;
      if (p.fallen && p.still > 0.15f) resting.push_back(i);
    }
    for (const int i : resting) pieces[i].fixed = true, b3Body_SetType(pieces[i].body, b3_staticBody);   // It lies: from now on it is floor.
    resting.clear();
    const b3ContactEvents c = b3World_GetContactEvents(world);
    for (int e = 0; e < c.hitCount && knocks.size() < 256; e++) {
      const b3ContactHitEvent &h = c.hitEvents[e];
      const auto of = [&](b3ShapeId s) { return int(reinterpret_cast<uintptr_t>(b3Body_GetUserData(b3Shape_GetBody(s)))) - 1; };
      int a = of(h.shapeIdA), b = of(h.shapeIdB);
      if (a < 0 || !pieces[a].moves) std::swap(a, b);
      if (a >= 0) knocks.push_back({{float(h.point.x), float(h.point.y), float(h.point.z)}, h.approachSpeed, a, b, float(time)});
    }
  }
  b3WorldId world;

 private:
  std::vector<int> resting;
  static b3ShapeDef shape(float density, float friction, bool moves) {
    b3ShapeDef s = b3DefaultShapeDef();
    s.density = density, s.baseMaterial.friction = friction, s.baseMaterial.restitution = 0.05f, s.enableHitEvents = moves;
    return s;
  }
};
