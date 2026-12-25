// A cut-out drawing as a jumping jack: parts of paper on pins, a lever of each limb behind the body, strings on the levers.
// Lengths are in parts of the picture's longer side; y goes down.
#pragma once
#include <array>
#include <map>
#include "cut.hpp"

struct P2 { double x = 0, y = 0; };
inline P2 operator+(P2 a, P2 b) { return {a.x + b.x, a.y + b.y}; }
inline P2 operator-(P2 a, P2 b) { return {a.x - b.x, a.y - b.y}; }
inline P2 operator*(P2 a, double k) { return {a.x * k, a.y * k}; }
inline double dot(P2 a, P2 b) { return a.x * b.x + a.y * b.y; }
inline double size(P2 a) { return hypot(a.x, a.y); }
inline P2 turned(P2 a, double by) { return {a.x * cos(by) - a.y * sin(by), a.x * sin(by) + a.y * cos(by)}; }

struct Part { int parent = -1; P2 pin, middle; double area = 0, inertia = 0; double lever = 0, hangs = 0, side = 1, least = -0.3; bool stiff = false; int twin = -1; P2 cut, across, knot; double round = 0; std::vector<unsigned char> paper;
  // Where it was drawn; how far behind its pin the string holds; how far it was drawn from hanging down, and which way is out.
  // Its paper: 1 where it was drawn, 2 the round end that goes behind what it hangs on, with the pin's hole and the string's (knot).
  // cut and across: the middle and the direction of the line it was cut along.
  P2 at, was, speed; double turn = 0, before = 0, spin = 0; P2 place(P2 drawn) const { return at + turned(drawn - middle, turn); }
  double raised(const Part &on) const { return -side * remainder(turn - on.turn + hangs, 6.283185307); } // outwards from hanging, along the part it is on
  void raise(Part &on, double by) { const double push = -side * by / (1 / inertia + 1 / on.inertia); turn += push / inertia, on.turn -= push / on.inertia; } };
struct Grip { int part = -1; P2 drawn, to; }; // a finger on a part
struct Cord { std::vector<int> parts; P2 rest, bead; bool held = false; P2 to; double pulled = 0; }; // one string for a pair of limbs, its bead below the figure

struct Puppet {
  Cut cut; std::vector<int> of; // the part each place belongs to, -1 outside
  std::vector<Part> parts; std::vector<Cord> cords; std::map<uint32_t, Grip> grips; P2 nail, hung, last; double owed = 0; // the body's hole, the nail it hangs from, where that was a step ago; time not yet lived through
  double unit() const { return std::max(cut.width, cut.height); }
  int partAt(P2 p) const { const int x = (int)(p.x * unit()), y = (int)(p.y * unit()); return x < 0 || y < 0 || x >= cut.width || y >= cut.height ? -1 : of[(size_t)(y * cut.width + x)]; }

  void take(Cut from) {
    cut = std::move(from); of.assign(cut.inside.size(), -1); for (size_t i = 0; i < of.size(); i++) if (cut.inside[i]) of[i] = 0;
    parts = {Part{}}; cords.clear(), grips.clear(); measure();
  }
  // A tap near where a limb begins: the shortest way across the figure close to it is the cut. False where nothing comes off.
  bool joint(P2 tap) {
    const int w = cut.width, h = cut.height, near = (int)(unit() * 0.045); const P2 c = tap * unit();
    struct Way { double length, angle; int x, y; int part; }; std::vector<Way> ways;
    for (int y = (int)c.y - near; y <= c.y + near; y += 3) for (int x = (int)c.x - near; x <= c.x + near; x += 3) {
      if (x < 1 || y < 1 || x >= w - 1 || y >= h - 1 || hypot(x - c.x, y - c.y) > near) continue;
      const int part = of[(size_t)(y * w + x)]; if (part < 0) continue;
      for (int a = 0; a < 18; a++) { const double angle = a * 3.14159265 / 18; double length = 0;
        for (int side : {-1, 1}) for (double t = 1; t < unit() * 0.3; t += 1) { const int u = (int)lround(x + side * t * cos(angle)), v = (int)lround(y + side * t * sin(angle)); if (u < 0 || v < 0 || u >= w || v >= h || of[(size_t)(v * w + u)] != part) break; length++; }
        ways.push_back({length + 0.8 * hypot(x - c.x, y - c.y), angle, x, y, part}); }
    }
    std::sort(ways.begin(), ways.end(), [](const Way &a, const Way &b) { return a.length < b.length; });
    for (size_t k = 0; k < std::min<size_t>(ways.size(), 40); k++) {
      const Way &way = ways[k]; std::vector<unsigned char> open(of.size()); for (size_t i = 0; i < of.size(); i++) open[i] = of[i] == way.part;
      std::vector<size_t> line; for (int side : {-1, 1}) for (double t = 0; t < unit() * 0.3; t += 0.4) { const int u = (int)lround(way.x + side * t * cos(way.angle)), v = (int)lround(way.y + side * t * sin(way.angle)); if (u < 0 || v < 0 || u >= w || v >= h || of[(size_t)(v * w + u)] != way.part) break; for (int more : {0, 1}) if (u + more < w && open[(size_t)(v * w + u + more)]) open[(size_t)(v * w + u + more)] = 0, line.push_back((size_t)(v * w + u + more)); }
      std::vector<cutting::Patch> found; const auto patch = cutting::patches(open, w, h, found, nullptr); int first = -1, second = -1;
      for (int i = 0; i < (int)found.size(); i++) { if (first < 0 || found[(size_t)i].area > found[(size_t)first].area) second = first, first = i; else if (second < 0 || found[(size_t)i].area > found[(size_t)second].area) second = i; }
      if (second < 0 || found[(size_t)second].area < (int)(of.size() / 900)) continue;
      Part limb; limb.parent = way.part; limb.cut = P2{(double)way.x, (double)way.y} * (1 / unit()), limb.across = {cos(way.angle), sin(way.angle)}; limb.round = std::clamp((way.length - 0.8 * hypot(way.x - c.x, way.y - c.y)) / 2 / unit(), 0.016, 0.05); const int name = (int)parts.size();
      for (size_t i = 0; i < of.size(); i++) if (patch[i] == second) of[i] = name;
      for (size_t i : line) of[i] = name;
      // The middle of the line itself, then as far into the body as the end is round: turned, the round end stays behind it.
      P2 sum; for (size_t i : line) sum = sum + P2{(double)(i % (size_t)w), (double)(i / (size_t)w)}; limb.cut = sum * (1 / unit() / (double)line.size());
      P2 into = {-limb.across.y, limb.across.x}; P2 far; double many = 0; for (size_t i = 0; i < of.size(); i++) if (of[i] == name) far = far + P2{(double)(i % (size_t)w), (double)(i / (size_t)w)} * (1 / unit()), many++;
      if (dot(far * (1 / std::max(1.0, many)) - limb.cut, into) > 0) into = into * -1.0;
limb.pin = limb.cut; auto within = [&](P2 at, double r) { for (int a = 0; a < 12; a++) if (partAt(at + turned({r, 0}, a * 0.5236)) != way.part) return false; return true; };
      for (double t = 0; t < limb.round * 0.9; t += 0.002) if (partAt(limb.cut + into * t) == way.part) limb.pin = limb.cut + into * t;
      for (double t = limb.round * 0.9; t < 0.085; t += 0.002) if (within(limb.cut + into * t, 0.037)) { limb.pin = limb.cut + into * t; break; } // where the body is wide enough, no turn shows the lever
      for (Part &p : parts) if (p.parent == way.part && partAt(p.pin) == name) p.parent = name; // a hand taken off before its arm
      parts.push_back(limb), measure(); return true;
    }
    return false;
  }
  // Where a figure would bend, by its shape: what is much thinner than its body and reaches out from it is a limb, and
  // the narrow place between its two roundest parts is the neck. A first guess for a person to move.
  std::vector<P2> guess() const {
    using namespace cutting; const int w = cut.width, h = cut.height; const size_t n = cut.inside.size(); std::vector<P2> joints; auto at = [&](size_t i) { return P2{(double)(i % (size_t)w), (double)(i / (size_t)w)}; };
    std::vector<float> deep(n); for (size_t i = 0; i < n; i++) deep[i] = cut.inside[i] ? 1e6f : 0; // how far each place is from the edge
    auto least = [&](size_t i, size_t j, float far) { deep[i] = std::min(deep[i], deep[j] + far); };
    for (int y = 1; y < h - 1; y++) for (int x = 1; x < w - 1; x++) { const size_t i = (size_t)(y * w + x); least(i, i - 1, 1), least(i, i - w, 1), least(i, i - w - 1, 1.414f), least(i, i - w + 1, 1.414f); }
    for (int y = h - 2; y > 0; y--) for (int x = w - 2; x > 0; x--) { const size_t i = (size_t)(y * w + x); least(i, i + 1, 1), least(i, i + w, 1), least(i, i + w + 1, 1.414f), least(i, i + w - 1, 1.414f); }
    const float most = *std::max_element(deep.begin(), deep.end()); if (most < 6) return joints;
    // The two largest circles in it that hardly overlap: a head and a body, the upper one the head.
    const float limb = most * 0.55f; const P2 one = at((size_t)(std::max_element(deep.begin(), deep.end()) - deep.begin())); P2 two = one; float next = 0;
    for (size_t i = 0; i < n; i++) if (deep[i] > next && size(at(i) - one) > most + 0.6 * deep[i]) next = deep[i], two = at(i);
    const bool headed = next > most * 0.45f; const P2 body = headed && two.y > one.y ? two : one, head = headed && two.y > one.y ? one : two; double line = body.y - most * 0.9;
    if (headed) { // the narrowest place on the way from the one to the other
      const P2 d = body - head, across = P2{-d.y, d.x} * (1 / size(d)); double narrow = 1e9; P2 neck; for (double t = 0.15; t < 0.9; t += 0.01) { const P2 q = head + d * t; double wide = 0; for (int s : {-1, 1}) for (double k = 0; k < most * 2; k++) { const P2 u = q + across * (s * k); const int x = (int)u.x, y = (int)u.y; if (x < 0 || y < 0 || x >= w || y >= h || !cut.inside[(size_t)(y * w + x)]) break; wide++; } if (wide < narrow) narrow = wide, neck = q; }
      joints.push_back(neck * (1 / unit())), line = neck.y; } // arms begin below the neck
    std::vector<unsigned char> thick(n); std::vector<Patch> thin; for (size_t i = 0; i < n; i++) thick[i] = deep[i] > limb; const auto whole = grown(thick, w, h, limb + 1); // without what is thin
    std::vector<unsigned char> rest(n); for (size_t i = 0; i < n; i++) rest[i] = cut.inside[i] && !whole[i]; const auto of_ = patches(rest, w, h, thin, nullptr);
    struct Limb { P2 from; double many = 0, reach = 0; }; std::vector<Limb> limbs(thin.size());
    for (int y = 1; y < h - 1; y++) for (int x = 1; x < w - 1; x++) { const size_t i = (size_t)(y * w + x); if (of_[i] < 0) continue; for (size_t to : {i - 1, i + 1, i - w, i + w}) if (whole[to] && cut.inside[to]) { Limb &l = limbs[(size_t)of_[i]]; l.from = l.from + at(i), l.many++; break; } }
    for (Limb &l : limbs) if (l.many > 0) l.from = l.from * (1 / l.many);
    for (size_t i = 0; i < n; i++) if (of_[i] >= 0) if (Limb &l = limbs[(size_t)of_[i]]; l.many > 0) l.reach = std::max(l.reach, size(at(i) - l.from));
    std::vector<Limb> found; for (Limb &l : limbs) if (l.many > 0 && l.reach > std::max(unit() * 0.06, limb * 1.05) && l.from.y > line) found.push_back(l);
    std::sort(found.begin(), found.end(), [](const Limb &a, const Limb &b) { return a.reach > b.reach; }); if (found.size() > 6) found.resize(6);
    for (const Limb &l : found) joints.push_back(l.from * (1 / unit()));
    return joints;
  }
  // The body is what most hangs on, not what is largest: a child's heads are large.
  void rooted() {
    std::vector<int> hung(parts.size()); for (size_t p = 1; p < parts.size(); p++) hung[p]++, hung[(size_t)parts[p].parent]++;
    int best = 0; for (size_t p = 0; p < parts.size(); p++) if (hung[p] > hung[(size_t)best]) best = (int)p;
    if (!best) return;
    // Along the way from it to the old one each pin changes hands, and its round end goes to the other side.
    std::vector<int> way; for (int p = best; p >= 0; p = parts[(size_t)p].parent) way.push_back(p);
    for (size_t k = way.size() - 1; k > 0; k--) { Part &down = parts[(size_t)way[k]], &up = parts[(size_t)way[k - 1]]; down.parent = way[k - 1], down.cut = up.cut, down.across = up.across, down.round = up.round, down.pin = up.cut * 2 - up.pin; if (partAt(down.pin) != way[k - 1]) down.pin = up.cut; }
    parts[(size_t)best].parent = -1; std::swap(parts[0], parts[(size_t)best]);
    for (Part &p : parts) p.parent = p.parent == 0 ? best : p.parent == best ? 0 : p.parent;
    for (int &o : of) o = o == 0 ? best : o == best ? 0 : o;
  }
  void measure() {
    rooted();
    std::vector<P2> sum(parts.size()); for (Part &p : parts) p.area = p.inertia = 0;
    for (size_t i = 0; i < of.size(); i++) if (of[i] >= 0) parts[(size_t)of[i]].area++, sum[(size_t)of[i]] = sum[(size_t)of[i]] + P2{(double)(i % (size_t)cut.width), (double)(i / (size_t)cut.width)};
    for (size_t p = 0; p < parts.size(); p++) parts[p].middle = sum[p] * (1 / std::max(1.0, parts[p].area) / unit());
    for (size_t i = 0; i < of.size(); i++) if (of[i] >= 0) { const P2 d = P2{(double)(i % (size_t)cut.width), (double)(i / (size_t)cut.width)} * (1 / unit()) - parts[(size_t)of[i]].middle; parts[(size_t)of[i]].inertia += dot(d, d); }
    double top = 1e9, low = 0; for (size_t i = 0; i < of.size(); i++) if (of[i] >= 0) top = std::min(top, (double)(i / (size_t)cut.width) / unit()), low = std::max(low, (double)(i / (size_t)cut.width) / unit());
    nail = {parts[0].middle.x, (parts[0].middle.y * 2 + top) / 3};
    for (auto lies = [&] { for (int a = 0; a < 12; a++) if (partAt(nail + turned({0.022, 0}, a * 0.5236)) != 0) return false; return true; }; nail.y < parts[0].middle.y && !lies();) nail.y += 0.003; // whole paper round the hole
    last = hung = nail;
    // The limbs on the body, higher ones on one string, lower ones on the other; each lever goes on behind the body.
    cords.clear(); Cord upper, lower;
    for (size_t p = 1; p < parts.size(); p++) {
      Part &limb = parts[p]; const P2 out = limb.middle - limb.pin; const Part &on = parts[(size_t)limb.parent];
      limb.lever = std::clamp(size(out) * 0.4, 0.022, 0.026), limb.side = fabs(limb.pin.x - on.middle.x) > 0.01 ? (limb.pin.x > on.middle.x ? 1 : -1) : out.x >= 0 ? 1 : -1;
      limb.hangs = -atan2(out.x, out.y); // a turn that brings it from hanging to where it was drawn
      // Hanging, it stays on its side of the middle: how far in may it swing until its widest place is there?
      double wide = 0; for (size_t i = 0; i < of.size(); i++) if (of[i] == (int)p) { const P2 q = turned(P2{(double)(i % (size_t)cut.width), (double)(i / (size_t)cut.width)} * (1 / unit()) - limb.pin, -limb.hangs); if (q.y > size(out)) wide = std::max(wide, -limb.side * q.x); }
      limb.least = std::clamp(-(fabs(limb.pin.x - parts[0].middle.x) - wide) / std::max(1e-6, size(out) * 1.7), -0.3, 0.35);
      limb.stiff = out.y < -fabs(out.x) * 1.2; if (limb.stiff && dot(limb.pin - limb.cut, out) < 0) limb.pin = limb.cut * 2 - limb.pin; // a head, an ear: it nods on its paper and does not fall over
      if (limb.parent == 0 && !limb.stiff) (limb.pin.y < parts[0].middle.y ? upper : lower).parts.push_back((int)p);
    }
    for (size_t p = 0; p < parts.size(); p++) { parts[p].paper.assign(of.size(), 0); for (size_t i = 0; i < of.size(); i++) parts[p].paper[i] = of[i] == (int)p; }
    for (Part &p : parts) p.twin = -1;
    if (lower.parts.size() == 2) parts[(size_t)lower.parts[0]].twin = lower.parts[1], parts[(size_t)lower.parts[1]].twin = lower.parts[0], parts[(size_t)lower.parts[0]].least += 0.05, parts[(size_t)lower.parts[1]].least += 0.05; // two legs swing together and do not cross
    for (size_t p = 0; p < parts.size(); p++) {
      Part &limb = parts[p]; if (!p) continue;
      const bool strung = limb.parent == 0 && !limb.stiff; limb.knot = limb.pin + turned(P2{-limb.side * 0.71, -0.71} * limb.lever, limb.hangs); // hanging, it points into the body: pulled down, it lifts the limb outwards
      auto round = [&](P2 a, P2 b, double wide, int under) { // a band with round ends
        const int x0 = std::max(0, (int)((std::min(a.x, b.x) - wide) * unit())), x1 = std::min(cut.width - 1, (int)((std::max(a.x, b.x) + wide) * unit()) + 1), y0 = std::max(0, (int)((std::min(a.y, b.y) - wide) * unit())), y1 = std::min(cut.height - 1, (int)((std::max(a.y, b.y) + wide) * unit()) + 1);
        for (int y = y0; y <= y1; y++) for (int x = x0; x <= x1; x++) { const P2 q = P2{(double)x, (double)y} * (1 / unit()), d = b - a; const double t = std::clamp(dot(q - a, d) / std::max(1e-12, dot(d, d)), 0.0, 1.0); if (unsigned char &at = limb.paper[(size_t)(y * cut.width + x)]; !at && size(q - a - d * t) <= wide && (under < 0 || of[(size_t)(y * cut.width + x)] == under)) at = under < 0 ? 2 : 3; } };
      if (limb.stiff) { std::swap(limb.paper, parts[(size_t)limb.parent].paper); round(limb.cut, limb.pin, limb.round, (int)p); std::swap(limb.paper, parts[(size_t)limb.parent].paper); } // it lies in front, the round end is that of what it sits on
      else round(limb.cut, limb.pin, limb.round, -1);
      if (strung) round(limb.pin, limb.knot, 0.013, -1);
    }
    int side = 0; for (Cord *cord : {&upper, &lower}) if (!cord->parts.empty()) { cord->rest = {parts[0].middle.x + (side++ ? 0.06 : -0.06), low + 0.05}, cord->bead = cord->rest, cords.push_back(*cord); }
    for (Part &p : parts) p.at = p.was = p.middle, p.turn = p.before = p.spin = 0, p.speed = {};
  }

  // Where in the drawing a place of a part has its colour: behind the body the limb goes on as its mirror image; {-1, -1}: bare paper; {-2, -2}: no paper.
  P2 seen(int part, P2 drawn) const {
    const int x = (int)(drawn.x * unit()), y = (int)(drawn.y * unit()); if (x < 0 || y < 0 || x >= cut.width || y >= cut.height) return {-2, -2};
    const Part &p = parts[(size_t)part]; const unsigned char what = p.paper[(size_t)(y * cut.width + x)]; if (what != 2) return what == 1 ? drawn : what ? P2{-1, -1} : P2{-2, -2};
    const P2 d = drawn - p.cut, along = p.across * dot(d, p.across), mirrored = p.cut + along - (d - along); return partAt(mirrored) == part ? mirrored : P2{-1, -1};
  }
  // From the front: heads before the body, the limbs behind it, each a step from what it hangs on.
  int depth(int part) const { int d = 0; for (int q = part; parts[(size_t)q].parent >= 0; q = parts[(size_t)q].parent) d += parts[(size_t)q].stiff ? -1 : 1; return d; }
  std::vector<int> order() const { std::vector<int> all; for (size_t p = 0; p < parts.size(); p++) all.push_back((int)p); std::stable_sort(all.begin(), all.end(), [&](int a, int b) { return depth(a) < depth(b); }); return all; }

  // Moves p's place `r` from its middle by `push`, in shares of what each side weighs.
  static void moved(Part &p, P2 r, P2 push) { p.at = p.at + push * (1 / p.area), p.turn += (r.x * push.y - r.y * push.x) / p.inertia; }
  static double light(const Part &p, P2 r, P2 way) { const double arm = r.x * way.y - r.y * way.x; return 1 / p.area + arm * arm / p.inertia; }
  static void pulled(Part &p, P2 drawn, P2 to, double slack, double soft) { // a place of p at most `slack` from `to`
    const P2 r = turned(drawn - p.middle, p.turn), d = to - (p.at + r); const double far = size(d); if (far <= slack || far < 1e-12) return;
    const P2 way = d * (1 / far); moved(p, r, way * ((far - slack) / (light(p, r, way) + soft / p.area)));
  }
  void pinned(Part &limb) {
    Part &on = parts[(size_t)limb.parent]; const P2 a = turned(limb.pin - limb.middle, limb.turn), b = turned(limb.pin - on.middle, on.turn), d = on.at + b - limb.at - a; const double far = size(d); if (far < 1e-12) return;
    const P2 way = d * (1 / far), push = way * (far / (light(limb, a, way) + light(on, b, way))); moved(limb, a, push), moved(on, b, push * -1.0);
  }
  void step(double seconds) {
    const double dt = 0.0015; owed += seconds; const int times = (int)(owed / dt); if (times == 0) return; // always this long: a shorter step makes speeds that throw it over
    owed -= times * dt; const P2 from = last, by = hung - from; last = hung;
    for (int s = 0; s < times; s++) {
      const P2 hung = from + by * ((s + 1.0) / times); // the nail moves on a little each time: a leap throws the figure over
      for (Part &p : parts) p.was = p.at, p.before = p.turn, p.speed.y += 3.2 * dt, p.at = p.at + p.speed * dt, p.turn += p.spin * dt;
      for (int again = 0; again < 4; again++) {
        bool carried = false; for (auto &[id, g] : grips) if (g.part >= 0) pulled(parts[(size_t)g.part], g.drawn, g.to, 0, 4), carried |= g.part == 0;
        if (!carried) pulled(parts[0], nail, hung, 0, 0.5);
        for (size_t p = 1; p < parts.size(); p++) pinned(parts[p]);
        for (size_t p = 1; p < parts.size(); p++) if (Part &limb = parts[p], &on = parts[(size_t)limb.parent]; !limb.stiff) // the string's knots stop it before it turns over
          if (const double now = limb.raised(on); now > 2.8) limb.raise(on, 2.8 - now); else if (now < limb.least - 0.7) limb.raise(on, limb.least - 0.7 - now);
        for (Cord &cord : cords) for (int p : cord.parts) { // the string turns a limb outwards at least so far, and never holds it back
          Part &limb = parts[(size_t)p], &on = parts[0]; if (cord.pulled < 1e-4) continue;
          const double least = std::min(&cord == &cords[0] ? 2.2 : 1.35, 1.1 * cord.pulled / limb.lever), now = limb.raised(on);
          if (now < least) limb.raise(on, least - now);
        }
      }
      for (Part &p : parts) { p.speed = (p.at - p.was) * (1 / dt * (1 - 0.7 * dt)), p.spin = (p.turn - p.before) / dt * (1 - 1.5 * dt); }
      for (size_t p = 1; p < parts.size(); p++) { Part &limb = parts[p], &on = parts[(size_t)limb.parent]; const double rub = (limb.spin - on.spin) * std::min(1.0, 2.0 * dt); limb.spin -= rub, on.spin += rub * limb.inertia / on.inertia;
        double lacks = limb.least - limb.raised(on); if (limb.twin >= 0) lacks = (lacks + parts[(size_t)limb.twin].least - parts[(size_t)limb.twin].raised(on)) / 2;
        if (!limb.stiff && lacks > 0) { const double push = -limb.side * std::min(lacks, 0.5) * (limb.twin >= 0 ? 2500 : 700) * dt; limb.spin += push, on.spin -= push * limb.inertia / on.inertia; } // it brushes its twin and goes back
        if (limb.stiff) { // a neck of paper, near stiff
          const double back = std::clamp(limb.turn - on.turn, -1.0, 1.0) * 900 * dt; limb.spin -= back, on.spin += back * limb.inertia / on.inertia; } } // paper on a pin
      parts[0].spin -= std::clamp(remainder(parts[0].turn, 6.283185307), -1.0, 1.0) * 160 * dt; // its loop of string holds it upright
      for (Cord &cord : cords) { const P2 rest = parts[0].place(cord.rest); const double want = cord.held ? std::clamp(cord.to.y - rest.y, 0.0, 0.09) : 0; cord.pulled += std::clamp((want - cord.pulled) * 25 * dt, -0.6 * dt, 0.6 * dt); cord.bead = {cord.held ? rest.x + std::clamp(cord.to.x - rest.x, -0.05, 0.05) : rest.x, rest.y + cord.pulled}; }
    }
  }
};
