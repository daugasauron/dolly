// dominoes: thousands of stones in a room at evening. One is pushed; the rest is weight, touch, fire and time.
#include "card.h"
#include "evening.h"
#include "film.h"
#include "paint.h"
#include "plan.h"
#ifndef HOST
#include "sound.h"
#include <dolly/display.h>
#include <dolly/download.h>
#include <dolly/input.h>
#include <dolly/touch.h>
#include <dolly/upload.h>
#include <sys/stat.h>
#endif
#include <unistd.h>

#include <cstdio>
#include <cstring>
#include <climits>
#include <memory>
#include <mutex>
#include <thread>
#include <tuple>

// ---- as the shaders have them
struct World {
  float clip[4][4], sun_clip[4][4], eye[4], right[4], up[4], back[4], sun[4], sunlight[4], sky[4], view[4], focus[4], room[4], flames[12][4], spot[4];
};
struct Shown { float at[3]; uint32_t form; float q[4], half[3]; uint32_t of, colour, back, seed; float glow; };
constexpr size_t Room = 40000;                             // so many pieces the card has room for
constexpr int Flames = 12;
constexpr const char *Commands[] = {"date +%H:%M", "echo hello", "ls / | wc -l", "[ $(date +%H) -lt 18 ]", "cat nothing"};   // for whoever has no keyboard at hand
constexpr int Across = 36, Down = 10, Screens = 8;         // a screen's letters
constexpr size_t LetterBytes = 96 * 32 * 64, SheetBytes = LetterBytes + Screens * Across * Down * 4;

// The same chain in a room of its own, as fast as it can be reckoned.
struct Trial : Verdict {
  std::thread thread;
  std::atomic<int> state{0};                               // 1 at work, 2 done
  std::atomic<bool> over{false};
  std::atomic<float> at{0};                                // so far of the chain
  size_t sets = 0;
  bool evening = false;
  void begin(const Plan &plan) {
    if (state == 1) return;
    if (thread.joinable()) thread.join();
    state = 1, at = 0, sets = plan.sets.size(), evening = plan.evening;
    thread = std::thread([this, plan] { static_cast<Verdict &>(*this) = tried(plan, over, &at), state = 2; });
  }
  // The chain it tries is gone from the floor.
  void forget(const Plan &plan) {
    if (state != 1 || (sets == plan.sets.size() && evening == plan.evening)) return;
    over = true, thread.join(), over = false, state = 0;
  }
  ~Trial() { over = true; if (thread.joinable()) thread.join(); }
};

enum { Push = 1, Draw, Empty, Try, Film_, Undo, Fill, Write, Last, Give, Take, Command, Asks, Back, First, Name, Ready = 50, Shelf = 100 };

// What a slower card is spared, one step a time: the blur's samples, the shadows', then pixels. Where fewer
// of these don't make a picture quicker all of them come back: then it is not the card that is slow.
struct Ease {
  static constexpr int Steps = 5;
  int step = 0, pictures = 0;
  double took = 0, before = 0, first = 0, rests = 2;
  bool settled = false;
  bool fewer_blurs() const { return step >= 1; }
  bool fewer_shadows() const { return step >= 2; }
  float pixels() const { return step < 3 ? 1 : step == 3 ? 0.8f : step == 4 ? 0.66f : 0.55f; }
  bool told(double dt, double reckoned) {                  // whether something changed
    if (settled) return false;
    if (rests > 0) return rests -= dt, false;
    took += dt - reckoned, pictures++;
    if (took < 1 || pictures < 5) return false;
    const double each = took / pictures;
    took = 0, pictures = 0;
    if (!step) first = each;
    // Samples may bring little; fewer pixels must, or it is not the card that is slow.
    if (step == 3 && each > first * 0.88) return step = 2, settled = true;
    if (step > 3 && each > before * 0.93) return step--, settled = true;
    if (each < 0.0195 || step == Steps) return settled = step == Steps, false;
    return before = each, step++, rests = 0.5, true;
  }
};
class App {
 public:
  Card &card;
  Letters letters;
  World world{};
  Plan plan;
  std::string file = std::string(getenv("HOME") ? getenv("HOME") : "/tmp") + "/chain";   // where one's own chain is kept
  size_t keeps = 0;
  std::unique_ptr<Course> course;
  Front front;
  Film film;
  Trial trial;
  uint32_t width, height, wide = 0, high = 0;               // the page's, and the picture's
  float dense, scale = 1;
  bool small;
  float late = 0;                                          // the longest picture, forgotten in some seconds
  Ease ease;
  double clock = 0, owed = 0;
  bool runs = false, draws = false, fills = false, stale = true;

  App(Card &card, uint32_t w, uint32_t h, float dense) : card(card), width(w), height(h), dense(dense), small(dense >= 2) {
    worlds = card.buffer(sizeof world), pieces = card.buffer(Room * sizeof(Shown));
    smooth = card.sampler(), dummy = card.texture(4, 4, Hdr, Sampled | 2);
    shade_side = small ? 2048 : 4096;
    shade = card.texture(shade_side, shade_side, Depth, Target | Sampled);
    above = card.texture(small ? 2048 : 3072, small ? 1364 : 2048, Depth, Target | Sampled);
    for (int k = 0; k < 4; k++) heights[k] = card.texture((small ? 1024 : 1536) >> k, (small ? 682 : 1024) >> k, Half1, Target | Sampled);
    plain = card.layout("rr"), first_l = card.layout("rd"), less_l = card.layout("rts"), scene_l = card.layout("rrddtttttsr"), last_l = card.layout("rtttttt" "sr");
    const uint64_t maps = card.shader("world shapes maps"), scene = card.shader("world shapes room whole scene light things ground walls flame"), mirrored = card.shader("world shapes room mirrored light things");
    const uint64_t firsts = card.shader("world whole heights"), lesses = card.shader("world whole less"), last = card.shader("world whole room last");
    box_sun = card.pipeline(maps, {&plain, "box_sun", nullptr}), lathe_sun = card.pipeline(maps, {&plain, "lathe_sun", nullptr});
    box_above = card.pipeline(maps, {&plain, "box_above", nullptr});
    box_eye = card.pipeline(scene, {&scene_l, "box_eye", "box_light", Hdr, 5, 4}), lathe_eye = card.pipeline(scene, {&scene_l, "lathe_eye", "lathe_light", Hdr, 5, 4});
    floor_eye = card.pipeline(scene, {&scene_l, "floor_eye", "floor_light", Hdr, 5, 4}), wall_eye = card.pipeline(scene, {&scene_l, "whole", "wall_light", Hdr, 8, 4});
    box_mirror = card.pipeline(mirrored, {&scene_l, "box_eye", "box_light"});
    first_p = card.pipeline(firsts, {&first_l, "whole", "first", Half1, 0}), less_p = card.pipeline(lesses, {&less_l, "whole", "less", Half1, 0});
    down_p = card.pipeline(lesses, {&less_l, "whole", "less", Hdr, 0}), halved_p = card.pipeline(lesses, {&less_l, "whole", "halved", Hdr, 0});
#ifdef HOST
    show_p = card.pipeline(last, {&last_l, "whole", "show", Rgba8, 0});
#else
    show_p = card.pipeline(last, {&last_l, "whole", "show", Surface, 0});
#endif
    card.send();                                           // the shaders are made ready while the stones are set up
    // The first picture does not wait for what is hardly seen in it: flames, and the candles in the floor.
    comes_later = [this, &card, maps, scene, mirrored] {
      flame_eye = card.pipeline(scene, {&scene_l, "flame_eye", "flame_light", Hdr, 5, 4, true});
      lathe_above = card.pipeline(maps, {&plain, "lathe_above", nullptr}), lathe_mirror = card.pipeline(mirrored, {&scene_l, "lathe_eye", "lathe_light"});
    };
    maps_g = card.group(plain, {{worlds, sizeof world}, {pieces, Room * sizeof(Shown)}});
    first_g = card.group(first_l, {{worlds, sizeof world}, {above, 0}});
    for (int k = 1; k < 4; k++) heights_g[k] = card.group(less_l, {{worlds, sizeof world}, {heights[k - 1], 0}, {smooth, 0}});
    sheet = card.buffer(SheetBytes);
    { const std::vector<uint8_t> cells = letters.cells(); card.write(sheet, cells.data(), cells.size()); }
    mirror_g = scene_group(dummy);
    set_up(), sized();
  }
  void sized(uint32_t w, uint32_t h, float d) { if (w != width || h != height || d != dense) width = w, height = h, dense = d, ease = Ease{}, sized(); }
  bool tall() const { return height > width * 1.1f; }

  // ---- the chain
  void set_up() {
    plan.upright = tall();                                 // letters are broken in two lines there
    course = made(plan), course->touched.clear(), screens.clear(), known = 0, runs = false, owed = 0, dirty_all = true, stale = true, stopped = film.over = false;
    said.clear(), front = Front{}, front.at = course->first >= 0 ? course->pieces[course->first].at : V3{};
    if (!film.by_hand) overview();
    trial.state = trial.state == 1 ? 1 : 0;
  }
  // The hall as a whole; and from behind the first stone, with the light beyond, where it is to be touched.
  Eye from_afar() const { return {{-14, 1, 6}, -0.45f, 0.30f, tall() ? 74.f : 58.f}; }
  Eye at_first() const {                                   // higher on a phone on its side: the buttons take a third there
    const Piece &p = course->pieces[course->first];
    const V3 w = Course::way(p.yaw);
    return {p.at + w * (tall() ? 2.2f : 3.f) + V3{0, tall() ? -0.4f : dense >= 2 ? -1.1f : 0.5f, 0}, std::atan2(-w.x, -w.z) + 0.62f, 0.20f, tall() ? 15.f : 10.f};
  }
  static constexpr float Stays = 0.7f, Glides = 4;         // seconds
  float glides = 0;                                        // since the first picture; less than 0 when it is over
  float rests = 0;                                         // at the first stone
  void glide(float dt) {
    if (glides < 0) { rests += dt, film.eye.yaw = at_first().yaw + 0.12f * std::sin(rests * 0.2f); return; }
    glides += dt;
    const float t = std::clamp((glides - Stays) / Glides, 0.f, 1.f), k = t * t * t * (t * (6 * t - 15) + 10);
    const Eye a = from_afar(), b = at_first();
    film.eye = {a.aim + (b.aim - a.aim) * k, a.yaw + (b.yaw - a.yaw) * k, a.lift + (b.lift - a.lift) * k, a.away * std::pow(b.away / a.away, k)};
    if (t >= 1) glides = -1, rests = 0;
  }
  void overview() {
    if (plan.asks) { const V3 s = course->typed[0].screen; film.eye = {{tall() ? s.x : s.x - 5, 0.5f, s.z + 2}, -0.14f, 0.36f, tall() ? 34.f : 28.f}; }
    else if (plan.evening) film.eye = glides >= 0 ? from_afar() : at_first(), rests = 0;
    else film.eye = {{0, 0, 6}, 0.0f, 0.62f, tall() ? 66.f : 46.f};
  }
  void from_above() { if (!runs) film.eye = {plan.sets.empty() ? V3{0, 0, 2} : course->pen, 0, tall() ? 1.12f : 0.80f, tall() ? 62.f : 46.f}; }
  // What becomes of the commands, in words.
  size_t known = 0;
  void told_of() {
    if (known >= course->typed.size()) return;
    const Typed &t = course->typed[known];
    if (const int waited = t.program && !t.ended ? int(Typed::now() - t.began) : 0; waited >= 2) say("The chain waits for the command: " + std::to_string(waited) + " seconds. After " + std::to_string(int(Typed::Longest)) + " it is ended.");
    if (!t.done) return;
    known++;
    printf("dominoes: \"%s\" ended with status %d and said: %s\n", t.command.c_str(), t.status, t.says.substr(0, t.says.find('\n')).c_str()), fflush(stdout);
    const std::string how = t.status == 128 + 9 ? "It was ended" : "It ended with status " + std::to_string(t.status);
    say(t.status == 0 ? "It ended well: the field will show what it said." : plan.asks ? how + ": the other way falls." : how + ": the chain ends here."), said_until += 2;
  }
  void adds(int which) {                                   // one from the shelf
    if (runs && !stopped) return;
    if (plan.asks) { plan.command = typed, film.by_hand = false, set_up(); return; }
    const size_t from = course->pieces.size();
    if (plan.sets.empty()) plan.sets.push_back({Line, {{-24, 0, 6}, {-16, 0, 6}}}), course->draw(plan.sets.back().line);
    if (which == Word) write(*course, typed); else if (which == Run) course->runs(typed), course->answer(int(course->typed.size()) - 1, Tall, along("00000")); else course->device(which, night);
    if (course->fits(from, RoomX, RoomZ)) plan.sets.push_back({which, {}, typed}), which == Run ? plan.sets.push_back({Answer, {}, "5"}) : void(), sprung();
    else { const std::string name = which == Word || which == Run ? typed : Course::Shelf[which]; set_up(), say(name + ": there is no room for it here. Draw the line on to a free place."); }
    trial.state = trial.state == 1 ? 1 : 0;
  }
  // The loop that was drawn as a line becomes a field.
  void filled() {
    if (fills) {
      set_up();
      if (course->pieces.size() < 12) plan.sets.pop_back(), set_up(), say("Draw a loop, round and back to where it began.");
    }
    fills = false, sprung();
  }
  void go() {
    if (course->first < 0) { say("Draw a line on the floor first."); return; }
    if (runs) { set_up(); return; }
    glides = -1, draws = false, runs = true, film.by_hand = false, stale = true, before.course.reset();
    if (!plan.field) course->push(course->first);
    for (int i = 0; i < plan.field - 1; i++) course->push(course->first + i);   // a whole row at once
  }
  // One's own chain, to the page's download, and one from the page's upload. That waits for a person, so it has a thread.
  std::mutex taking;
  std::string taken, taken_said;
  bool waits_for_file = false;
  void gives() {
#ifndef HOST
    const char *home = getenv("HOME");
    if (chdir(home ? home : "/tmp") || !kept(plan, "my-dominoes.txt")) { say("It could not be written."); return; }
    say(dolly_download_file("my-dominoes.txt") ? "It is in ~/my-dominoes.txt." : "Press \"Save my-dominoes.txt\" at the bottom of the page. Whoever has it sets it up with \"Open one\"."), said_until += 10;
#endif
  }
  void takes() {
#ifndef HOST
    if (waits_for_file) return;
    waits_for_file = true;
    std::thread([this] {
      mkdir("/tmp/dominoes", 0777);
      char name[NAME_MAX + 1];
      const bool given = dolly_upload_file("/tmp/dominoes", name, sizeof name) >= 0;
      std::lock_guard<std::mutex> held(taking);
      taken = given ? std::string("/tmp/dominoes/") + name : "", taken_said = given ? "" : "No file was chosen.";
      waits_for_file = false;
    }).detach();
#endif
  }
  void take() {
    std::lock_guard<std::mutex> held(taking);
    if (!taken_said.empty()) say(taken_said), taken_said.clear();
    if (taken.empty()) return;
    try { opens(planned(taken)); } catch (const std::exception &e) { say(e.what()); }
    remove(taken.c_str()), taken.clear();
  }
  void opens(const Plan &other) {
    if (const auto c = made(other); c->pieces.size() > Room) throw std::runtime_error("more stones than there is room for");
    plan = other, keeps = 0, draws = true, film.by_hand = false, set_up(), from_above();
  }
  // What was on the floor before it was emptied, as it stood and fell then.
  struct Before { Plan plan; std::unique_ptr<Course> course; Front front; bool runs, draws, stopped, over; size_t known; } before{};
  bool still() const { return !runs || stopped; }          // nothing falls
  bool can_go_back() const { return before.course && !runs && (plan.evening || plan.sets.empty()); }
  void leave() {                                           // the evening untouched is there again by its own button
    if (runs || plan.asks || !plan.name.empty() || (!plan.evening && !plan.sets.empty())) before = {plan, std::move(course), front, runs, draws, stopped, film.over, known};
    plan = Plan{!plan.evening, {}}, draws = !plan.evening, keeps = 0, film.by_hand = false, set_up(), from_above();
  }
  void go_back() {
    Before b = std::move(before);
    plan = b.plan, film.by_hand = false, set_up();
    course = std::move(b.course), front = b.front, runs = b.runs, draws = b.draws, stopped = b.stopped, film.over = b.over, known = b.known, keeps = plan.sets.size();
  }
  void press(int what) {
    stale = true, refused.clear();
    if (what != Push && what != Try) glides = -1;
    if (what == Push) go();
    if (what == Draw) { draws = !draws; if (draws) film.by_hand = false, from_above(); if (draws && runs) film.by_hand = true, film.eye = {front.at, film.eye.yaw, 0.85f, tall() ? 34.f : 22.f}; }
    if (what == Empty) leave();
    if (what == Back && can_go_back()) go_back();
    if (what == Try) trial.begin(plan), told = false;
    if (what == Film_) film.by_hand = false;
    if (what == Undo && !plan.sets.empty()) plan.sets.pop_back(), set_up();
    if (what == Last) try { opens(planned(file)); } catch (const std::exception &e) { say(e.what()); }
    if (what == Give) gives();
    if (what == Take) takes();
    if (what == Fill) fills = !fills;
    if (what == Write || what == Command || what == Name) {
      const int wrote = writes;
      const std::string text = typed.substr(0, typed.find_last_not_of(' ') + 1);
      writes = writes ? 0 : what == Write ? Word : what == Command ? Run : Name_, typed.clear();
      if (wrote == Name_ && !text.empty()) before.course.reset(), plan = Plan{true, {}, 0, false, plan.command, text}, draws = false, film.by_hand = false, set_up(), go();
      else if (wrote && !text.empty()) typed = text, adds(wrote), typed.clear();
    }
    if (what >= Ready && what < Shelf) typed = Commands[what - Ready];
    if (what == Asks || what == First) before.course.reset(), plan = Plan{true, {}, 0, what == Asks, plan.command}, draws = false, film.by_hand = false, set_up();
    if (what >= Panel::Key) types(what == Panel::Key + '<' ? U'\b' : char32_t(what - Panel::Key)); else if (what >= Shelf) adds(what - Shelf);
  }
  static constexpr int Name_ = -6, Longest = 12;           // a name's letters
  int writes = 0;                                          // Word, Run or Name_, while one types it
  std::string refused;                                     // why the letter just typed is not there
  std::string typed;
  // What the stones can't show is said at once: the screen has the plain letters, a field those of the type.
  void types(char32_t k) {
    std::u32string all = spelled(typed);
    const size_t most = writes == Word ? 9 : writes == Run ? 26 : Longest;
    refused.clear(), stale = true;
    if (k == '\b') { if (!all.empty()) all.pop_back(); }
    else if (writes == Run ? k < ' ' || k > '~' : !letters.has(k)) refused = letters.has(k) ? "The screen has no " + written({k}) + ": only plain letters, digits and signs." : "The stones have no such letter.";
    else if (all.size() >= most) refused = std::to_string(most) + " letters at most.";
    else if (k != ' ' || (writes != Word && !all.empty())) all += k;
    typed = written(all);
  }
  void key(const std::string &name) {
    if (writes) {
      if (name == "Enter") press(Write);
      else if (name == "Escape") writes = 0, refused.clear(), stale = true;
      else if (name == "Backspace") types('\b');
      else if (name == " " || name == "Space") types(' ');
      else if (const std::u32string one = spelled(name); one.size() == 1 && one[0] > ' ') types(one[0]);
      return;
    }
    if (name == "w" && draws && !runs) { press(Write); return; }
    if (name == "c" && (draws || plan.asks) && still()) { press(Command); return; }
    if (name == "n" && plan.evening && still()) { press(Name); return; }
    if (name == "p" && plan.evening && still()) { press(plan.asks ? First : Asks); return; }
    if (plan.evening && glides >= 0 && !runs && spelled(name).size() == 1 && !strchr("detf", name[0])) { go(); return; }
    if (draws && !runs && name.size() == 1 && name[0] >= '1' && name[0] <= '8') press(Shelf + name[0] - '1');
    if (name == "Enter" || name == " " || name == "Space") press(Push);
    if (name == "d") press(Draw);
    if (name == "l" && draws && !runs) press(Fill);
    if (name == "e") press(Empty);
    if (name == "t") press(Try);
    if (name == "f") press(Film_);
    if (name == "z") press(can_go_back() ? Back : Undo);
    if (name == "s" && !plan.evening && !plan.sets.empty()) press(Give);
    if (name == "o" && !plan.evening && plan.sets.empty()) press(Take);
  }

  // ---- the hand
  enum { Nothing, Turns, Lines, Button_ } holds = Nothing;
  int held = 0;                                            // the button under the finger: it acts when the finger lifts from it
  int fingers = 0, ids[2] = {-1, -1};
  float spots[2][2] = {}, last[2] = {}, moved = 0;
  std::vector<V3> line;                                    // as the finger went
  V3 ray(float x, float y) const {
    const float a = (2 * x / width - 1) * world.right[3], b = (1 - 2 * y / height) * world.up[3];
    V3 d{world.right[0] * a + world.up[0] * b - world.back[0], world.right[1] * a + world.up[1] * b - world.back[1], world.right[2] * a + world.up[2] * b - world.back[2]};
    return d * (1 / length(d));
  }
  bool on_floor(float x, float y, V3 &at) const {
    const V3 d = ray(x, y);
    if (d.y > -0.02f) return false;
    at = V3{world.eye[0], 0, world.eye[2]} + V3{d.x, 0, d.z} * (-world.eye[1] / d.y);
    return std::fabs(at.x) < RoomX - 1 && std::fabs(at.z) < RoomZ - 1;
  }
  int under(float x, float y, float slack) const {         // the stone there, or a little beside it
    const V3 o{world.eye[0], world.eye[1], world.eye[2]}, d = ray(x, y);
    int best = -1;
    float nearest = 1e9f;
    for (size_t i = 0; i < course->pieces.size(); i++) {
      const Piece &p = course->pieces[i];
      if (!p.stone || p.fallen) continue;
      const float t = dot(p.at - o, d);
      const V3 by = o + d * t - p.at;
      if (t > 0 && t < nearest && std::fabs(by.y) < p.half.y + slack && std::hypot(by.x, by.z) < p.half.z + slack) best = int(i), nearest = t;
    }
    return best;
  }
  int button_at(float x, float y) const {
    for (const Button &b : buttons) if (const float down = y - (height - strip); x >= b.x && x < b.x + b.width && down >= b.y && down < b.y + b.height) return b.what;
    return 0;
  }
  void down(int id, float x, float y) {
    if (holds == Button_) up(ids[0]);                      // two thumbs typing: the first key is done
    if (fingers >= 2) return;
    ids[fingers] = id, spots[fingers][0] = x, spots[fingers][1] = y, fingers++;
    if (fingers == 2) { holds = Turns, moved = 1e6f; if (line.size()) line.clear(); return; }
    last[0] = x, last[1] = y, moved = 0;
    if ((held = button_at(x, y))) { holds = Button_; return; }
    holds = Turns;
    V3 at;
    if (draws && (!runs || stopped) && on_floor(x, y, at)) holds = Lines, line = {at}, course->begin_line(at);
  }
  void move(int id, float x, float y) {
    const int which = fingers > 0 && ids[0] == id ? 0 : fingers > 1 && ids[1] == id ? 1 : -1;
    if (which < 0) return;
    const float apart = std::hypot(spots[0][0] - spots[1][0], spots[0][1] - spots[1][1]);
    const float dx = x - spots[which][0], dy = y - spots[which][1];
    spots[which][0] = x, spots[which][1] = y, moved += std::hypot(dx, dy);
    if (holds == Lines) { V3 at; if (on_floor(x, y, at) && length(at - line.back()) > 0.05f) line.push_back(at), set_down(at), sprung(); return; }
    if (holds != Turns || moved < 8 * dense) return;
    if (!film.by_hand) film.by_hand = true, glides = -1, stale = true;
    if (fingers == 2) zoom(apart / std::max(10.f, std::hypot(spots[0][0] - spots[1][0], spots[0][1] - spots[1][1])));
    const float share = fingers == 2 ? 0.5f : 1;
    film.eye.yaw += dx / height * 3.0f * share, film.eye.lift = std::clamp(film.eye.lift + dy / height * 2.0f * share, 0.06f, 1.45f);
  }
  void set_down(V3 at) {                                   // each stone with a small sound
    const size_t before = course->pieces.size();
    course->draw_to(at);
#ifndef HOST
    for (size_t i = before; i < course->pieces.size() && i < before + 6; i++) course->knocks.push_back({course->pieces[i].at, 9, int(i), 0, float(course->time + 0.03 * (i - before))});
    sound(*course, course->time, 0);
#else
    (void)before;
#endif
  }
  void up(int id) {
    if (fingers == 0 || (ids[0] != id && !(fingers > 1 && ids[1] == id))) return;
    if (holds == Lines && line.size()) {
      if (course->end_line() > 0) plan.sets.push_back({fills ? Loop : Line, line}), filled(), trial.state = trial.state == 1 ? 1 : 0; else if (moved >= 8 * dense) say("Draw a line: stones stand along it.");
      line.clear(), stale = true;
    }
    if (holds == Button_) { if (button_at(spots[0][0], spots[0][1]) == held) press(held); }
    else if (moved < 8 * dense) {
      const int i = under(last[0], last[1], tall() ? 1.0f : 0.6f);
      if (!runs && plan.evening && (glides >= 0 || (i >= course->first && i < course->first + 8))) go();   // the first ones stand close: any of them is meant
      else if (i >= 0) { film.by_hand = false, course->push(i), runs = true, draws = stopped = film.over = false, stale = true; }
    }
    fingers = 0, holds = Nothing;
  }
  void zoom(float by) { film.eye.away = std::clamp(film.eye.away * by, 4.f, 95.f); if (!film.by_hand) film.by_hand = true, glides = -1, stale = true; }

  // ---- a picture
  int frames = 0, steps = 0;
  double stepping = 0;                                     // seconds of all steps since the last line of the log
  int stepped = 0;
  double reckoned = 0;                                     // seconds of the last picture's steps
  bool died = false, stopped = false, told = true;
  std::string said;
  double said_until = 0, tells = 0;
  void say(const std::string &text) { said = text, said_until = now() + 6, stale = true; }
  void frame(double dt) {
    if (++frames == 2) comes_later();
    clock += dt, take();
    if (!plan.evening && !plan.field && holds != Lines && keeps != plan.sets.size()) keeps = plan.sets.size(), kept(plan, file);
    if (runs) {
      const double begun = now();
      owed = std::min(owed + dt, 0.12), steps = 0;
      const double from = course->time;
      // Steps that cost more than their time are not caught up with: one more than a picture's, then the chain is slower.
      const double a_step = stepped ? stepping / stepped : 0, due = owed / Step;
      if (due > 5 && a_step * due > 0.010) owed = 5 * Step;
      while (owed >= Step) {
        course->step(), owed -= Step, steps++;
        if (now() - begun > 0.022) { owed = 0; break; }    // more than there is time for: then it is slower
      }
      reckoned = now() - begun, stepping += reckoned, stepped += steps;
#ifndef HOST
      sound(*course, from, dt), late = std::max(float(dt), late * std::exp(-float(dt) / 4)), voice_late(late);
#else
      (void)from, course->hushed();
#endif
      front.follow(*course, float(dt));
      if (!stopped && front.quiet > 1.2 && !course->waits()) {
        stopped = true, stale = true;
        int left = 0, lie = 0;
        int stones = 0;
        for (size_t i = 0; i < course->pieces.size(); i++) if (course->counts(i)) stones++, left += !course->pieces[i].woke, lie += course->pieces[i].fallen;
        char text[240];
        film.over = left == 0;
        V3 low = front.at, high = front.at;
        for (size_t i = 0; i < course->pieces.size(); i++) if (const Piece &p = course->pieces[i]; course->counts(i)) low = {std::min(low.x, p.at.x), 0, std::min(low.z, p.at.z)}, high = {std::max(high.x, p.at.x), 0, std::max(high.z, p.at.z)};
        film.middle = (low + high) * 0.5f, film.far = std::clamp((tall() ? 0.95f : 0.62f) * std::hypot(high.x - low.x, high.z - low.z), 16.f, tall() ? 105.f : 80.f);
        film.survey();
        if (plan.asks && course->typed[0].done) { const Course::Sign &s = course->typed[0].status ? course->signs.back() : course->signs[course->shows[0].sign]; film.read(s, std::min(105.f, s.large * (tall() ? 2.1f : small ? 1.2f : 1.05f))); }
        if (!plan.name.empty()) { const Course::Sign &s = course->signs[0]; film.read(s, std::min(105.f, s.large * (tall() ? 2.1f : 1.05f))); }
        if (!plan.evening && course->signs.size() && std::hypot(high.x - low.x, high.z - low.z) < 3 * course->signs.back().large) film.read(course->signs.back(), std::min(105.f, course->signs.back().large * (tall() ? 2.1f : 1.05f)));
        if (left == 0) snprintf(text, sizeof text, "%s. It took %.0f seconds.", counted(lie, stones).c_str(), course->last >= 0 ? course->pieces[course->last].when : 0);
        else snprintf(text, sizeof text, "It died here, %d still stand. Touch one, or draw over the gap.", left);
        if (left == 0 && plan.asks) goes_on(text, sizeof text);
        printf("dominoes: %s\n", text), fflush(stdout);
        say(text), said_until += 60, died = left > 0;
      }
      told_of();
      film.see(*course, front, float(dt), tall());
    } else if (!film.by_hand && draws) {                   // the end of the line stays before one's eyes
      if (holds != Lines && !plan.sets.empty()) film.eye.aim = film.eye.aim + (V3{course->pen.x, 0, course->pen.z} - film.eye.aim) * (1 - std::exp(-float(dt) * 2.5f));
    } else if (!film.by_hand && plan.evening && !plan.asks) glide(float(dt));
    else if (!film.by_hand) film.eye.yaw += 0.018f * float(dt);
    if (trial.state == 1) { trial.forget(plan); if (trial.state == 0) said.clear(), stale = true; }
    if (trial.state == 2 && !told) {
      told = true;
      char text[200];
      if (trial.whole) snprintf(text, sizeof text, "It runs to its end: %d stones, %.0f seconds. Reckoned in %.1f.", trial.stones, trial.lasts, trial.took);
      else snprintf(text, sizeof text, "It stops at the ring: %d of %d fall. Reckoned in %.1f seconds.", trial.fell, trial.stones, trial.took);
      say(text), said_until += 20;
      world.spot[0] = trial.where.x, world.spot[1] = trial.where.z, world.spot[2] = 1.3f, world.spot[3] = trial.whole ? 0 : 1.6f;
    }
    if (trial.state == 1 && now() > tells) {
      char text[120];
      snprintf(text, sizeof text, "Trying it beside the picture: %.0f seconds of the chain have passed.", trial.at.load());
      say(text), tells = now() + 0.5;
    }
    if (trial.state != 2) world.spot[3] = 0;
    if (!runs && course->first >= 0 && world.spot[3] == 0) { const V3 p = course->pieces[course->first].at; world.spot[0] = p.x, world.spot[1] = p.z, world.spot[2] = 0.9f + 0.25f * float(std::sin(clock * 3)), world.spot[3] = 0.9f; }
    if (const float was = ease.pixels(); ease.told(dt, reckoned)) { printf("dominoes: step %d of what a slower card is spared%s\n", ease.step, ease.settled ? ", kept" : ""), fflush(stdout); if (ease.pixels() != was) sized(); }
    camera(), light(), upload(), screened();
#ifndef HOST
    const float ear[3] = {world.eye[0] * Metre, world.eye[1] * Metre, world.eye[2] * Metre};
    struck_ear(ear, world.right);
#endif
    if (now() > said_until && !said.empty()) said.clear(), stale = true;
    if (stale) words();
    picture();
  }
  std::vector<Button> buttons;
  Canvas canvas;
  uint32_t strip = 0;

  // ---- what the card holds
  uint64_t shown = 0;                                      // the page's picture, on the host
 private:
  bool dirty_all = true;
  size_t count = 0;
  std::vector<int> lathes;
  uint64_t worlds, pieces, smooth, dummy, shade, above, heights[4], sheet, ink = 0;
  uint32_t shade_side;
  uint64_t full = 0, four = 0, depth4 = 0, mirror = 0, depth_mirror = 0, downs[5] = {};
  Layout plain, first_l, less_l, scene_l, last_l;
  std::function<void()> comes_later;
  uint64_t box_sun, lathe_sun, box_above, lathe_above = 0, box_eye, lathe_eye, floor_eye, wall_eye, flame_eye = 0, box_mirror, lathe_mirror = 0, first_p, less_p, down_p, halved_p, show_p;
  uint64_t maps_g, first_g, heights_g[4] = {}, mirror_g, scene_g = 0, downs_g[5] = {}, last_g = 0;
  uint64_t scene_group(uint64_t mirrored) {
    return card.group(scene_l, {{worlds, sizeof world}, {pieces, Room * sizeof(Shown)}, {shade, 0}, {above, 0}, {heights[0], 0}, {heights[1], 0}, {heights[2], 0}, {heights[3], 0}, {mirrored, 0}, {smooth, 0}, {sheet, SheetBytes}});
  }
  void sprung() { dirty_all = true, stale = true; }
  static void four_of(float *to, V3 v, float w) { to[0] = v.x, to[1] = v.y, to[2] = v.z, to[3] = w; }

  void camera() {
    const Eye &e = film.eye;
    const V3 b{std::sin(e.yaw) * std::cos(e.lift), std::sin(e.lift), std::cos(e.yaw) * std::cos(e.lift)};
    V3 o = e.aim + b * e.away;
    o.x = std::clamp(o.x, -RoomX + 1.5f, RoomX - 1.5f), o.z = std::clamp(o.z, -RoomZ + 1.5f, RoomZ - 1.5f), o.y = std::clamp(o.y, 0.6f, RoomY - 2);
    const V3 away = o - e.aim, back = away * (1 / std::max(0.1f, length(away)));
    const V3 right{back.z / std::hypot(back.x, back.z), 0, -back.x / std::hypot(back.x, back.z)}, up{back.y * right.z, back.z * right.x - back.x * right.z, -back.y * right.x};
    float h = std::tan(0.36f), w = h * width / height;
    if (tall()) w = std::tan(0.30f), h = w * height / width;
    film.half = h;
    const float n = 0.1f;
    const float clip[4][4] = {{right.x / w, up.x / h, 0, -back.x}, {right.y / w, up.y / h, 0, -back.y}, {right.z / w, up.z / h, 0, -back.z}, {-dot(right, o) / w, -dot(up, o) / h, n, dot(back, o)}};
    memcpy(world.clip, clip, sizeof clip);
    four_of(world.eye, o, float(std::fmod(clock, 1000.0))), four_of(world.right, right, w), four_of(world.up, up, h), four_of(world.back, back, world.back[3]);
    world.focus[0] = length(away), world.focus[1] = small ? 0.011f : 0.013f, world.focus[2] = (small ? 14 : 28) / (ease.fewer_blurs() ? 2 : 1), world.back[3] = ease.fewer_shadows();
  }
  float reach = 0;                                         // of the shadows' map: what the eye is near, in few sizes, by whole texels
  V3 shadowed() {
    const float want = film.eye.away * 1.5f + 14;
    if (want > reach || want < reach * 0.55f) reach = want < 34 ? 40 : want < 52 ? 62 : want < 76 ? 86 : 115;
    const float grid = 8;
    if (reach > 100) return {0, 3, 0};
    return {std::round(film.eye.aim.x / grid) * grid, 3, std::round(film.eye.aim.z / grid) * grid};
  }
  void light() {
    const Typed *asked = plan.asks ? &course->typed[0] : nullptr;   // where that ends badly night falls, else it stays day; a name stays in the evening sun
    const float t = std::clamp(!asked ? std::min(float(course->time), plan.name.empty() ? 62.f : 27.f) / 62 : asked->done && asked->status ? float(course->time - asked->ended) / 13 : 0.1f, 0.1f * plan.asks, 1.f), own = course->candles.empty() ? 0 : std::clamp(float(course->time) / 14, 0.f, 1.f), dusk = plan.evening ? t * t * (3 - 2 * t) : 0.15f + 0.75f * own * own * (3 - 2 * own);
    const float lift = 0.40f - 0.27f * dusk, turn = -0.42f - 0.25f * dusk;
    V3 s{std::sin(turn), std::tan(lift), -std::cos(turn)};
    s = s * (1 / length(s));
    four_of(world.sun, s, float(shade_side));
    const float gone = std::clamp((dusk - 0.72f) / 0.26f, 0.f, 1.f), bright = 6.2f * (1 - gone) * (1 - 0.35f * dusk);
    world.sunlight[0] = bright, world.sunlight[1] = bright * (0.66f - 0.24f * dusk), world.sunlight[2] = bright * (0.36f - 0.24f * dusk), world.sunlight[3] = dusk;
    const float sky = 1 - 0.60f * dusk;
    world.sky[0] = (0.62f + 0.10f * dusk) * sky, world.sky[1] = 0.70f * sky, world.sky[2] = (0.92f + 0.25f * dusk) * sky, world.sky[3] = 0.95f + 1.25f * dusk;
    const V3 x{s.z / std::hypot(s.x, s.z), 0, -s.x / std::hypot(s.x, s.z)}, y{s.y * x.z, s.z * x.x - s.x * x.z, -s.y * x.x}, middle = shadowed();
    const float k = 1 / reach;
    const float to[4][4] = {{x.x * k, y.x * k, s.x * k / 2, 0}, {x.y * k, y.y * k, s.y * k / 2, 0}, {x.z * k, y.z * k, s.z * k / 2, 0}, {-dot(x, middle) * k, -dot(y, middle) * k, 0.5f - dot(s, middle) * k / 2, 1}};
    memcpy(world.sun_clip, to, sizeof to);
    int n = 0;
    std::fill(&world.flames[0][0], &world.flames[0][0] + 4 * Flames, 0.f);
    const auto flicker = [&](int i) { return 1 + 0.10f * float(std::sin(clock * 9 + i * 2) * std::sin(clock * 5.3 + i)); };
    for (const Candle &c : course->candles) if (c.burns && n < Flames) four_of(world.flames[n], c.wick + V3{0, 0.25f, 0}, 16 * flicker(n) * std::min(1.f, float(course->time - c.since) / 0.7f)), n++;
    for (const Match &m : course->matches) if (const Piece &p = course->pieces[m.piece]; n < Flames && p.woke && course->time - p.when < 4) four_of(world.flames[n], course->tip(m), 4 * flicker(n) * std::min(1.f, float(4 - course->time + p.when))), n++;
    world.room[0] = RoomX, world.room[1] = RoomZ, world.room[2] = RoomY, world.room[3] = float(width);
  }
  static uint32_t packed(const float *c) {
    uint32_t v = 0;
    for (int k = 0; k < 3; k++) v |= uint32_t(std::sqrt(std::clamp(c[k], 0.f, 1.f)) * 255 + 0.5f) << (8 * k);
    return v;
  }
  static uint32_t marked(uint32_t mark) { return mark == 1 ? 96 : mark > 32 && mark < 127 ? mark - 31 : 0; }   // the letter's place and one: 0 is none
  // What the screens say: what has been typed so far, then what the program does.
  std::vector<std::string> screens;
  void screened() {
    screens.resize(course->typed.size());
    for (size_t i = 0; i < std::min<size_t>(screens.size(), Screens); i++) {
      const Typed &t = course->typed[i];
      std::string text = "\1$ ";
      for (const int k : t.keys) if (course->pieces[k].fallen) text += char(course->pieces[k].mark);
      if (t.program || t.done) text += "\n\2" + (t.done ? t.says : t.program->says());
      if (t.program && !t.ended) {                         // seen to be at work
        if (const int waited = int(Typed::now() - t.began); waited >= 1) text += (text.back() == '\n' || text.back() == 2 ? "\1" : "\n\1") + std::string("running, ") + std::to_string(waited) + " s " + "|/-\\"[int(Typed::now() * 5) % 4];
      }
      if (t.done && text.back() != '\n') text += '\n';
      if (t.done) text += t.status ? "\1status " + std::to_string(t.status) : "\1$ ";
      if (!t.program || (t.done && !t.status)) text += '_';
      if (text == screens[i]) continue;
      screens[i] = text;
      std::vector<uint32_t> cells(Across * Down);
      uint32_t bright = 0;
      int x = 0, y = 0;
      for (const char c : text) {
        if (c == 1 || c == 2) { bright = c == 1 ? 128 : 0; continue; }
        if (c == '\n' || x == Across) x = 0, y++;
        if (y == Down) std::move(cells.begin() + Across, cells.end(), cells.begin()), std::fill(cells.end() - Across, cells.end(), 0), y--;
        if (c > 32 && c < 127) cells[y * Across + x] = bright | uint32_t(c - 32);
        if (c != '\n') x++;
      }
      card.write(sheet, cells.data(), cells.size() * 4, LetterBytes + i * cells.size() * 4);
    }
  }
  Shown shows(size_t i) const {
    const Piece &p = course->pieces[i];
    Shown s{{p.at.x, p.at.y, p.at.z}, p.form, {p.q[0], p.q[1], p.q[2], p.q[3]}, {p.half.x, p.half.y, p.half.z}, p.look.of, packed(p.look.colour), packed(p.look.back), p.look.of == Screen ? p.mark : p.look.of == Key ? marked(p.mark) : uint32_t(i * 7919), 0};
    if (i == 0) s.form = 9;                                // the floor is drawn by itself
    if (p.form == Candlestick) for (const Candle &c : course->candles) if (c.burns && length(c.wick - p.at) < p.half.y + 0.5f) s.glow = 1.6f;
    return s;
  }
  void upload() {
    std::vector<Shown> some;
    const size_t n = std::min(course->pieces.size(), Room - 16);
    if (dirty_all) {
      for (size_t i = 0; i < n; i++) some.push_back(shows(i));
      card.write(pieces, some.data(), some.size() * sizeof(Shown)), lathes.clear(), dirty_all = false;
      for (size_t i = 0; i < n; i++) if (course->pieces[i].form != Box) lathes.push_back(int(i));
    } else {
      std::vector<int> &t = course->touched;
      for (const int i : lathes) t.push_back(i);
      std::sort(t.begin(), t.end()), t.erase(std::unique(t.begin(), t.end()), t.end());
      for (size_t a = 0; a < t.size();) {                  // neighbours together
        size_t b = a;
        while (b + 1 < t.size() && t[b + 1] - t[b] < 12) b++;
        some.clear();
        for (int i = t[a]; i <= t[b] && size_t(i) < n; i++) some.push_back(shows(i));
        card.write(pieces, some.data(), some.size() * sizeof(Shown), t[a] * sizeof(Shown)), a = b + 1;
      }
    }
    course->touched.clear();
    some.clear();                                          // threads, as thin sticks
    const auto thread = [&](V3 a, V3 b, float thick) {
      const V3 d = b - a;
      const float l = length(d), yaw = std::atan2(-d.z, d.x) / 2, pitch = std::asin(std::clamp(d.y / std::max(l, 1e-4f), -1.f, 1.f)) / 2;
      const V3 m = (a + b) * 0.5f;
      constexpr float Dark_[] = {.03f, .028f, .025f};
      if (l > 0.01f) some.push_back({{m.x, m.y, m.z}, 0, {std::sin(yaw) * std::sin(pitch), std::sin(yaw) * std::cos(pitch), std::cos(yaw) * std::sin(pitch), std::cos(yaw) * std::cos(pitch)}, {l / 2, thick, thick}, Dark, packed(Dark_), packed(Dark_), 0, 0});
    };
    for (const auto &h : course->hangs) thread(h.from, course->pieces[h.piece].at, 0.035f);
    for (const Thread &t : course->threads) if (t.whole) thread(t.tied, t.from, 0.018f), thread(t.from, course->pieces[t.weight].at, 0.018f);
    for (const Bell &b : course->bells) thread(b.hung, course->pieces[b.piece].at, 0.05f);
    card.write(pieces, some.data(), some.size() * sizeof(Shown), n * sizeof(Shown)), count = n + some.size();
  }
  void things(uint64_t boxes, uint64_t lathe, uint64_t group) {
    card.draw(boxes, group, 36, uint32_t(count));
    for (const int i : lathes) card.draw(lathe, group, 40 * 28 * 6, 1, uint32_t(i));
  }
  void picture() {
    world.view[0] = float(wide), world.view[1] = float(high), world.view[2] = float(height - strip), world.view[3] = float(strip);
    card.write(worlds, &world, sizeof world);
    card.begin(shade, 0), things(box_sun, lathe_sun, maps_g), card.end();
    card.begin(above, 0), things(box_above, lathe_above, maps_g), card.end();
    for (int k = 0; k < 4; k++) card.begin(0, heights[k]), card.draw(k ? less_p : first_p, k ? heights_g[k] : first_g, 3), card.end();
    // The mirrored picture has the clip of the seen one: its corners are turned over on their way.
    card.begin(depth_mirror, mirror), things(box_mirror, lathe_mirror, mirror_g), card.end();
    card.begin(depth4, four, full), card.draw(wall_eye, scene_g, 3), things(box_eye, lathe_eye, scene_g), card.draw(floor_eye, scene_g, 6), card.draw(flame_eye, scene_g, 6, Flames), card.end();
    for (int k = 0; k < 5; k++) card.begin(0, downs[k]), card.draw(k ? down_p : halved_p, downs_g[k], 3), card.end();
    card.begin(0, shown, 0, !shown, width, height), card.draw(show_p, last_g, 3), card.end();
    card.submit(), card.send(frames % 3 == 0);
  }
  // Where the field has no room for all of an answer, that is said.
  void goes_on(char *text, size_t room) const {
    const Typed &t = course->typed[0];
    if (!t.done || t.status) return;
    const Shows &s = course->shows[0];
    const Laid l = laid(Course::first_line(t), s.tall, s.along);
    const size_t line = t.says.find('\n'), at = strlen(text);
    if (!l.whole) snprintf(text + at, room - at, " The answer goes on: the field has room for %d letters.", l.stands);
    else if (line != std::string::npos && t.says.find_first_not_of(" \n", line) != std::string::npos) snprintf(text + at, room - at, " The answer goes on: this is its first line.");
  }
  void words() {
    stale = false;
    const bool up = tall();
    const float one = up ? std::min(dense, width / 420.f) : small ? dense : std::max(0.75f, std::min({std::max(dense, 1.f), width / 1200.f, height / 640.f}));
    const auto px = [&](float p) { return int(p * one + 0.5f); };
    const int size = px(up ? 19 : small ? 17 : 21), high_ = px(up ? 50 : small ? 45 : 42), edge = px(up || small ? 14 : 26), gap = px(up || !small ? 8 : 6);
    const bool waits = !runs;
    std::vector<Act> acts = {{waits || course->first < 0 ? "Push the first" : "Set it up again", Push}, {draws ? "Done drawing" : "Draw a line", Draw}};
    if (can_go_back()) acts.push_back({"Bring it back", Back});
    if (!plan.evening && plan.sets.empty() && !access(file.c_str(), R_OK)) acts.push_back({"The last one", Last});
    if (!plan.evening && plan.sets.empty()) acts.push_back({"Open one", Take});
    if (!plan.evening && !draws && !plan.sets.empty()) acts.push_back({"Save it", Give});
    if (draws && !runs && !plan.sets.empty()) acts.push_back({"Undo", Undo});
    if (draws && !runs) acts.push_back({"Fill a loop", Fill}), acts.push_back({"A word", Write}), acts.push_back({"A command", Command});
    if (draws && !runs) for (int i = 0; i < 8; i++) acts.push_back({Course::Shelf[i], Shelf + i});
    if (course->first >= 0) acts.push_back({"Will it run?", Try});
    acts.push_back({plan.evening ? "Empty floor" : "The evening", Empty});
    if (film.by_hand && runs) acts.push_back({"Follow it", Film_});
    if (plan.evening && runs && stopped && film.over) acts = {{"Set it up again", Push}, {plan.name.empty() ? "Your name in stones" : "Another name", Name}};
    else if (plan.evening && !runs && !plan.name.empty()) acts.push_back({"Another name", Name});
    if (plan.asks && still()) acts.push_back({"Type another", Command});
    if (plan.evening && !plan.asks && still()) acts.push_back({"One that types", Asks});
    if (plan.evening && (plan.asks || !plan.name.empty()) && still()) acts.push_back({"The first chain", First});
    if (plan.evening && runs && stopped && film.over) acts.push_back({"Empty floor", Empty});
    if (writes) acts = {{typed.empty() ? "Leave it" : writes == Name_ ? "Let it fall" : "Set it up", Write}};
    if (writes == Run && typed.empty()) for (int i = 0; i < int(std::size(Commands)); i++) acts.push_back({Commands[i], Ready + i});
    std::string text = said;
    const Panel::Keys keys = writes == Run ? Panel::Commands : writes == Name_ ? Panel::Names : Panel::Capitals;
    if (writes) text = !refused.empty() ? refused : !typed.empty() ? typed + "_" : writes == Name_ ? "Type a name, 12 letters at most: it falls in a field of stones." : writes == Word ? "Type a word: the chain will run through its letters." : "Type a command: falling, the stones type it, and a field shows what it says.";
    if (draws && runs) text = "Close the gap with a line, then touch a stone that stands.";
    if (text.empty() && trial.state == 1) text = "Trying it, as fast as it can be reckoned ...";
    if (text.empty() && fills) text = "Draw a loop: it is filled with stones, and shows itself when they lie.";
    if (text.empty() && draws) text = course->first < 0 ? "Draw on the floor: stones stand along your line." : "Draw on from its end, or take something from the shelf.";
    if (text.empty() && !runs && plan.evening) text = plan.asks ? "These stones type a command. The shell runs it: how it ends decides the way." : std::to_string(course->stones) + " stones, a ball, a candle and a bell. Touch the first stone.";
    const Panel panel(width, height, dense);
    const bool keyed = writes && panel.hand();                        // letters to touch
    buttons.clear();
    // The rows from below.
    std::vector<std::vector<std::pair<Act, int>>> rows(1);
    int x = edge;
    for (const Act &a : acts) {
      const int w = letters.width(size, a.name) + px(up ? 24 : small ? 20 : 30);
      if (x + w > int(width) - edge && !rows.back().empty()) rows.emplace_back(), x = edge;
      rows.back().push_back({a, w}), x += w + gap;
    }
    const int lines = Panel::broken(letters, size, int(width) - 2 * edge - 2 * px(10), 3, text), said_high = text.empty() ? 0 : lines * size * 5 / 4 + px(16);
    strip = std::min<uint32_t>(height, said_high + int(rows.size()) * (high_ + gap) + px(up ? 18 : 16) + px(24) + (keyed ? panel.keys_high(keys) : 0));
    film.covers = float(strip - std::min(strip, uint32_t(px(24)))) / height * (up ? 0.45f : 1);   // upright there is height enough
    canvas.width = width, canvas.height = strip, canvas.pixels.assign(size_t(width) * strip, 0);
    for (uint32_t y = 0; y < strip; y++) { const float a = std::min(1.f, float(y) / (strip * 0.6f)); std::fill_n(canvas.pixels.begin() + y * width, width, uint32_t(a * a * 150) << 24 | 0x0a0c0e); }
    if (!text.empty()) {                                   // on a dark ground of its own, as the buttons have
      const int pad = px(10), wide_ = std::min(int(width) - 2 * edge, letters.width(size, text) + 2 * pad), top = px(8), foot = std::min(int(strip), top + lines * size * 5 / 4 + px(12));
      for (int y = top; y < foot; y++) std::fill_n(canvas.pixels.begin() + size_t(y) * width + edge, wide_, 0xd80a0c0eu);
      Panel::lines(canvas, letters, edge + pad, px(14), size, int(width) - 2 * edge - 2 * pad, lines, text, 0xffd7e3e8u);
    }
    int y = px(18) + said_high;
    for (const auto &row : rows) {
      x = edge;
      for (const auto &[a, w] : row) Panel::button(canvas, letters, x, y, w, high_, size, a.name, a.what, (a.what == Push && course->first >= 0 && !(runs && stopped && film.over && plan.evening)) || a.what == Name || (a.what == Write && writes) || (a.what == Draw && draws) || (a.what == Fill && fills), buttons), x += w + gap;
      y += high_ + gap;
    }
    if (keyed) panel.keys(canvas, letters, y, buttons, keys);
    card.write(ink, canvas.pixels.data(), canvas.pixels.size() * 4);
  }
  void sized() {
    const float most = (small ? 1.5e6f : 3.7e6f) * ease.pixels() * ease.pixels(), whole = float(width) * height * ease.pixels() * ease.pixels();
    scale = std::sqrt(std::min(most, whole) / (float(width) * height));
    wide = uint32_t(width * scale) & ~1u, high = uint32_t(height * scale) & ~1u;
    for (uint64_t *t : {&full, &four, &depth4, &mirror, &depth_mirror, &downs[0], &downs[1], &downs[2], &downs[3], &downs[4], &shown}) card.drop(*t);
    card.drop_group(scene_g), card.drop_group(last_g), card.drop_group(ink);
    for (uint64_t &g : downs_g) card.drop_group(g);
    full = card.texture(wide, high, Hdr, Target | Sampled), four = card.texture(wide, high, Hdr, Target, 4), depth4 = card.texture(wide, high, Depth, Target, 4);
    mirror = card.texture(wide / 2, high / 2, Hdr, Target | Sampled), depth_mirror = card.texture(wide / 2, high / 2, Depth, Target);
    for (int k = 0; k < 5; k++) downs[k] = card.texture(std::max(2u, wide >> (k + 1)), std::max(2u, high >> (k + 1)), Hdr, Target | Sampled);
    ink = card.buffer(4ull * width * height);
#ifdef HOST
    shown = card.texture(width, height, Rgba8, Target | CopyFrom);
#endif
    scene_g = scene_group(mirror);
    for (int k = 0; k < 5; k++) downs_g[k] = card.group(less_l, {{worlds, sizeof world}, {k ? downs[k - 1] : full, 0}, {smooth, 0}});
    last_g = card.group(last_l, {{worlds, sizeof world}, {full, 0}, {downs[0], 0}, {downs[1], 0}, {downs[2], 0}, {downs[3], 0}, {downs[4], 0}, {smooth, 0}, {ink, 4ull * width * height}});
    if (!film.by_hand && !runs) overview();
    stale = true;
  }
};

#ifndef HOST
static int trying(const Plan &plan, bool lists) {         // does it run? No picture. Or a list: when each thing was touched, and where it lies
  try {
    const Verdict v = tried(plan, false);
    if (lists) { for (const Touched &t : v.order) printf("%.4f %zu %.2f %.2f %.2f\n", t.when, t.piece, t.at.x, t.at.y, t.at.z); return !v.whole; }
    for (size_t i = 0; i < v.ends.size(); i++) printf("%zu %s: ends at %.1f,%.1f\n", i + 1, named(plan.sets[i]).c_str(), v.ends[i].at.x, v.ends[i].at.z);
    if (v.whole) printf("It runs to its end in %.1f seconds: %s.\n", v.lasts, counted(v.lie, v.stones).c_str());
    else printf("It stops at %.1f,%.1f after %.1f seconds, in \"%s\", thing %d of %zu: %d of %d stones fall.\n", v.where.x, v.where.z, v.lasts, v.set < 0 ? "?" : named(plan.sets[v.set]).c_str(), v.set + 1, plan.sets.size(), v.fell, v.stones);
    printf("Tried in %.2f seconds.\n", v.took);
    return !v.whole;
  } catch (const std::exception &e) { return fprintf(stderr, "dominoes: %s\n", e.what()), 2; }
}
int main(int count, char **given) {
  const auto usage = [] { return fprintf(stderr, "usage: dominoes [-r | -t | -l] [-c COMMAND | -n NAME | -f WIDE | FILE]\n"), 2; };
  Plan plan;
  char how = 0;                                            // r: push it, and leave once it lies; t: try it; l: list it
  for (int c; (c = getopt(count, given, "rtlc:n:f:j:")) != -1;) {
    if (c == 'r' || c == 't' || c == 'l') how = char(c);
    else if (c == 'c') plan.asks = true, plan.command = optarg;
    else if (c == 'n') plan.name = optarg;
    else if (c == 'f') plan.field = atoi(optarg);          // a field so wide, to measure
    else if (c == 'j') threads = atoi(optarg);
    else return usage();
  }
  if (count - optind > 1) return usage();
  if (plan.command.size() > 40) return fprintf(stderr, "dominoes: the hall has room for a command of 40 letters\n"), 2;
  if (!plan.name.empty()) {
    const Letters letters;
    const std::u32string name = spelled(plan.name);
    if (name.size() > App::Longest) return fprintf(stderr, "dominoes: a name has %d letters at most\n", App::Longest), 2;
    for (const char32_t c : name) if (!letters.has(c)) return fprintf(stderr, "dominoes: the stones have no %s\n", written({c}).c_str()), 2;
  }
  const bool shows = how == 'r';
  const std::string option = optind < count ? given[optind] : "";
  if (!option.empty()) {
    if (how && access(option.c_str(), F_OK)) return perror(option.c_str()), 2;
    if (access(option.c_str(), F_OK)) plan = Plan{false, {}};
    else try { plan = planned(option); } catch (const std::exception &e) { return fprintf(stderr, "dominoes: %s\n", e.what()), 2; }
  }
  if (how == 't' || how == 'l') return trying(plan, how == 'l');
  dolly_display_surface surface;
  uint64_t input, touch = 0;
  if (dolly_display_acquire(&surface)) return perror("dominoes: display"), 1;
  if (dolly_input_acquire(&input)) return perror("dominoes: input"), 1;
  const bool fingers = dolly_touch_acquire(&touch) == 0;
  static Card card;
  float dense = 1;
  uint32_t width = surface.width, height = surface.height;
  auto size = [&](const dolly_input_event &e) {
    const float fits = std::min({1.f, 4096.f / e.x, 2304.f / e.y});  // The largest frame there is, else one of its shape.
    width = e.x * fits, height = e.y * fits, dense = e.reserved[0] / 1000.f * fits;
  };
  dolly_input_event event;
  // The page tells its size, and how dense it is, a moment after it is asked.
  for (int tries = 0, sized = 0; tries < 40 && !sized; tries++) {
    while (dolly_input_next_event(input, &event, 0) == 1) if (event.type == DOLLY_INPUT_EVENT_SURFACE && event.x > 0 && event.y > 0) size(event), sized = 1;
    if (!sized) usleep(5000);
  }
  try {
    const double from = now();
    card.open(width, height, "/usr/share/dominoes/room.wgsl");
    const double opened = now();
    App app(card, width, height, dense);
    const double ready = now();
    if (plan.field || plan.asks || !plan.name.empty() || !plan.evening) {
      app.plan = plan, app.keeps = plan.sets.size(), app.draws = !plan.field && !plan.evening;
      if (!plan.evening && !plan.field) app.file = option;
      app.set_up();
      if (!plan.evening || plan.field) app.from_above();
    }
    app.frame(0), card.send(true);
    printf("dominoes: first picture after %.2f s: the card %.2f, shaders and stones %.2f, drawing %.2f\n", now() - from, opened - from, ready - opened, now() - ready), fflush(stdout);
    voice_begin();
    if (shows) app.go();
    int status = 0;
    double before = now(), told = before, longest = 0, most = 0;
    int shown = 0, awake = 0;
    for (bool over = false; !over;) {
      dolly_touch_record touches[32];
      if (fingers) for (int i = 0, got = dolly_touch_read(touch, touches, 32, 0); i < got; i++) {
        const dolly_touch_record &t = touches[i];
        if (t.phase == DOLLY_TOUCH_DOWN) app.down(t.id + 1, t.x, t.y);
        else if (t.phase == DOLLY_TOUCH_MOVE) app.move(t.id + 1, t.x, t.y);
        else if (t.phase != DOLLY_TOUCH_PRESS) app.up(t.id + 1);
      }
      while (dolly_input_next_event(input, &event, 0) == 1) {
        if (event.type == DOLLY_INPUT_EVENT_POINTER) { if (event.action == 1) app.down(-1, event.x, event.y); else if (event.action == 0) app.up(-1); else app.move(-1, event.x, event.y); }
        else if (event.type == DOLLY_INPUT_EVENT_SCROLL) app.zoom(event.y < 0 ? 1 / 1.08f : 1.08f);
        else if (event.type == DOLLY_INPUT_EVENT_SURFACE && event.x > 0 && event.y > 0) size(event), app.sized(width, height, dense);
        else if (event.type == DOLLY_INPUT_EVENT_KEY && event.action == 1) {
          const std::string name(reinterpret_cast<const char *>(event.data), event.key_length);
          if (name == "F10") over = true; else app.key(name);
        }
      }
      if (shows && !app.can_go_back() && (app.stopped || app.course->first < 0)) over = true, status = app.died || app.course->first < 0;
      const double t = now(), dt = t - before;
      before = t, longest = std::max(longest, dt), shown++;
      app.frame(std::min(dt, 0.12)), most = std::max(most, app.reckoned), awake = std::max(awake, app.course->awake);
      if (t - told > 2) {
        const struck_report heard = struck_said();
        printf("dominoes: chain %.1f s, %d lie, %.0f pictures a second, longest %.0f ms, %.2f ms a step, at most %.1f a picture and %d awake; spared %d%s; sound: %d ring, %d lost, dry %d\n", app.course->time, app.course->falls, shown / (t - told), longest * 1e3, app.stepping * 1e3 / std::max(1, app.stepped), most * 1e3, awake, app.ease.step, app.ease.settled ? " for good" : "", heard.things, heard.lost, voice_dry()), fflush(stdout);
        told = t, app.stepping = app.stepped = shown = awake = 0, longest = most = 0;
      }
    }
    voice_end();
    dolly_gpu_close(&card.client);
    return status;
  } catch (const std::exception &e) { fprintf(stderr, "dominoes: %s\n", e.what()); return 1; }
}
#endif
