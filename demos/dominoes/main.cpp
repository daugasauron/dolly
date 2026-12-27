// dominoes: thousands of stones in a hall at evening. One walks about, sets stones on the floor and pushes one; the rest is
// weight, touch, fire and time.
#include "card.h"
#include "evening.h"
#include "film.h"
#include "paint.h"
#include "sound.h"
#include <dolly/display.h>
#include <dolly/input.h>
#include <dolly/touch.h>
#include <unistd.h>

#include <chrono>
#include <cstdio>
#include <cstring>
#include <future>
#include <memory>

inline double now() { return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count(); }
constexpr float RoomX = 90, RoomZ = 60, RoomY = 62;

// ---- as the shaders have them
struct World {
  float clip[4][4], sun_clip[4][4], eye[4], right[4], up[4], back[4], sun[4], sunlight[4], sky[4], view[4], focus[4], room[4], flames[12][4], spot[4];
};
struct Shown { float at[3]; uint32_t form; float q[4], half[3]; uint32_t of, colour, back, seed; float glow; };
constexpr size_t Room = 40000;                             // so many pieces the card has room for
constexpr int Flames = 12;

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
  std::unique_ptr<Course> course;
  Front front;
  Film film;
  uint32_t width, height, wide = 0, high = 0;               // the page's, and the picture's
  float dense, scale = 1;
  bool small;
  float late = 0;                                          // the longest picture, forgotten in some seconds
  Ease ease;
  double clock = 0, owed = 0;
  bool runs = false, stale = true;                         // something was pushed; the words are others

  App(Card &card, uint32_t w, uint32_t h, float dense) : card(card), width(w), height(h), dense(dense), small(dense >= 2) {
    worlds = card.buffer(sizeof world), pieces = card.buffer(Room * sizeof(Shown));
    smooth = card.sampler(), dummy = card.texture(4, 4, Hdr, Sampled | 2);
    shade_side = small ? 2048 : 4096;
    shade = card.texture(shade_side, shade_side, Depth, Target | Sampled);
    above = card.texture(small ? 2048 : 3072, small ? 1364 : 2048, Depth, Target | Sampled);
    for (int k = 0; k < 4; k++) heights[k] = card.texture((small ? 1024 : 1536) >> k, (small ? 682 : 1024) >> k, Half1, Target | Sampled);
    plain = card.layout("rr"), first_l = card.layout("rd"), less_l = card.layout("rts"), scene_l = card.layout("rrddttttts"), last_l = card.layout("rtttttt" "sr");
    const uint64_t maps = card.shader("world shapes maps"), scene = card.shader("world shapes room whole scene light things ground walls flame"), mirrored = card.shader("world shapes room mirrored light things");
    const uint64_t firsts = card.shader("world whole heights"), lesses = card.shader("world whole less"), last = card.shader("world whole room last");
    box_sun = card.pipeline(maps, {&plain, "box_sun", nullptr}), lathe_sun = card.pipeline(maps, {&plain, "lathe_sun", nullptr});
    box_above = card.pipeline(maps, {&plain, "box_above", nullptr});
    box_eye = card.pipeline(scene, {&scene_l, "box_eye", "box_light", Hdr, 5, 4}), lathe_eye = card.pipeline(scene, {&scene_l, "lathe_eye", "lathe_light", Hdr, 5, 4});
    floor_eye = card.pipeline(scene, {&scene_l, "floor_eye", "floor_light", Hdr, 5, 4}), wall_eye = card.pipeline(scene, {&scene_l, "whole", "wall_light", Hdr, 8, 4});
    box_mirror = card.pipeline(mirrored, {&scene_l, "box_eye", "box_light"});
    first_p = card.pipeline(firsts, {&first_l, "whole", "first", Half1, 0}), less_p = card.pipeline(lesses, {&less_l, "whole", "less", Half1, 0});
    down_p = card.pipeline(lesses, {&less_l, "whole", "less", Hdr, 0}), halved_p = card.pipeline(lesses, {&less_l, "whole", "halved", Hdr, 0});
    show_p = card.pipeline(last, {&last_l, "whole", "show", Surface, 0});
    card.send();                                           // the shaders are made ready while the stones are set up
    // The first picture does not wait for what is hardly seen in it: flames, and the candles in the floor.
    comes_later = [this, &card, maps, scene, mirrored] {
      flame_eye = card.pipeline(scene, {&scene_l, "flame_eye", "flame_light", Hdr, 5, 4, true});
      lathe_above = card.pipeline(maps, {&plain, "lathe_above", nullptr}), lathe_mirror = card.pipeline(mirrored, {&scene_l, "lathe_eye", "lathe_light"});
    };
    maps_g = card.group(plain, {{worlds, sizeof world}, {pieces, Room * sizeof(Shown)}});
    first_g = card.group(first_l, {{worlds, sizeof world}, {above, 0}});
    for (int k = 1; k < 4; k++) heights_g[k] = card.group(less_l, {{worlds, sizeof world}, {heights[k - 1], 0}, {smooth, 0}});
    mirror_g = scene_group(dummy);
    fingered = tall() || (dense >= 2 && height < 500 * dense);   // a phone, until a mouse is seen
    begin_again(), sized();
  }
  void sized(uint32_t w, uint32_t h, float d) { if (w != width || h != height || d != dense) width = w, height = h, dense = d, ease = Ease{}, sized(); }
  bool tall() const { return height > width * 1.1f; }

  // ---- what stands
  struct Mine { V3 foot; float yaw; Look look; };          // a stone one has set oneself
  std::vector<Mine> mine;
  std::future<std::unique_ptr<Course>> next;               // the hall once more, ready before it is asked for
  static std::unique_ptr<Course> hall() {
    auto c = std::make_unique<Course>();
    c->box({0, -1, 0}, {RoomX + 4, 1, RoomZ + 4}, 0, look(Oak, Wood), false);
    evening(*c);
    return c;
  }
  // All stands again as it stood, one's own stones too; where nothing has fallen yet those go, and the hall is as at first.
  void begin_again() {
    if (!runs) mine.clear();
    std::unique_ptr<Course> old = std::move(course);
    course = next.valid() ? next.get() : hall();
    next = std::async(std::launch::async, [old = std::move(old)]() mutable { return old.reset(), hall(); });
    for (const Mine &m : mine) course->stone(m.foot, m.yaw, m.look);
    runs = false, owed = 0, dirty_all = stale = true, front = Front{}, front.at = course->pieces[course->first].at, film.over = film.follows = false, line_from = 0;
    if (mine.empty()) stand_at_the_start();
    printf("dominoes: %d stones stand, %zu of them one's own\n", course->stones, mine.size()), fflush(stdout);
  }
  void push(int i) {
    const Piece &p = course->pieces[i];
    const V3 w = Course::way(p.yaw);
    // Towards the one stone beside it; where there is none, or two, away from whoever pushes.
    bool ahead = false, behind = false;
    for (const Piece &o : course->pieces) if (&o != &p && o.stone && !o.woke) if (const V3 d = o.at - p.at; std::fabs(d.x) < 1.2f && std::fabs(d.z) < 1.2f && std::fabs(d.y) < 1) (dot(d, w) > 0 ? ahead : behind) = true;
    const float to = ahead != behind ? (ahead ? 1 : -1) : dot(p.at - at, w) < 0 ? -1 : 1;
    if (!runs && !moved_once && i < int(course->pieces.size() - mine.size())) front.at = p.at, film.eye = {at - backward(yaw, lift) * sharp, yaw, lift, sharp}, film.follows = true;
    course->push(i, to), runs = stale = true;
    printf("dominoes: pushed stone %d\n", i), fflush(stdout);
  }
  bool room_for_more() const { return course->pieces.size() < Room - 300; }
  void set_one(V3 on) {
    if (!room_for_more()) return;
    const size_t from = course->pieces.size();
    const V3 d = on - at;
    course->set_one(on, std::atan2(-d.z, d.x), look(hue(0.02f + 0.09f * mine.size())));
    set_down(from);
  }
  void set_down(size_t from) {                             // each stone with a small sound
    for (size_t i = from; i < course->pieces.size(); i++) {
      const Piece &p = course->pieces[i];
      mine.push_back({p.at - V3{0, p.half.y, 0}, p.yaw, p.look}), course->touched.push_back(int(i));
      if (i < from + 6) course->knocks.push_back({p.at, 9, int(i), 0, float(course->time + 0.03 * (i - from))});
    }
    if (course->pieces.size() > from) sound(*course, course->time, 0), stale = true;
  }

  // ---- where one stands: the eye, how far it is turned to the left, how steeply it looks down
  V3 at;
  float yaw = 0, lift = 0.3f, sharp = 12;                  // sharp: how far off the picture is sharp
  bool moved_once = false;                                 // the line of help is no longer needed
  static V3 backward(float yaw, float lift) { return {std::sin(yaw) * std::cos(lift), std::sin(lift), std::cos(yaw) * std::cos(lift)}; }
  static V3 indoors(V3 p) { return {std::clamp(p.x, -RoomX + 1.5f, RoomX - 1.5f), std::min(p.y, 45.f), std::clamp(p.z, -RoomZ + 1.5f, RoomZ - 1.5f)}; }
  static constexpr float Lowest = 1.6f;
  std::pair<float, float> opening() const {                // the tangents of half the picture's angles, across and up
    if (tall()) return {std::tan(0.30f), std::tan(0.30f) * height / width};
    return {std::tan(0.36f) * width / height, std::tan(0.36f)};
  }
  // Behind the first stone and a little beside it, the hall beyond.
  void stand_at_the_start() {
    const Piece &p = course->pieces[course->first];
    const V3 w = Course::way(p.yaw);
    yaw = std::atan2(-w.x, -w.z) + 0.55f, lift = tall() ? 0.42f : 0.27f, sharp = tall() ? 17 : 13;
    at = indoors(p.at + w * (tall() ? 1.8f : 4.f) + backward(yaw, lift) * sharp), moved_once = false, stale = true;
  }
  void takes_over() {                                      // from here on one moves oneself
    film.follows = false;
    if (!moved_once) moved_once = stale = true;
  }
  V3 speed;
  float nearer = 0;                                        // what the wheel has still to bring, in e-folds
  float wheel_x = 0, wheel_y = 0;
  enum { Ahead, Back, Left, Right, Fast, Keys };
  bool held[Keys] = {}, tapped[Keys] = {};                 // tapped: pressed since the last picture, though perhaps let go again
  void walk(float dt) {
    const auto goes = [&](int k) { return float(held[k] || tapped[k]); };
    const float ahead = goes(Ahead) - goes(Back), aside = goes(Right) - goes(Left), much = std::hypot(ahead, aside);
    V3 to;
    if (much > 0) {
      takes_over();
      const float fast = (5 + 1.5f * at.y) * (goes(Fast) > 0 ? 2.8f : 1) / much;
      to = {(-std::sin(yaw) * ahead + std::cos(yaw) * aside) * fast, 0, (-std::cos(yaw) * ahead - std::sin(yaw) * aside) * fast};
    }
    std::fill(tapped, tapped + Keys, false);
    // As far in one long picture as in many short ones.
    const float firm = much > 0 ? 14 : 20, gained = 1 - std::exp(-dt * firm);
    at = indoors(at + to * dt + (speed - to) * (gained / firm));
    if (speed = speed + (to - speed) * gained; much == 0 && length(speed) < 0.02f) { if (length(speed) > 0) tell("stands"); speed = {}; }
    if (nearer != 0) {
      const float now_ = std::fabs(nearer) < 0.004f ? nearer : nearer * (1 - std::exp(-dt * 14));
      nearer -= now_;
      if (V3 on; !on_floor(wheel_x, wheel_y, on, 60)) come(at + ray(wheel_x, wheel_y) * 25, std::exp(-now_)); else come(on, std::exp(-now_));
      if (nearer == 0) tell("stands");
    }
  }
  // So much of the way to a place is left; never through the floor or the roof.
  void come(V3 to, float share) {
    const V3 d = at - to;
    if (d.y > 0.01f) share = std::clamp(share, std::min(1.f, (Lowest - to.y) / d.y), std::max(1.f, (45 - to.y) / d.y));
    at = indoors(to + d * share), at.y = std::max(at.y, Lowest);
  }
  void look_by(float dx, float dy) { takes_over(), yaw -= dx / height * 2.4f, lift = std::clamp(lift + dy / height * 2.0f, -0.5f, 1.45f); }
  int own_lie() const { return int(std::count_if(course->pieces.end() - std::ptrdiff_t(mine.size()), course->pieces.end(), [](const Piece &p) { return p.woke; })); }
  void tell(const char *what) { printf("dominoes: %s at %.1f,%.1f,%.1f, turned %.2f, down %.2f\n", what, at.x, at.y, at.z, yaw, lift), fflush(stdout); }

  // ---- the hand
  enum { Nothing, Sets, Looks, Presses } holds = Nothing;  // it may set a stone or a row or push; it turns the eye; it is on the button
  int fingers = 0, ids[2] = {-1, -1};
  float spots[2][2] = {}, began[2] = {};
  bool fingered = false, rows = false;                     // rows: what is held draws a row
  bool hovers = false;
  size_t line_from = 0, line_mine = 0;
  V3 ray(float x, float y) const {
    const auto [w, h] = opening();
    const V3 b = backward(yaw, lift), right{std::cos(yaw), 0, -std::sin(yaw)}, up{b.y * right.z, b.z * right.x - b.x * right.z, -b.y * right.x};
    const V3 d = right * ((2 * x / width - 1) * w) + up * ((1 - 2 * y / height) * h) - b;
    return d * (1 / length(d));
  }
  bool on_floor(float x, float y, V3 &on, float farthest) const {
    const V3 d = ray(x, y);
    if (d.y > -0.01f || at.y / -d.y > farthest) return false;
    on = V3{at.x, 0, at.z} + V3{d.x, 0, d.z} * (at.y / -d.y);
    return std::fabs(on.x) < RoomX - 1 && std::fabs(on.z) < RoomZ - 1;
  }
  int under(float x, float y) const {                      // the standing stone there, or a little beside it
    const V3 d = ray(x, y);
    const float slack = fingered ? 0.7f : 0.2f;
    int best = -1;
    float nearest = 1e9f;
    for (size_t i = 0; i < course->pieces.size(); i++) {
      const Piece &p = course->pieces[i];
      if (!p.stone || p.woke) continue;
      const float t = dot(p.at - at, d);
      const V3 by = at + d * t - p.at;
      if (t > 0 && t < nearest && std::fabs(by.y) < p.half.y + slack && std::hypot(by.x, by.z) < p.half.z + slack) best = int(i), nearest = t;
    }
    return best;
  }
  bool on_button(float x, float y) const { const float down = y - (height - strip); return x >= again.x && x < again.x + again.width && down >= again.y && down < again.y + again.height; }
  void down(int id, float x, float y, bool looks = false) {
    if (fingers >= 2) return;
    ids[fingers] = id, spots[fingers][0] = x, spots[fingers][1] = y, fingers++, stale |= fingered != (id > 0), fingered = id > 0;
    if (fingers == 2) {                                    // it was the beginning of a move, not of a row
      if (rows) course->end_line(), course->take_back(line_from), mine.resize(line_mine), rows = false;
      holds = Looks;
      return;
    }
    began[0] = x, began[1] = y, rows = false, holds = looks ? Looks : on_button(x, y) ? Presses : Sets;
  }
  void move(int id, float x, float y) {
    if (!fingers) { spots[0][0] = x, spots[0][1] = y, hovers = true, stale |= fingered, fingered = false; return; }
    const int which = ids[0] == id ? 0 : fingers > 1 && ids[1] == id ? 1 : -1;
    if (which < 0) return;
    float was[2][2];
    memcpy(was, spots, sizeof was), spots[which][0] = x, spots[which][1] = y;
    if (holds == Looks && fingers == 2) two_fingers(was);
    else if (holds == Looks) look_by(x - was[0][0], y - was[0][1]);
    else if (holds == Sets) draws(x, y);
  }
  void draws(float x, float y) {
    V3 on;
    if (!rows) {
      if (std::hypot(x - began[0], y - began[1]) < 7 * dense || !on_floor(began[0], began[1], on, 80)) return;
      film.follows = false, rows = true, line_from = course->pieces.size(), line_mine = mine.size(), course->begin_line(on), set_down(line_from);
    }
    const size_t from = course->pieces.size();
    if (on_floor(x, y, on, 80) && room_for_more()) course->draw_to(on), set_down(from);
  }
  // The floor stays under the two fingers: they draw it along, apart it comes nearer, and it turns as they turn.
  void two_fingers(const float (&was)[2][2]) {
    takes_over();
    const auto middle = [](const float (&s)[2][2], int k) { return (s[0][k] + s[1][k]) / 2; };
    const auto apart = [](const float (&s)[2][2]) { return V3{s[1][0] - s[0][0], 0, s[1][1] - s[0][1]}; };
    const V3 a = apart(was), b = apart(spots);
    V3 on, to;
    if (!on_floor(middle(was, 0), middle(was, 1), on, 70)) on = at - backward(yaw, lift) * 20, on.y = 0;
    const float turn = std::remainder(std::atan2(b.z, b.x) - std::atan2(a.z, a.x), 2 * Pi), c = std::cos(turn), s = std::sin(turn);
    const float high = at.y;
    const V3 d = at - on;
    at = {on.x + d.x * c + d.z * s, at.y, on.z - d.x * s + d.z * c}, yaw += turn;
    come(on, std::clamp(length(a) / std::max(20.f, length(b)), 0.7f, 1.4f));
    lift = std::clamp(lift + (at.y - high) * 0.025f, 0.25f, 1.2f);   // the higher, the more of the floor
    if (on_floor(middle(spots, 0), middle(spots, 1), to, 70)) if (const V3 along = on - to; length(along) < 12) at = indoors(at + V3{along.x, 0, along.z});
  }
  void up(int id) {
    if (fingers == 0 || (ids[0] != id && !(fingers > 1 && ids[1] == id))) return;
    const float x = spots[0][0], y = spots[0][1];
    V3 on;
    if (holds == Presses && on_button(x, y)) begin_again();
    if (holds == Looks) tell("stands");
    if (rows) ends_row();
    else if (holds == Sets && std::hypot(x - began[0], y - began[1]) < 7 * dense) {
      if (const int i = under(x, y); i >= 0) push(i);
      else if (on_floor(x, y, on, 80)) film.follows = false, set_one(on);
    }
    fingers = 0, holds = Nothing;
  }
  void ends_row() {
    const size_t from = course->pieces.size();
    course->end_line(), set_down(from), rows = false;
    printf("dominoes: a row of %zu\n", course->pieces.size() - line_from), fflush(stdout);
  }
  void lets_go() {                                         // the window is another's now
    if (rows) ends_row();
    fingers = 0, holds = Nothing, std::fill(held, held + Keys, false), std::fill(tapped, tapped + Keys, false);
  }
  void wheel(float x, float y, float notches) { takes_over(), wheel_x = x, wheel_y = y, nearer = std::clamp(nearer - notches * 0.16f, -1.6f, 1.6f); }
  void key(const std::string &code, bool pressed) {
    static const std::map<std::string, int> walks = {{"KeyW", Ahead}, {"ArrowUp", Ahead}, {"KeyS", Back}, {"ArrowDown", Back}, {"KeyA", Left}, {"ArrowLeft", Left}, {"KeyD", Right}, {"ArrowRight", Right}, {"ShiftLeft", Fast}, {"ShiftRight", Fast}};
    if (const auto k = walks.find(code); k != walks.end()) held[k->second] = pressed, tapped[k->second] |= pressed;
    else if (code == "KeyR" && pressed) begin_again();
  }
  // A ring of light lies where a stone would stand, or about the one a push would take; before all that about the first.
  void ring() {
    V3 on;
    float *s = world.spot;
    s[3] = 0;
    if (!runs && mine.empty()) { const V3 p = course->pieces[course->first].at; s[0] = p.x, s[1] = p.z, s[2] = 0.9f + 0.25f * float(std::sin(clock * 3)), s[3] = 1.2f; }
    if (film.follows || holds == Looks || holds == Presses || (fingers ? false : !hovers) || (!fingers && on_button(spots[0][0], spots[0][1]))) return;
    if (const int i = rows ? -1 : under(spots[0][0], spots[0][1]); i >= 0) s[0] = course->pieces[i].at.x, s[1] = course->pieces[i].at.z, s[2] = 0.8f, s[3] = 1.2f;
    else if (s[3] == 0 && on_floor(spots[0][0], spots[0][1], on, 80)) s[0] = on.x, s[1] = on.z, s[2] = 0.3f, s[3] = 0.7f;
  }

  // ---- a picture
  int frames = 0, steps = 0;
  double stepping = 0;                                     // seconds of all steps since the last line of the log
  int stepped = 0;
  double reckoned = 0;                                     // seconds of the last picture's steps
  void frame(double dt) {
    if (++frames == 2) comes_later();
    clock += dt, reckoned = 0;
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
      sound(*course, from, dt), late = std::max(float(dt), late * std::exp(-float(dt) / 4)), voice_late(late);
    }
    if (film.follows) {
      front.follow(*course, float(dt));
      if (!film.over && front.quiet > 1.2) film.over = true, film.middle = {}, film.far = tall() ? 105.f : 80.f;
      film.see(*course, front, float(dt), tall());
    }
    walk(float(dt));
    if (const float was = ease.pixels(); ease.told(dt, reckoned)) { printf("dominoes: step %d of what a slower card is spared%s\n", ease.step, ease.settled ? ", kept" : ""), fflush(stdout); if (ease.pixels() != was) sized(); }
    camera(float(dt)), light(), ring(), upload();
    const float ear[3] = {world.eye[0] * Metre, world.eye[1] * Metre, world.eye[2] * Metre};
    struck_ear(ear, world.right);
    if (stale) words();
    picture();
  }
  Canvas canvas;
  uint32_t strip = 0;

 private:
  bool dirty_all = true;
  size_t count = 0;
  std::vector<int> lathes;
  uint64_t worlds, pieces, smooth, dummy, shade, above, heights[4], ink = 0;
  uint32_t shade_side;
  uint64_t full = 0, four = 0, depth4 = 0, mirror = 0, depth_mirror = 0, downs[5] = {};
  Layout plain, first_l, less_l, scene_l, last_l;
  std::function<void()> comes_later;
  uint64_t box_sun, lathe_sun, box_above, lathe_above = 0, box_eye, lathe_eye, floor_eye, wall_eye, flame_eye = 0, box_mirror, lathe_mirror = 0, first_p, less_p, down_p, halved_p, show_p;
  uint64_t maps_g, first_g, heights_g[4] = {}, mirror_g, scene_g = 0, downs_g[5] = {}, last_g = 0;
  uint64_t scene_group(uint64_t mirrored) {
    return card.group(scene_l, {{worlds, sizeof world}, {pieces, Room * sizeof(Shown)}, {shade, 0}, {above, 0}, {heights[0], 0}, {heights[1], 0}, {heights[2], 0}, {heights[3], 0}, {mirrored, 0}, {smooth, 0}});
  }
  static void four_of(float *to, V3 v, float w) { to[0] = v.x, to[1] = v.y, to[2] = v.z, to[3] = w; }

  // From where the film is, or where one stands. The film's place is one's own, so that a step goes on from there.
  void camera(float dt) {
    if (film.follows) {
      const Eye &e = film.eye;
      V3 o = e.aim + backward(e.yaw, e.lift) * e.away;
      o.y = std::max(o.y, 0.6f), at = o = indoors(o);
      const V3 away = o - e.aim;
      yaw = std::atan2(away.x, away.z), lift = std::atan2(away.y, std::hypot(away.x, away.z)), sharp = length(away);
    } else {
      const float down = std::sin(lift), far = std::clamp(down > 0.02f ? at.y / down : 60.f, 4.f, 60.f);
      sharp += (far - sharp) * (1 - std::exp(-dt * 6));
    }
    const V3 b = backward(yaw, lift), right{std::cos(yaw), 0, -std::sin(yaw)}, up{b.y * right.z, b.z * right.x - b.x * right.z, -b.y * right.x};
    const auto [w, h] = opening();
    const float n = 0.1f;
    const float clip[4][4] = {{right.x / w, up.x / h, 0, -b.x}, {right.y / w, up.y / h, 0, -b.y}, {right.z / w, up.z / h, 0, -b.z}, {-dot(right, at) / w, -dot(up, at) / h, n, dot(b, at)}};
    memcpy(world.clip, clip, sizeof clip);
    four_of(world.eye, at, float(std::fmod(clock, 1000.0))), four_of(world.right, right, w), four_of(world.up, up, h), four_of(world.back, b, ease.fewer_shadows());
    world.focus[0] = sharp, world.focus[1] = 0.0045f, world.focus[2] = (small ? 14 : 28) / (ease.fewer_blurs() ? 2 : 1);
  }
  float reach = 0;                                         // of the shadows' map: what the eye is near, in few sizes, by whole texels
  V3 shadowed() {
    const float want = sharp * 1.5f + 14;
    if (want > reach || want < reach * 0.55f) reach = want < 34 ? 40 : want < 52 ? 62 : want < 76 ? 86 : 115;
    const float grid = 8;
    if (reach > 100) return {0, 3, 0};
    const V3 aim = at - backward(yaw, lift) * sharp;
    return {std::round(aim.x / grid) * grid, 3, std::round(aim.z / grid) * grid};
  }
  void light() {
    const Piece &first = course->pieces[course->first];
    const float t = first.woke ? std::min(1.f, float(course->time - first.when) / 62) : 0, dusk = t * t * (3 - 2 * t);
    const float low = 0.40f - 0.27f * dusk, turn = -0.42f - 0.25f * dusk;
    V3 s{std::sin(turn), std::tan(low), -std::cos(turn)};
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
  Shown shows(size_t i) const {
    const Piece &p = course->pieces[i];
    Shown s{{p.at.x, p.at.y, p.at.z}, p.form, {p.q[0], p.q[1], p.q[2], p.q[3]}, {p.half.x, p.half.y, p.half.z}, p.look.of, packed(p.look.colour), packed(p.look.back), uint32_t(i * 7919), 0};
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
    card.begin(0, 0, 0, true, width, height), card.draw(show_p, last_g, 3), card.end();
    card.submit(), card.send(frames % 3 == 0);
  }
  // At the foot of the picture: one line until one has moved, and what sets all of it up again once something was done.
  struct { int x = 0, y = 0, width = 0, height = 0; } again;
  void words() {
    stale = false;
    const float one = tall() ? std::min(dense, width / 420.f) : std::max(0.75f, std::min({std::max(dense, 1.f), width / 700.f, height / 400.f}));
    const auto px = [&](float p) { return int(p * one + 0.5f); };
    const int edge = px(14), size = px(19), high_ = px(44);
    const std::vector<std::string> help = moved_once ? std::vector<std::string>{} : fingered ? std::vector<std::string>{"One finger sets stones, two move you.", runs ? "" : "Tap the glowing stone."} : std::vector<std::string>{std::string("WASD to walk, right button to look, click to set stones.") + (runs ? "" : " Click the glowing stone.")};
    const std::string name = fingered ? "Begin again" : "R  Begin again";
    const bool offers = runs || !mine.empty();
    strip = std::min<uint32_t>(height, edge * 2 + high_ + int(help.size()) * (size + px(8)));
    canvas.width = width, canvas.height = strip, canvas.pixels.assign(size_t(width) * strip, 0);
    again = {};
    int y = strip - edge - int(std::count_if(help.begin(), help.end(), [](const std::string &l) { return !l.empty(); })) * (size + px(8));
    if (offers && tall()) y -= high_ + edge / 2;             // above the button, where they have no room side by side
    for (const std::string &line : help) if (!line.empty()) {
      const int size_ = std::min(size, size * int(width - 2 * edge - px(16)) / std::max(1, letters.width(size, line)));
      canvas.box(edge, y, letters.width(size_, line) + px(16), size + px(8), 0xd80a0c0eu), letters.draw(canvas, edge + px(8), y + px(4), size_, line, 0xffd7e3e8u), y += size + px(8);
    }
    if (offers) {
      const int wide_ = letters.width(size, name) + px(28);
      again = {int(width) - edge - wide_, int(strip) - edge - high_, wide_, high_};
      canvas.box(again.x, again.y, wide_, high_, 0xff333636), letters.draw(canvas, again.x + px(14), again.y + (high_ - size) / 2, size, name, 0xffd7e3e8u);
    }
    card.write(ink, canvas.pixels.data(), canvas.pixels.size() * 4);
  }
  void sized() {
    const float most = (small ? 1.5e6f : 3.7e6f) * ease.pixels() * ease.pixels(), whole = float(width) * height * ease.pixels() * ease.pixels();
    scale = std::sqrt(std::min(most, whole) / (float(width) * height));
    wide = uint32_t(width * scale) & ~1u, high = uint32_t(height * scale) & ~1u;
    for (uint64_t *t : {&full, &four, &depth4, &mirror, &depth_mirror, &downs[0], &downs[1], &downs[2], &downs[3], &downs[4]}) card.drop(*t);
    card.drop_group(scene_g), card.drop_group(last_g), card.drop_group(ink);
    for (uint64_t &g : downs_g) card.drop_group(g);
    full = card.texture(wide, high, Hdr, Target | Sampled), four = card.texture(wide, high, Hdr, Target, 4), depth4 = card.texture(wide, high, Depth, Target, 4);
    mirror = card.texture(wide / 2, high / 2, Hdr, Target | Sampled), depth_mirror = card.texture(wide / 2, high / 2, Depth, Target);
    for (int k = 0; k < 5; k++) downs[k] = card.texture(std::max(2u, wide >> (k + 1)), std::max(2u, high >> (k + 1)), Hdr, Target | Sampled);
    ink = card.buffer(4ull * width * height);
    scene_g = scene_group(mirror);
    for (int k = 0; k < 5; k++) downs_g[k] = card.group(less_l, {{worlds, sizeof world}, {k ? downs[k - 1] : full, 0}, {smooth, 0}});
    last_g = card.group(last_l, {{worlds, sizeof world}, {full, 0}, {downs[0], 0}, {downs[1], 0}, {downs[2], 0}, {downs[3], 0}, {downs[4], 0}, {smooth, 0}, {ink, 4ull * width * height}});
    if (!moved_once && !film.follows) stand_at_the_start();
    stale = true;
  }
};

int main() {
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
    app.frame(0), card.send(true);
    printf("dominoes: first picture after %.2f s: the card %.2f, shaders and stones %.2f, drawing %.2f\n", now() - from, opened - from, ready - opened, now() - ready), fflush(stdout);
    voice_begin();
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
      while (dolly_input_next_event(input, &event, 0) == 1) switch (event.type) {
        case DOLLY_INPUT_EVENT_POINTER:
          app.move(-1, event.x, event.y);
          if (event.action == DOLLY_POINTER_ACTION_PRESS) app.down(-1, event.x, event.y, event.flags >> 8);
          if (event.action == DOLLY_POINTER_ACTION_RELEASE) app.up(-1);
          break;
        case DOLLY_INPUT_EVENT_SCROLL: {                   // thousandths of a pixel, a line or a page; a notch is 100 pixels or 3 lines
          const float notches = event.y / (event.action == DOLLY_SCROLL_UNIT_PIXEL ? 100e3f : event.action == DOLLY_SCROLL_UNIT_LINE ? 3e3f : 1e3f);
          app.wheel(app.spots[0][0], app.spots[0][1], notches);
          break;
        }
        case DOLLY_INPUT_EVENT_SURFACE: if (event.x > 0 && event.y > 0) size(event), app.sized(width, height, dense); break;
        case DOLLY_INPUT_EVENT_FOCUS: if (!event.action) app.lets_go(); break;
        case DOLLY_INPUT_EVENT_DROPPED: app.lets_go(); break;
        case DOLLY_INPUT_EVENT_POINTER_PRESENCE: if (!event.action) app.hovers = false; break;
        case DOLLY_INPUT_EVENT_KEY: {
          const std::string code(reinterpret_cast<const char *>(event.data) + event.key_length, event.code_length);
          if (code == "F10") over = true; else if (event.action != DOLLY_KEY_ACTION_REPEAT) app.key(code, event.action == DOLLY_KEY_ACTION_PRESS);
        }
      }
      const double t = now(), dt = t - before;
      before = t, longest = std::max(longest, dt), shown++;
      app.frame(std::min(dt, 0.12)), most = std::max(most, app.reckoned), awake = std::max(awake, app.course->awake);
      if (t - told > 2) {
        const struck_report heard = struck_said();
        printf("dominoes: %.1f s, %d of %d lie, %d of %zu of one's own, %.0f pictures a second, longest %.0f ms, %.2f ms a step, at most %.1f a picture and %d awake; spared %d%s; sound: %d ring, %d lost, dry %d\n", app.course->time, app.course->falls, app.course->stones, app.own_lie(), app.mine.size(), shown / (t - told), longest * 1e3, app.stepping * 1e3 / std::max(1, app.stepped), most * 1e3, awake, app.ease.step, app.ease.settled ? " for good" : "", heard.things, heard.lost, voice_dry()), fflush(stdout);
        told = t, app.stepping = app.stepped = shown = awake = 0, longest = most = 0;
      }
    }
    voice_end();
    dolly_gpu_close(&card.client);
    return 0;
  } catch (const std::exception &e) { fprintf(stderr, "dominoes: %s\n", e.what()); return 1; }
}
