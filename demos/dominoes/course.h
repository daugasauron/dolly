// course.h: a pen that sets stones along its way, and the devices of the evening. Every one works by what touches it.
#pragma once
#include "chain.h"

#include <functional>
#include <memory>

struct Colour { float r, g, b; };
inline Colour mix(Colour a, Colour b, float t) { return {a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t}; }
inline Colour hue(float h, float grey = 0.12f) {           // a lacquer's: warm and not shrill
  static constexpr Colour ring[] = {{.78f, .07f, .05f}, {.90f, .28f, .03f}, {.93f, .60f, .06f}, {.38f, .55f, .10f}, {.03f, .42f, .36f}, {.03f, .24f, .55f}, {.24f, .10f, .46f}, {.62f, .07f, .30f}};
  h = (h - std::floor(h)) * 8;
  return mix(mix(ring[int(h) % 8], ring[(int(h) + 1) % 8], h - std::floor(h)), {.8f, .75f, .65f}, grey * 0.5f);
}
inline Look look(Colour c, Of of = Lacquer) { return {{c.r, c.g, c.b}, {c.r, c.g, c.b}, of}; }
constexpr Colour Oak{.50f, .28f, .12f}, Walnut{.20f, .095f, .045f}, Maple{.52f, .34f, .175f}, Gold{.95f, .66f, .28f}, Bone{.86f, .80f, .68f};

struct Match { int piece; float up; };                     // a stick that burns at its end
struct Candle { V3 wick; bool burns = false; double since = 0; float heat = 0; };
struct Thread { b3JointId joint{}; int weight = -1; V3 from, tied, burnt_at; float heat = 0; bool whole = true; };
struct Bell { int piece; V3 hung; float size; double rung = -100; };

class Course : public Chain {
 public:
  using Chain::Chain;
  std::vector<Match> matches;
  std::vector<Candle> candles;
  std::vector<Thread> threads;
  std::vector<Bell> bells;
  int first = -1;
  // ---- the pen
  V3 pen;
  float yaw = 0, apart = 0.55f, rest = 0;                  // rest: how far it has gone since the last stone
  std::function<Look(float)> paint = [](float) { return look({.85f, .1f, .06f}); };
  float gone = 0;                                          // since the paint was changed
  void colours(std::function<Look(float)> p) { paint = std::move(p), gone = 0; }
  int set(float size = 1) { const int i = stone(pen, yaw, paint(gone), size); if (first < 0) first = i; return i; }
  void go(float far, float bend = 0) {                     // bend: how far it turns to the left on each unit
    constexpr float Fine = 0.01f;
    for (float done = 0; done < far; done += Fine) {
      if (rest <= 0) set(), rest += apart;
      pen = pen + way(yaw) * Fine, yaw += bend * Fine, rest -= Fine, gone += Fine;
    }
  }
  void arc(float radius, float degrees) { go(std::fabs(degrees) * Pi / 180 * radius, (degrees > 0 ? 1 : -1) / radius); }
  V3 beside(float along, float left, float up = 0) const { const V3 w = way(yaw); return pen + w * along + V3{w.z, 0, -w.x} * left + V3{0, up, 0}; }
  // On to a place, softly, so that it arrives there going YAW.
  void to(float x, float z, float degrees, float swing = 1) {
    const V3 a = pen, b{x, pen.y, z}, u = way(yaw), v = way(degrees * Pi / 180);
    const float far = length(b - a) * swing;
    std::vector<V3> line;
    for (int i = 0; i <= 400; i++) {
      const float t = i / 400.f, t2 = t * t, t3 = t2 * t;
      line.push_back(a * (2 * t3 - 3 * t2 + 1) + u * ((t3 - 2 * t2 + t) * far) + b * (3 * t2 - 2 * t3) + v * ((t3 - t2) * far));
    }
    follow(line), yaw = degrees * Pi / 180;
  }
  // Stones along a line, closer where it bends.
  void follow(const std::vector<V3> &line) {
    for (size_t i = 1; i < line.size(); i++) {
      const V3 d = line[i] - line[i - 1];
      const float far = length(d);
      if (far < 1e-5f) continue;
      yaw = std::atan2(-d.z, d.x);
      for (float done = 0; done < far;) {
        const float some = std::min(far - done, std::max(1e-4f, rest));
        if (rest <= 0) pen = line[i - 1] + d * (done / far), set(), rest += apart;
        else done += some, rest -= some, gone += some;
      }
      pen = line[i];
    }
  }
  // ---- a line as a finger draws it: the pen is drawn along on a string, so that it bends softly
  // One that begins where the last thing ended goes on from there.
  void begin_line(V3 at) {
    was = {pen, yaw, rest};
    const bool on = strokes > 0 && length(at - pen) < 3;
    if (!on) pen = at, rest = 0;
    apart = 0.55f, hand = pen, pulled = 0, gone = 0, lined = int(pieces.size()), paint = by_hand(strokes++), parted = false;
    if (!on && joins(at)) hand = pen, draw_to(at);
  }
  // One stone at a place, or, close to a row that stands, where that row will take it along.
  void set_one(V3 at, float turned, Look look) { paint = [look](float) { return look; }, pen = at, yaw = turned, lined = int(pieces.size()); if (!joins(at) && free(at)) set(); }
  void draw_to(V3 at) {
    const V3 from = hand;
    const int many = std::max(1, int(length(at - from) / 0.1f));
    for (int i = 1; i <= many; i++) {
      hand = from + (at - from) * (float(i) / many);
      const float far = length(hand - pen);
      if (far <= String) continue;
      const V3 to = pen + (hand - pen) * ((far - String) / far);
      line_to(to);
    }
  }
  int end_line() {                                         // how many stand along it
    if (pulled > 0 || length(hand - pen) > 0.3f) line_to(hand, 4);
    if (int(pieces.size()) == lined) pen = was.pen, yaw = was.yaw, rest = was.rest, strokes--;   // only a touch
    return int(pieces.size()) - lined;
  }
  static Look cover(int i) { static constexpr Colour covers[] = {{.45f, .06f, .05f}, {.05f, .16f, .30f}, {.10f, .24f, .13f}, {.52f, .33f, .08f}, {.25f, .07f, .20f}, {.08f, .22f, .25f}}; return look(covers[i % 6], Paper); }
  // The last of some books lets a pendulum go, which finds a tower; the line goes on from the book's fall.
  void wrecks(int side) {
    taller(6, 1.27f, cover), pen = beside(0.9f, 0);
    const float rod = 6.6f, high = 8.6f, a = 52 * Pi / 180, swing = yaw + side * Pi / 2;
    const V3 w = way(swing), hinge = pen + w * (rod * std::sin(a));
    const int prop = pendulum(hinge, swing, high, rod, 52, look({.09f, .09f, .10f}, Iron), look({.62f, .10f, .07f}, Paper), yaw);
    tower(hinge + w * 3.4f, 1.75f, 9, 27, look(Maple, Wood), look(Walnut, Wood));
    pen = beside(pieces[prop].half.y * 1.5f, 0), rest = 0;
  }
  // In, and out again between its own turns: two arms about one middle, joined there by an S.
  void spiral(float outer, float inner, float between, int side) {
    const V3 middle = beside(0, side * outer);
    const float start = std::atan2(pen.x - middle.x, pen.z - middle.z);
    std::vector<V3> in;
    const auto at = [&](float angle, float r) { in.push_back({middle.x + r * std::sin(angle), pen.y, middle.z + r * std::cos(angle)}); };
    float angle = start, r = outer;
    for (; r > inner; angle += side * 0.05f / r, r -= between / Pi * 0.05f / r) at(angle, r);
    const V3 end = in.back(), half = (end + middle) * 0.5f;
    const float from = std::atan2(end.x - half.x, end.z - half.z);
    for (float t = 0.02f; t < Pi; t += 0.02f) in.push_back({half.x + r / 2 * std::sin(from + side * t), pen.y, half.z + r / 2 * std::cos(from + side * t)});
    in.push_back(middle);
    for (size_t i = in.size() - 1; i-- > 0;) in.push_back(middle + middle - in[i]);
    const V3 last = in[in.size() - 1] - in[in.size() - 2];
    follow(in), yaw = std::atan2(-last.z, last.x);
  }
  // ---- stairs, a bridge
  void stairs(int steps, float rise, Look of) {
    apart = 0.55f;
    for (int i = 0; i < steps; i++) {
      const float top = pen.y + rise, low = 0;
      box(beside(0, 0, (top - low) / 2 - pen.y), {apart / 2 - 0.004f, (top - low) / 2, 0.62f}, yaw, of, false, 1, 0.5f);
      pen.y = top, set(), pen = pen + way(yaw) * apart, gone += apart;
    }
    rest = 0;
  }
  void deck(float far, Look of, bool legs = true) {        // a board under the pen's way
    box(beside(far / 2 - apart / 2, 0, -0.09f), {far / 2, 0.09f, 0.62f}, yaw, of, false, 1, 0.5f);
    if (legs) for (float at = 0.6f; at < far; at += 3.2f) for (const float side : {-0.5f, 0.5f}) box(beside(at - apart / 2, side, -0.18f - (pen.y - 0.18f) / 2), {0.09f, (pen.y - 0.18f) / 2, 0.09f}, yaw, of, false);
  }
  // ---- a ball that waits, and a channel for it: from A to B
  void channel(V3 a, V3 b, float half, Look of, float wall = 0.3f) {
    const V3 d = b - a;
    const float flat = std::hypot(d.x, d.z), pitch = std::atan2(d.y, flat), turn = std::atan2(-d.z, d.x), far = length(d) / 2;
    const V3 middle = (a + b) * 0.5f, left{-std::sin(turn), 0, -std::cos(turn)}, up{-std::sin(pitch) * std::cos(turn), std::cos(pitch), std::sin(pitch) * std::sin(turn)};
    box(middle - up * 0.06f, {far + 0.03f, 0.06f, half + 0.08f}, turn, of, false, 1, 0.5f, pitch);
    for (const float s : {-1.f, 1.f}) box(middle + left * (s * (half + 0.04f)) + up * (wall / 2), {far, wall / 2, 0.04f}, turn, of, false, 1, 0.1f, pitch);
  }
  // A ball's run to and fro, down to the floor; RUNS is odd, so it comes out ahead.
  void zigzag(float far, int runs, Look of, Look post, Look ball_of) {
    const float r = 0.36f, half = r + 0.07f, high = pen.y - 0.08f, each = high / runs, fall = std::min(0.75f, each * 0.45f);
    pen = beside(0.12f, 0), set(1.35f), pen = beside(0.95f, 0);
    ball(beside(0, 0, r), r, ball_of, 0.8f), pieces.back().at.y += 0;
    const V3 origin = beside(0.5f, 0);
    const auto place = [&](float along, float y) { const V3 w = way(yaw); return V3{origin.x + w.x * along, y, origin.z + w.z * along}; };
    channel(place(-1.05f, pen.y), place(0, pen.y), half, of);
    float y = pen.y;
    for (int k = 0; k < runs; k++) {
      const bool there = k % 2 == 0, out = k == runs - 1;
      const float a = there ? 0 : far, b = there ? far : 0, end = out ? b : b + (there ? -1.05f : 1.05f), low = out ? 0.09f : y - fall;
      channel(place(k ? a : 0, y), place(end, low), half, of);
      if (out) break;
      const float under = there ? 1.35f : 0;                // below the ball goes out
      box(place(b + (there ? 0.06f : -0.06f), (low + 0.8f + under) / 2), {0.06f, (low + 0.8f - under) / 2, half + 0.12f}, yaw, post, false, 1, 0.1f);
      if (there) for (const float s : {-1.f, 1.f}) { const V3 w = way(yaw), at = place(b + 0.06f, under / 2); box(at + V3{w.z, 0, -w.x} * (s * (half + 0.18f)), {0.06f, under / 2, 0.06f}, yaw, post, false); }
      y = low - (each - fall);
    }
    pen = place(far + 0.9f, 0), rest = 0;
  }
  // ---- each taller than the one before, the last of them books
  void taller(int count, float by, std::function<Look(int)> of) {
    float size = 1;
    for (int i = 0; i < count; i++) {
      size *= by;
      pen = beside(0.55f * size * 0.5f, 0);
      const int k = stone(pen, yaw, of(i), size);
      (void)k, pen = beside(0.55f * size * 0.5f, 0);
    }
    pen = beside(size * 0.30f, 0), rest = 0;
  }
  // ---- a field: from one stone to a row of WIDE, then ROWS more that show a picture
  struct Sign { V3 middle; float looks, large; };          // a picture on the floor, and how the eye has to turn to see it upright
  std::vector<Sign> signs;
  void field(int wide, int rows, std::function<Colour(float, float)> fan, std::function<Colour(int, int)> picture, Colour face, bool from_one = true) {
    const float down = 0.6f, over = 0.56f;
    for (int r = from_one ? 0 : wide; r < wide + rows; r++) {
      const int many = std::min(r + 1, wide - (r - wide + 1 > 0 ? (r - wide + 1) % 2 : 0));
      for (int i = 0; i < many; i++) {
        const float left = ((many - 1) / 2.f - i) * over;
        const Colour c = r < wide ? fan(float(r) / wide, many > 1 ? float(i) / (many - 1) : 0.5f) : picture(i, r - wide);
        Look l = look(r < wide ? c : face);
        l.back[0] = c.r, l.back[1] = c.g, l.back[2] = c.b;
        stone(beside(0, left), yaw, l);
      }
      pen = beside(down, 0);
    }
    signs.push_back({beside(-rows * down / 2, 0), yaw - Pi / 2, std::max(wide * over, rows * down)}), rest = 0;
  }
  // From one stone to a row of WIDE, and each of these leads a half circle of its own, to the left; the outermost goes on.
  void rainbow(int wide, float between, float radius, std::function<Look(int, float)> of) {
    const float down = 0.6f;
    for (int r = 0; r < wide; r++, pen = beside(down, 0)) for (int i = 0; i <= r; i++) stone(beside(0, (r / 2.f - i) * 0.56f), yaw, of(i + (wide - 1 - r) / 2, 0));
    // The lanes draw apart ...
    const V3 from = pen;
    const float yaw0 = yaw, apart_far = (wide - 1) / 2.f * between * 1.9f;
    V3 ends;
    for (int i = 0; i < wide; i++) {
      const float left0 = ((wide - 1) / 2.f - i) * 0.56f, left1 = ((wide - 1) / 2.f - i) * between, own = radius - left1;
      pen = from, yaw = yaw0;
      std::vector<V3> line;
      for (int k = 0; k <= 60; k++) { const float t = k / 60.f, s = t * t * (3 - 2 * t); line.push_back(beside(t * apart_far, left0 + (left1 - left0) * s)); }
      const V3 middle = beside(apart_far, radius);
      const float long_ = apart_far + own * Pi;
      for (int k = 1; k <= 200; k++) { const float a = Pi * k / 200; line.push_back(middle + way(yaw0) * (own * std::sin(a)) - V3{way(yaw0).z, 0, -way(yaw0).x} * (own * std::cos(a))); }
      rest = 0, gone = 0, paint = [=](float g) { return of(i, g / long_); };
      follow(line), ends = pen;
    }
    pen = ends, yaw = yaw0 + Pi;
  }
  // A round tower of loose bricks.
  void tower(V3 foot, float radius, int around, int layers, Look one, Look other) {
    constexpr V3 half{0.50f, 0.13f, 0.27f};
    for (int l = 0; l < layers; l++) for (int i = 0; i < around; i++) {
      const float a = (i + (l % 2) * 0.5f) * 2 * Pi / around;
      box(foot + V3{radius * std::cos(a), half.y * (2 * l + 1), radius * std::sin(a)}, half, -a + Pi / 2, l % 4 < 2 ? one : other, true, 0.6f, 0.55f);
    }
  }
  // ---- a heavy bob on a rod, held up by a tall stone; when that falls it swings along SWING and hits what stands there
  int pendulum(V3 foot, float swing, float high, float rod, float angle, Look of, Look prop_of, float prop_yaw) {
    const V3 w = way(swing);
    const float r = 0.13f * rod, a = angle * Pi / 180;
    const V3 hinge = foot + V3{0, high, 0}, bob = hinge - w * (rod * std::sin(a)) - V3{0, rod * std::cos(a), 0};
    const V3 left{w.z, 0, -w.x};
    for (const float s : {-1.f, 1.f}) box(foot + left * (s * 1.5f) + V3{0, high / 2 + 0.1f, 0}, {0.12f, high / 2 + 0.1f, 0.12f}, swing, look(Walnut, Wood), false);
    box(hinge + V3{0, 0.12f, 0}, {0.12f, 0.10f, 1.62f}, swing, look(Walnut, Wood), false);
    const int b = ball(bob, r, of, 7);
    hang(b, hinge, rod), b3Body_SetLinearDamping(pieces[b].body, 0.12f), hangs.push_back({b, hinge});
    const float prop = bob.y - r - 0.005f;
    return stone({bob.x, 0, bob.z}, prop_yaw, prop_of, prop);
  }
  struct Hangs { int piece; V3 from; };
  std::vector<Hangs> hangs;
  b3JointId hang(int piece, V3 from, float far) {          // on a thread
    if (b3Body_IsValid(wall) == false) { b3BodyDef d = b3DefaultBodyDef(); wall = b3CreateBody(world, &d); }
    b3DistanceJointDef j = b3DefaultDistanceJointDef();
    j.base.bodyIdA = wall, j.base.bodyIdB = pieces[piece].body;
    j.base.localFrameA = {{from.x, from.y, from.z}, {{0, 0, 0}, 1}}, j.base.localFrameB = {{0, 0, 0}, {{0, 0, 0}, 1}};
    j.length = far, j.enableLimit = true, j.minLength = 0.1f, j.maxLength = far, j.enableSpring = true, j.hertz = 0, j.dampingRatio = 0;
    return b3CreateDistanceJoint(world, &j);
  }
  // ---- a burning match, set like a stone: where it falls it lights what it touches
  int match(float size) {
    const int i = box(beside(0, 0, size / 2), {0.075f, size / 2, 0.075f}, yaw, look({.80f, .62f, .38f}, Stick), true, 1.4f, 0.4f);
    pieces[i].stone = true, stones++, matches.push_back({i, size / 2});
    return i;
  }
  void candle(V3 foot, float high) { box(foot + V3{0, high / 2, 0}, {0.26f, high / 2, 0.26f}, 0.3f, look(Bone, Wax), false), pieces.back().form = Candlestick, candles.push_back({foot + V3{0, high + 0.16f, 0}}); }
  // A broad board falls on two: on the line, which goes on, and on a match beside it, which finds a candle.
  void lights(int side) {
    pen = beside(0.35f, 0);
    const int i = box(beside(0, 0, 0.9f), {0.12f, 0.9f, 1.05f}, yaw, look(Walnut, Wood), true, 0.7f, 0.22f);
    pieces[i].stone = true, stones++;
    const V3 on = pen, stick = beside(0.75f, side * 0.80f);
    pen = stick, match(2.2f), candle(beside(1.6f, 0), 1.3f);
    pen = on, pen = beside(0.8f, 0), rest = 0;
  }
  // A match falls against a candle; its flame burns the thread that holds a ball, which falls into a channel and runs on.
  void candlelight(Look of, Look ball_of) {
    const V3 w = way(yaw), left{w.z, 0, -w.x}, stands = beside(0, 0);
    match(2.2f);
    const V3 foot = stands + w * 1.6f, wick = foot + V3{0, 1.46f, 0}, tied = foot + left * 1.4f + V3{0, 0.5f, 0};
    candle(foot, 1.3f);
    const V3 over = wick + V3{0, 0.45f, 0}, up = (over - tied) * (1 / 1.4f), hook = tied + up * 4.8f;
    box(foot + left * 1.4f + V3{0, 0.25f, 0}, {0.14f, 0.25f, 0.14f}, yaw, of, false);
    Thread t;
    t.from = hook, t.tied = tied, t.burnt_at = over, t.weight = hooked(hook, of, ball_of, t.joint), threads.push_back(t);
  }
  // A ball on a hook, held by its thread, over a channel that goes on. Its piece.
  int hooked(V3 hook, Look of, Look ball_of, b3JointId &joint) {
    const V3 w = way(yaw), left{w.z, 0, -w.x}, low{hook.x, 0, hook.z}, a = low - w * 0.9f + V3{0, 1.9f, 0}, b = low + w * 5.2f + V3{0, 0.09f, 0};
    for (const float s : {-1.f, 1.f}) box(V3{hook.x, hook.y / 2 + 0.1f, hook.z} + left * (s * 1.0f) - w * 0.3f, {0.11f, hook.y / 2 + 0.1f, 0.11f}, yaw, of, false);   // beside the thread
    box(hook - w * 0.3f + V3{0, 0.3f, 0}, {0.11f, 0.09f, 1.11f}, yaw, of, false), box(hook - w * 0.12f + V3{0, 0.14f, 0}, {0.29f, 0.07f, 0.07f}, yaw, look(Gold, Brass), false);
    const int i = ball(hook - V3{0, 1.7f, 0}, 0.4f, ball_of, 1.5f);
    joint = hang(i, hook, 1.7f);
    channel(a, b, 0.5f, look(Maple, Wood), 0.45f);
    box(a - w * 0.08f + V3{0, 0.05f, 0}, {0.06f, 0.65f, 0.58f}, yaw, look(Maple, Wood), false);
    for (const float s : {-1.f, 1.f}) box(low + left * (s * 0.62f) + V3{0, 0.62f, 0}, {0.07f, 0.62f, 0.07f}, yaw, of, false);
    pen = {b.x, 0, b.z}, pen = beside(0.9f, 0), rest = 0;
    return i;
  }
  // A bell in its frame; what comes last strikes it.
  void finale(float size, Look of) {
    const V3 w = way(yaw), left{w.z, 0, -w.x}, hung = beside(size * 0.42f + 0.75f, 0, size * 1.12f + 0.95f);
    for (const float s : {-1.f, 1.f}) box(V3{hung.x, hung.y / 2 + 0.1f, hung.z} + left * (s * size * 0.75f), {0.13f, hung.y / 2 + 0.1f, 0.13f}, yaw, of, false);
    box(hung + V3{0, 0.16f, 0}, {0.13f, 0.11f, size * 0.75f + 0.13f}, yaw, of, false);
    bell(hung, size);
  }
  void bell(V3 hung, float size) {
    const int i = box(hung - V3{0, size * 0.62f, 0}, {size * 0.42f, size * 0.5f, size * 0.42f}, 0, look(Gold, Brass), true, 6);
    pieces[i].form = Bellshape;
    hang(i, hung, size * 0.62f), b3Body_SetAngularDamping(pieces[i].body, 1.5f), b3Body_SetLinearDamping(pieces[i].body, 0.4f), bells.push_back({i, hung, size});
  }
  V3 tip(const Match &m) const { const Piece &p = pieces[m.piece]; const float *q = p.q, h = m.up; return p.at + V3{2 * (q[0] * q[1] - q[3] * q[2]) * h, (1 - 2 * (q[0] * q[0] + q[2] * q[2])) * h, 2 * (q[1] * q[2] + q[3] * q[0]) * h}; }
  void step() {
    Chain::step();
    for (Candle &c : candles) if (!c.burns) for (const Match &m : matches) if (length(tip(m) - c.wick) < 0.42f && (c.heat += Step) > 0.12f) c.burns = true, c.since = time;
    for (Thread &t : threads) if (t.whole) {
      for (const Candle &c : candles) if (c.burns && std::hypot(c.wick.x - t.burnt_at.x, c.wick.z - t.burnt_at.z) < 0.5f && t.burnt_at.y > c.wick.y && t.burnt_at.y < c.wick.y + 1.2f) t.heat += Step;
      if (t.heat > 1.6f) t.whole = false, b3DestroyJoint(t.joint, true);
    }
    for (Bell &b : bells) for (size_t i = heard; i < knocks.size(); i++) if ((knocks[i].piece == b.piece || knocks[i].other == b.piece) && knocks[i].speed > 1.5f) b.rung = time;
    heard = knocks.size();
  }
  bool free(V3 at, size_t until = ~size_t(0)) const {
    for (size_t i = 1; i < std::min(until, pieces.size()); i++) if (const V3 d = pieces[i].at - at; pieces[i].form == Box && pieces[i].at.y - pieces[i].half.y < 1) {
      const V3 w = way(pieces[i].yaw);
      if (std::fabs(d.x * w.x + d.z * w.z) < pieces[i].half.x + 0.3f && std::fabs(d.x * w.z - d.z * w.x) < pieces[i].half.z + 0.3f) return false;
    }
    return true;
  }
  void hushed() { knocks.clear(), heard = 0; }
  // The stones set since FROM are gone again: a finger's line that was the beginning of two fingers' move.
  void take_back(size_t from) {
    for (; pieces.size() > from; pieces.pop_back()) b3DestroyBody(pieces.back().body), stones--, falls -= pieces.back().fallen;
    std::erase_if(touched, [&](int i) { return size_t(i) >= from; }), std::erase_if(knocks, [&](const Knock &k) { return size_t(k.piece) >= from || k.other >= int(from); }), heard = std::min(heard, knocks.size());
    if (last >= int(from)) last = -1;
  }
 private:
  static constexpr float String = 1.1f;
  V3 hand;
  struct { V3 pen; float yaw, rest; } was;
  float pulled = 0;
  int lined = 0, strokes = 0;
  bool parted = false;                                     // the line has come upon something that stands
  // As near beside the nearest stone of a row as there is room, turned away from it, a stone is struck as that one falls: the pen goes on from there.
  bool joins(V3 to) {
    int beside_it = -1;
    float nearest = 1.8f;
    for (int i = 1; i < lined; i++) if (const Piece &p = pieces[i]; p.stone && !p.woke && p.at.y < 0.6f && p.form == Box) if (const float d = std::hypot(p.at.x - to.x, p.at.z - to.z); d < nearest) nearest = d, beside_it = i;
    if (beside_it < 0) return false;
    const Piece p = pieces[beside_it];
    const V3 w = way(p.yaw), left{w.z, 0, -w.x}, foot{p.at.x, 0, p.at.z};
    const float side = dot(to - foot, left) < 0 ? -1 : 1, turned = p.yaw + side * 0.6f;
    for (float off = 0.34f; off < 0.52f; off += 0.02f) for (const float along : {0.27f, 0.20f, 0.34f}) if (const V3 spot = foot + w * along + left * (side * off); clear(spot, turned)) {
      pen = spot, yaw = turned, set(), rest = apart;
      return true;
    }
    return false;
  }
  // Whether a stone there would stand in nothing else.
  bool clear(V3 spot, float turned) const {
    const V3 u = way(turned), v{u.z, 0, -u.x};
    for (size_t i = 1; i < pieces.size(); i++) if (const Piece &p = pieces[i]; std::fabs(p.at.x - spot.x) < 12 && std::fabs(p.at.z - spot.z) < 12 && p.at.y - p.half.y < 1) {
      const V3 d = p.at - spot, a = way(p.yaw), b{a.z, 0, -a.x};
      const auto apart_on = [&](V3 n) { return std::fabs(dot(d, n)) > Deep / 2 * std::fabs(dot(u, n)) + Wide / 2 * std::fabs(dot(v, n)) + p.half.x * std::fabs(dot(a, n)) + p.half.z * std::fabs(dot(b, n)) - 0.01f; };
      if (!apart_on(u) && !apart_on(v) && !apart_on(a) && !apart_on(b)) return false;
    }
    return true;
  }
  static std::function<Look(float)> by_hand(int n) { return [n](float g) { return look(hue(0.02f + 0.31f * n + g / 90)); }; }
  // On towards a place as far as it is away, never turning so sharply that a stone would miss the next.
  void line_to(V3 to, float more = 0) {
    constexpr float Fine = 0.02f, Bend = 1 / 1.5f;
    for (float left = length(to - pen) + more; left > 0 && length(to - pen) > Fine; left -= Fine) {
      const V3 d = to - pen;
      const float wanted = std::remainder(std::atan2(-d.z, d.x) - yaw, 2 * Pi);
      yaw += int(pieces.size()) == lined ? wanted : std::clamp(wanted, -Bend * Fine, Bend * Fine);
      if (rest <= 0) {
        const bool stands = free(pen);
        if (stands && !(parted && joins(pen))) set();
        parted = !stands, rest = apart;
      }
      pen = pen + way(yaw) * Fine, rest -= Fine, gone += Fine, pulled += Fine;
    }
  }
  size_t heard = 0;                                        // of the knocks
  b3BodyId wall{};
};
