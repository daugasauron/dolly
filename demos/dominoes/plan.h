// What stands on the floor as a text, one thing a line: "line x,z x,z ...", "loop x,z ...", "word Dolly", or a name from
// the shelf ("spiral"). Each begins where the one before it ends. The floor is 180 by 120, a stone 1 high.
#pragma once
#include "evening.h"
#include "film.h"
#include "paint.h"

#include <atomic>
#include <chrono>
#include <fstream>
#include <memory>
#include <sstream>

inline double now() { return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count(); }
constexpr float RoomX = 90, RoomZ = 60, RoomY = 62;

constexpr int Line = -1, Loop = -2, Word = -3, Run = -4, Answer = -5;
struct Set { int device = Line; std::vector<V3> line; std::string text; };
struct Plan { bool evening = true; std::vector<Set> sets; int field = 0; bool asks = false; std::string command = "date +%H:%M", name; bool upright = false; };   // field: so many abreast, to measure

inline std::string named(const Set &s) {
  std::string name = s.device == Line ? "line" : s.device == Loop ? "loop" : s.device == Word ? "word " + s.text : s.device == Run ? "run " + s.text : s.device == Answer ? "answer " + s.text : Course::Shelf[s.device];
  if (s.device >= 0) name[0] = char(name[0] | 32);
  return name;
}
inline bool kept(const Plan &plan, const std::string &file) {
  std::ofstream out(file);
  for (const Set &s : plan.sets) {
    out << named(s);
    for (const V3 &p : s.line) { char at[48]; snprintf(at, sizeof at, " %.2f,%.2f", p.x, p.z), out << at; }
    out << '\n';
  }
  return bool(out.flush());
}
inline Plan planned(const std::string &file) {
  std::ifstream in(file);
  if (!in) throw std::runtime_error(file + ": cannot be read");
  Plan plan{false, {}};
  std::string text;
  for (int row = 1; std::getline(in, text); row++) {
    std::istringstream words(text);
    std::string what, more;
    if (!(words >> what) || what[0] == '#') continue;
    const auto wrong = [&](const std::string &why) { throw std::runtime_error(file + ", line " + std::to_string(row) + ": " + why); };
    Set s;
    if (what == "line" || what == "loop") {
      s.device = what == "line" ? Line : Loop;
      while (words >> more) {
        V3 p;
        if (sscanf(more.c_str(), "%f,%f", &p.x, &p.z) != 2) wrong("\"" + more + "\" is no place: x,z");
        if (!(std::fabs(p.x) < RoomX && std::fabs(p.z) < RoomZ)) wrong("\"" + more + "\" is off the floor");
        s.line.push_back(p);
      }
      if (s.line.size() < 2) wrong("a " + what + " takes two places and more: x,z x,z");
    } else if (what == "run") {
      if (!std::getline(words >> std::ws, s.text) || s.text.size() > 48) wrong("a command of 1 to 48 letters");
      s.device = Run;
    } else if (what == "answer") {
      if (!(words >> s.text) || atoi(s.text.c_str()) < 1 || atoi(s.text.c_str()) > 9) wrong("room for 1 to 9 letters: answer 5");
      if (std::none_of(plan.sets.begin(), plan.sets.end(), [](const Set &s) { return s.device == Run; })) wrong("no command before it");
      s.device = Answer;
    } else if (what == "word") {
      if (!(words >> s.text) || s.text.size() > 9) wrong("a word of 1 to 9 letters");
      s.device = Word;
    } else {
      s.device = 0;
      while (s.device < 8 && named(Set{s.device, {}, {}}) != what) s.device++;
      if (s.device == 8) wrong("\"" + what + "\" is none of line, loop, word, run, answer, spiral, rainbow, ball, books, tower, candles, picture, bell");
    }
    plan.sets.push_back(std::move(s));
  }
  return plan;
}

constexpr int Tall = 22, Size = 27;                        // of a word: its stones across, its letters
inline int along(const std::string &text) { static thread_local Letters letters; return letters.width(Size, text) + 4; }
inline int above(const std::string &text) { static thread_local Letters letters; return std::max(0, 4 - letters.top(Size, text)); }
// In N lines, as evenly as can be, and rather after a space or a sign.
inline std::vector<std::string> broken_in(const std::string &text, int n) {
  const std::u32string all = spelled(text);
  const int many = int(all.size());
  std::vector<std::string> best;
  int least = 1 << 30;
  const auto ends = [&](int i) { return i == many || all[i] == ' ' || std::u32string(U" -:/,.+").find(all[i - 1]) != std::u32string::npos ? 0 : 12; };
  const auto line = [&](int from, int to) { while (from < to && all[from] == ' ') from++; while (from < to && all[to - 1] == ' ') to--; return all.substr(from, to - from); };
  for (int a = 1; a <= many; a++) for (int b = a; b <= many; b++) {
    if ((n < 3 && b < many) || (n < 2 && a < many)) continue;
    std::vector<std::u32string> parts{line(0, a)};
    if (n > 1) parts.push_back(line(a, b));
    if (n > 2) parts.push_back(line(b, many));
    size_t longest = 0, shortest = 1000;
    for (const auto &p : parts) longest = std::max(longest, p.size()), shortest = std::min(shortest, p.size());
    if (const int cost = int(longest) * 4 + ends(a) + ends(b); shortest > 0 && cost < least) {
      least = cost, best.clear();
      for (const auto &p : parts) best.push_back(written(p));
    }
  }
  return best;
}
// How TEXT stands in a field: in as many lines as make its letters largest. Below 14 they are no letters any more: then as much as there is room for.
struct Laid { std::vector<std::string> lines; int size = 0, stands = 0; bool whole = false; };   // STANDS: so many letters of it
inline Laid laid(const std::string &text, int tall, int wide) {
  static thread_local Letters letters;
  constexpr int Least = 14;
  const float over = above(text);                          // an accent's room, for letters of Size
  Laid l;
  std::u32string rest = spelled(text);
  const int each = std::max(1, (wide - 4) / letters.width(Least, "0")), rows = std::max(1, int(tall * Size / ((Tall + over) * Least)));
  if (int(rest.size()) <= 3 * each) for (int n = 1; n <= 3; n++) {
    const std::vector<std::string> broken = broken_in(text, n);
    if (int(broken.size()) < n) break;
    int fits = int(tall * Size / ((Tall + over) * n));
    const auto widest = [&] { int most = 0; for (const std::string &x : broken) most = std::max(most, letters.width(fits, x)); return most; };
    while (fits > 1 && widest() > wide - 4) fits--;
    if (fits > l.size * 1.1f) l.size = fits, l.lines = broken;
  }
  l.whole = l.size >= Least, l.stands = int(rest.size());
  if (l.whole) return l;
  l.size = Least, l.lines.clear(), l.stands = 0;
  while (int(l.lines.size()) < rows && !rest.empty()) {
    size_t to = std::min(rest.size(), size_t(each));
    if (to < rest.size() && rest[to] != ' ') if (const size_t end = rest.find_last_of(U" -:/,.+", to - 1); end != std::u32string::npos) to = end + 1;
    l.lines.push_back(written(rest.substr(0, to))), l.stands += int(to), rest.erase(0, to);
    while (!rest.empty() && rest[0] == ' ') rest.erase(0, 1);
  }
  l.whole = rest.empty();
  return l;
}
inline std::function<bool(int, int)> lettered(const std::string &text, int tall, int wide) {
  static thread_local Letters letters;
  auto picture = std::make_shared<Canvas>();
  picture->width = wide, picture->height = tall, picture->pixels.assign(size_t(wide) * tall, 0xff000000);
  const Laid l = laid(text, tall, wide);
  const float over = above(text), line = (Tall + over) * l.size / Size, from = (tall - line * l.lines.size()) / 2;
  for (size_t k = 0; k < l.lines.size(); k++) letters.draw(*picture, std::max(2, (wide - letters.width(l.size, l.lines[k])) / 2), int(std::lround(from + line * k + (over - 4) * l.size / Size)), l.size, l.lines[k], 0xffffffff);
  return [picture](int i, int r) { return (picture->pixels[size_t(std::clamp(i, 0, picture->height - 1)) * picture->width + r] & 255) > 110; };
}
inline void write(Course &c, const std::string &text) { c.word(Tall, along(text), lettered(text, Tall, along(text))); }
inline int threads = 1;                                    // of the physics
struct End { size_t pieces; V3 at; };                      // once a thing of the plan stands: so many pieces, and the next begins here
inline std::unique_ptr<Course> made(const Plan &plan, std::vector<End> *ends = nullptr) {
  auto c = std::make_unique<Course>(plan.field ? threads : 1);
  c->letters = lettered;
  c->box({0, -1, 0}, {RoomX + 4, 1, RoomZ + 4}, 0, look(Oak, Wood), false);
  if (plan.field) c->pen = {-30, 0, 0}, c->field(plan.field, 100, dawn, [&](int i, int r) { return night(i, r, plan.field, 100); }, {.80f, .74f, .62f}, false);
  else if (plan.evening && !plan.name.empty()) {
    const std::vector<std::string> lines = broken_in(plan.name, plan.upright && spelled(plan.name).size() > 4 ? 2 : 1);
    int wide = 0;
    for (const std::string &l : lines) wide = std::max(wide, along(l));
    const int tall = int(lines.size()) * (Tall + above(plan.name));
    greeting(*c, tall, wide, lettered(plan.name, tall, wide));
  } else if (plan.evening) plan.asks ? question(*c, plan.command, plan.upright) : evening(*c);
  for (const Set &s : plan.sets) {
    if (s.device == Loop) c->fill(s.line); else if (s.device == Word) write(*c, s.text); else if (s.device == Run) c->runs(s.text); else if (s.device == Answer) c->answer(int(c->typed.size()) - 1, Tall, along(std::string(atoi(s.text.c_str()), '0'))); else if (s.device == Line) c->draw(s.line); else c->device(s.device, night);
    if (ends) ends->push_back({c->pieces.size(), c->pen});
  }
  return c;
}

// How a chain has ended, in words: a stone that was touched but found something to lean on does not lie.
inline std::string counted(int lie, int stones) {
  return lie == stones ? "All " + std::to_string(stones) + " lie" : std::to_string(lie) + " lie, " + std::to_string(stones - lie) + (stones - lie == 1 ? " leans" : " lean");
}

// The chain without a picture, as fast as it can be reckoned.
struct Touched { float when; size_t piece; V3 at; };
struct Verdict { std::vector<Touched> order; int fell = 0, lie = 0, stones = 0, set = -1; float lasts = 0; double took = 0; V3 where; bool whole = false; std::vector<End> ends; };   // SET: of the plan, where it stops
inline Verdict tried(const Plan &plan, const std::atomic<bool> &over, std::atomic<float> *at = nullptr) {
  const double from = now();
  Verdict v;
  auto c = made(plan, &v.ends);
  c->patient = &over;
  if (c->first >= 0) c->push(c->first);
  // Until nothing has happened for a while, as the picture's chain ends: a pendulum may swing on for minutes.
  Front front;
  for (int n = 0; c->time < 600 && (front.quiet < 1.5 || c->waits()) && !over; n++) {
    c->step(), c->hushed(), c->touched.clear();
    if (n % 4 == 0) front.follow(*c, float(4 * Step));
    if (at) *at = float(c->time);
  }
  for (size_t i = 0; i < c->pieces.size(); i++) if (c->counts(i)) v.stones++, v.fell += c->pieces[i].woke, v.lie += c->pieces[i].fallen;
  v.whole = v.fell == v.stones && std::all_of(c->typed.begin(), c->typed.end(), [](const Typed &t) { return t.done; });
  for (size_t i = 0; i < c->pieces.size(); i++) if (const Piece &p = c->pieces[i]; p.when >= 0) v.order.push_back({p.when, i, p.at});
  std::stable_sort(v.order.begin(), v.order.end(), [](const Touched &a, const Touched &b) { return a.when < b.when; });
  if (c->last >= 0) {
    v.lasts = c->pieces[c->last].when, v.where = c->pieces[c->last].at;
    for (size_t i = 0; i < v.ends.size() && v.set < 0; i++) if (size_t(c->last) < v.ends[i].pieces) v.set = int(i);
  }
  v.took = now() - from;
  return v;
}
