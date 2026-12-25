// course.h: a pen that sets stones along its way, and the devices from the shelf. Every one works by what touches it.
#pragma once
#include "chain.h"
#include "program.h"

#include <array>
#include <chrono>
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
// A command, a letter a stone; the last of them starts it, and what is held by ENDS falls as it ends: well, or not.
struct Typed { std::string command; std::vector<int> keys; int enter = -1; std::unique_ptr<Program> program; double since = 0, ended = 0, began = 0; bool done = false; V3 screen; float looks = 0; std::string says; int status = -1;
  static constexpr double Longest = 10;                    // seconds a program may take; then it is ended, which is no good end
  static double now() { return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count(); }
};
struct Held { b3JointId joint{}; int typed, weight; bool well; V3 from; bool whole = true; };
struct Shows { int typed, tall, along; size_t sign; };    // a field that shows what it said
struct Bell { int piece; V3 hung; float size; double rung = -100; };

class Course : public Chain {
 public:
  using Chain::Chain;
  std::vector<Match> matches;
  std::vector<Candle> candles;
  std::vector<Thread> threads;
  std::vector<Bell> bells;
  std::vector<Typed> typed;
  std::vector<Held> held;
  std::vector<Shows> shows;
  struct Way { size_t from, to; int typed; bool well; };   // these pieces are only for one of a program's two ends
  std::vector<Way> ways;
  bool counts(size_t i) const { for (const Way &w : ways) if (i >= w.from && i < w.to && (!typed[w.typed].done || w.well != (typed[w.typed].status == 0))) return false; return pieces[i].stone; }
  const std::atomic<bool> *patient = nullptr;              // set, the room's time stands still until a program has ended, or this is true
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
    apart = 0.55f, hand = pen, pulled = 0, gone = 0, lined = int(pieces.size()), paint = by_hand(strokes++);
  }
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
    if (pulled > 0 || length(hand - pen) > 0.3f) line_to(hand);
    if (int(pieces.size()) == lined) pen = was.pen, yaw = was.yaw, rest = was.rest, strokes--;   // only a touch
    return int(pieces.size()) - lined;
  }
  void draw(const std::vector<V3> &line) { begin_line(line[0]); for (size_t i = 1; i < line.size(); i++) draw_to(line[i]); end_line(); }
  // The inside of a drawn loop, full of stones: arcs about the place where the loop begins, each stone behind one that can
  // reach it. Fallen they show the loop's own outline, ring within ring. How many there are.
  int fill(const std::vector<V3> &loop) {
    std::vector<V3> edge;
    V3 middle;
    for (const V3 &p : loop) if (edge.empty() || length(p - edge.back()) > 0.4f) edge.push_back(p), middle = middle + p;
    const float hue0 = 0.02f + 0.31f * strokes;
    begin_line(loop[0]);
    if (edge.size() < 6) return 0;
    middle = middle * (1.f / edge.size());
    const V3 entry = pen;
    const float axis = std::atan2(-(middle.z - entry.z), middle.x - entry.x);
    const auto inside = [&](V3 p, float &near) {
      bool in = false;
      near = 1e9f;
      for (size_t i = 0, k = edge.size() - 1; i < edge.size(); k = i++) {
        const V3 a = edge[k], d = edge[i] - a, q = p - a;
        if ((edge[i].z > p.z) != (a.z > p.z) && p.x < a.x + d.x * (p.z - a.z) / d.z) in = !in;
        near = std::min(near, length(q - d * std::clamp(dot(q, d) / std::max(1e-6f, dot(d, d)), 0.f, 1.f)));
      }
      return in;
    };
    constexpr float Down = 0.6f, Over = 0.56f;
    std::vector<float> before{axis}, now;                  // at which angles the last arc's stones stand
    float farthest = 0;
    const int from = int(pieces.size());
    V3 end = entry;
    for (int ring = 0; ring < 160 && !before.empty(); ring++, before = now) {
      const float r = ring * Down, by = ring ? Over / r : 1;
      now.clear();
      const int many = ring > 1 ? int(1.5f / by) : 0;      // the first two one behind the other: from there it can open
      for (int i = -many; i <= many; i++) {
        const float angle = axis + (i + (ring > 1 && ring % 2 == 0 ? 0.5f : 0)) * by;
        const V3 at = entry + way(angle) * r;
        float near = 0;
        const bool in = (inside(at, near) && near > 0.25f) || (r < 5 && std::fabs(angle - axis) * r < 0.29f);   // out of a pointed corner
        const auto close = std::min_element(before.begin(), before.end(), [&](float a, float b) { return std::fabs(a - angle) < std::fabs(b - angle); });
        if (ring > 1 && (!in || std::fabs(*close - angle) * r > 0.44f)) continue;
        if (!free(at, from)) continue;
        const Colour c = near < 0.8f ? Colour{.80f, .74f, .62f} : hue(hue0 + 0.11f * std::floor((near - 0.8f) / 0.9f), 0.05f);
        Look l = look({.80f, .74f, .62f});
        l.back[0] = c.r, l.back[1] = c.g, l.back[2] = c.b;
        const int k = stone(at, angle, l);
        if (first < 0) first = k;
        now.push_back(angle);
        if (r > farthest) farthest = r, end = at, yaw = angle;
      }
    }
    pen = end + way(yaw) * 0.6f, rest = 0;
    return int(pieces.size()) - from;
  }
  static constexpr const char *Shelf[] = {"Spiral", "Rainbow", "Ball", "Books", "Tower", "Candles", "Picture", "Bell"};
  // One from the shelf, where the pen is and going its way.
  void device(int which, std::function<Colour(int, int, int, int)> picture) {
    const Look oak = look(Oak, Wood), walnut = look(Walnut, Wood), maple = look(Maple, Wood), brass = look(Gold, Brass), iron = look({.09f, .09f, .10f}, Iron);
    const float from = 0.02f + 0.31f * strokes++;
    paint = [from](float g) { return look(hue(from + g / 90)); }, gone = 0, apart = 0.55f, go(1.4f);
    switch (which) {
      case 0: paint = [from](float g) { return look(hue(from + g / 70)); }, spiral(6.8f, 3.2f, 1.35f, 1); break;
      case 1: rainbow(7, 1.25f, 9, [](int i, float along) { return look(hue(0.02f + i * 0.13f + 0.06f * along, 0.05f)); }); break;
      case 2: stairs(16, 0.34f, oak), deck(5.6f, oak), go(4.2f), zigzag(8, 3, maple, oak, brass); break;
      case 3: taller(6, 1.27f, cover), pen = beside(1.1f, 0); break;
      case 4: wrecks(1); break;
      case 5: for (int i = 0; i < 3; i++) lights(i % 2 ? 1 : -1), go(1.6f), arc(9, i % 2 ? 34 : -34), go(1.6f); break;
      case 6: field(32, 24, [from](float far, float side) { return hue(from + 0.35f * far + 0.08f * std::sin(side * 7), 0.15f); }, [&](int i, int r) { return picture(i, r, 32, 24); }, {.80f, .74f, .62f}); break;
      default: taller(5, 1.25f, cover), finale(3, walnut);
    }
    (void)iron;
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
  // Whether what was set since FROM stands in the room, and in nothing else's place.
  bool fits(size_t from, float wide, float deep) const {
    const auto about = [](const Piece &p) { return p.form == Ball ? p.half.x : std::min(p.half.x, p.half.z) + 0.2f; };
    for (size_t i = from; i < pieces.size(); i++) {
      const Piece &p = pieces[i];
      if (std::fabs(p.at.x) > wide - 1 || std::fabs(p.at.z) > deep - 1) return false;
      for (size_t k = 1; k < from; k++) if (const Piece &o = pieces[k]; std::fabs(o.at.x - p.at.x) < 12 && std::fabs(o.at.z - p.at.z) < 12 && std::fabs(o.at.y - p.at.y) < o.half.y + p.half.y) {
        const V3 d = o.at - p.at, u = way(p.yaw), v = way(o.yaw);
        const auto inside = [&](V3 d, V3 u, const Piece &p, float more) { return std::fabs(d.x * u.x + d.z * u.z) < p.half.x + more && std::fabs(d.x * u.z - d.z * u.x) < p.half.z + more; };
        if (inside(d, u, p, about(o)) || inside(d, v, o, about(p))) return false;
      }
    }
    return true;
  }
  bool waits() const {                                     // for a flame, or a program
    for (const Thread &t : threads) if (t.whole && t.heat > 0) return true;
    for (const Typed &t : typed) if (t.program && !t.done) return true;
    for (const Held &h : held) if (!h.whole && time < typed[h.typed].ended + 2.2) return true;
    return false;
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
  struct Sign { V3 middle; float looks, large; std::vector<std::array<int, 3>> stones; };   // a picture on the floor, how the eye has to turn to read it, and its stones: which, across, along
  std::vector<Sign> signs;
  void field(int wide, int rows, std::function<Colour(float, float)> fan, std::function<Colour(int, int)> picture, Colour face, bool from_one = true) {
    const float down = 0.6f, over = 0.56f;
    std::vector<std::array<int, 3>> set;
    for (int r = from_one ? 0 : wide; r < wide + rows; r++) {
      const int many = std::min(r + 1, wide - (r - wide + 1 > 0 ? (r - wide + 1) % 2 : 0));
      for (int i = 0; i < many; i++) {
        const float left = ((many - 1) / 2.f - i) * over;
        const Colour c = r < wide ? fan(float(r) / wide, many > 1 ? float(i) / (many - 1) : 0.5f) : picture(i, r - wide);
        Look l = look(r < wide ? c : face);
        l.back[0] = c.r, l.back[1] = c.g, l.back[2] = c.b;
        const int k = stone(beside(0, left), yaw, l);
        if (first < 0) first = k;
        if (r >= wide) set.push_back({k, i, r - wide});
      }
      pen = beside(down, 0);
    }
    signs.push_back({beside(-rows * down / 2, 0), yaw - Pi / 2, std::max(wide * over, rows * down), std::move(set)}), rest = 0;
  }
  // A word that the chain runs through from its first letter to its last: SET says which stones are the letters'.
  void word(int tall, int along, std::function<bool(int, int)> set) {
    const float hue0 = 0.02f + 0.31f * strokes++;
    apart = 0.55f, paint = [=](float g) { return look(hue(hue0 + g / 90)); }, gone = 0, go(1.4f);
    field(tall, along, [=](float far, float) { return mix(hue(hue0 + 0.3f * far), Night, far * far); },
          [&](int i, int r) { return set(i, r) ? Lit : Night; }, {.80f, .74f, .62f});
    signs.back().looks += Pi / 2;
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
  // COMMAND in stones, and beside them the screen it runs on. Which one it is.
  int types(const std::string &command, int side) {
    typed.push_back({command});
    Typed &t = typed.back();
    const float long_ = command.size() * KeyApart;
    const V3 middle = beside(long_ / 2 + 0.6f, side * 5.2f, 3.5f);
    t.screen = middle, t.looks = yaw + (side > 0 ? 0 : Pi), screen(middle, side), pen = beside(0.66f - (apart - rest), 0);
    for (const char c : command) {
      const int i = box(beside(0, 0, KeyHalf.y), KeyHalf, yaw, look(c == ' ' ? Colour{.10f, .11f, .12f} : Bone, Of::Key), true, 0.5f, 0.22f);
      pieces[i].stone = true, stones++, pieces[i].mark = uint32_t(c), t.keys.push_back(i);
      if (first < 0) first = i;
      pen = beside(KeyApart, 0);
    }
    t.enter = box(beside(0, 0, KeyHalf.y), {KeyHalf.x, KeyHalf.y, KeyHalf.z * 1.5f}, yaw, look({.90f, .55f, .06f}, Of::Key), true, 0.5f, 0.22f);
    pieces[t.enter].stone = true, stones++, pieces[t.enter].mark = 1;
    pen = beside(2.6f, 0), rest = 0;
    return int(typed.size()) - 1;
  }
  void screen(V3 middle, int side) {
    const float turn = yaw + (side > 0 ? 0 : Pi);
    const int i = box(middle, {5.6f, 3.1f, 0.16f}, turn, look({.02f, .021f, .022f}, Of::Screen), false);
    pieces[i].mark = uint32_t(typed.size()) - 1;
    box({middle.x, 0.12f, middle.z}, {2.2f, 0.12f, 1.1f}, turn, look({.09f, .09f, .10f}, Iron), false);
    box({middle.x, 0.32f, middle.z}, {0.4f, 0.2f, 0.12f}, turn, look({.09f, .09f, .10f}, Iron), false);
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
  // One that is let go if program WHICH ends well, or if it doesn't.
  void waits_for(int which, bool well, Look of, Look ball_of) {
    Held h{{}, which, -1, well, beside(1.0f, 0, 5.1f)};
    h.weight = hooked(h.from, of, ball_of, h.joint), held.push_back(h);
  }
  void runs(const std::string &command) { apart = 0.55f, paint = by_hand(strokes++), gone = 0, go(1.4f); const int which = types(command, 1); waits_for(which, true, look(Walnut, Wood), look({.09f, .09f, .10f}, Iron)); }
  // A field that will show in letters what program WHICH says; until it has, it shows nothing. ALONG and TALL in stones.
  void answer(int which, int tall, int along) {
    word(tall, along, [](int, int) { return false; });
    shows.push_back({which, tall, along, signs.size() - 1});
  }
  // What a field shows of it: its first line.
  static std::string first_line(const Typed &t) { return t.says.empty() ? "ok" : t.says.substr(0, t.says.find('\n')); }
  std::function<std::function<bool(int, int)>(const std::string &, int, int)> letters;   // TEXT as a picture, so high, so wide
  void ends(Typed &t) {
    t.done = true, t.says = t.program->says(), t.status = t.program->status();
    const int which = int(&t - typed.data());
    for (Held &h : held) if (h.typed == which && h.well == (t.status == 0)) h.whole = false, b3DestroyJoint(h.joint, true);
    for (const Shows &s : shows) if (s.typed == which && letters) {
      const auto set = letters(first_line(t), s.tall, s.along);
      for (const auto &[i, across, along] : signs[s.sign].stones) if (!pieces[i].woke && set(across, along)) pieces[i].look.back[0] = Lit.r, pieces[i].look.back[1] = Lit.g, pieces[i].look.back[2] = Lit.b, touched.push_back(i);
    }
  }
  static constexpr Colour Night{.02f, .05f, .15f}, Lit{.98f, .70f, .16f};
  static constexpr V3 KeyHalf{0.10f, 0.68f, 0.50f};
  static constexpr float KeyApart = 0.80f;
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
    for (Typed &t : typed) if (!t.done) {
      if (!t.program && pieces[t.enter].fallen) t.program = std::make_unique<Program>(t.command), t.since = time, t.began = Typed::now();
      if (!t.program) continue;
      while (patient && !*patient && !t.program->ended() && Typed::now() < t.began + Typed::Longest) usleep(1000);
      if (Typed::now() > t.began + Typed::Longest) t.program->stop();
      if (!t.ended && t.program->ended()) t.ended = std::max(time, t.since + 0.5);
      if (t.ended && time > t.ended + 1.4) ends(t);        // read, before it goes on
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
 private:
  static constexpr float String = 1.1f;
  V3 hand;
  struct { V3 pen; float yaw, rest; } was;
  float pulled = 0;
  int lined = 0, strokes = 0;
  static std::function<Look(float)> by_hand(int n) { return [n](float g) { return look(hue(0.02f + 0.31f * n + g / 90)); }; }
  void line_to(V3 to) {
    const V3 d = to - pen;
    const float far = length(d);
    if (far < 1e-4f) return;
    yaw = std::atan2(-d.z, d.x);
    for (float done = 0; done < far;) {
      if (rest <= 0) { if (free(pen)) set(); rest += apart; }
      const float some = std::min(far - done, rest);
      pen = pen + d * (some / far), rest -= some, gone += some, pulled += some, done += some;
      if (some <= 0) break;
    }
    pen = to;
  }
  size_t heard = 0;                                        // of the knocks
  b3BodyId wall{};
};
