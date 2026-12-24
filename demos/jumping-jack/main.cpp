// jumping-jack: a photographed drawing as a puppet on strings.
//   jumping-jack [FILE]                  its stage; FILE is made, with a king, where there is none
//   jumping-jack joints FILE             puts pins where it seems to bend, in place of those it has
//   jumping-jack check FILE              its limbs and strings, and what is wrong with the file
//   jumping-jack picture FILE OUT.png    a look at it, hanging; a moment of its dance with a number of seconds
//   jumping-jack sheet FILE OUT.pdf      the sheet to print, cut out and pin together
//   jumping-jack time FILE WIDTH HEIGHT  how long cutting, a step of the dance and a frame take here
#include <spawn.h>
#include <sys/wait.h>
#include <sstream>
#include "king.hpp"
#include "sheet.hpp"
#define STB_IMAGE_IMPLEMENTATION
#define STBI_NO_HDR
#define STBI_NO_LINEAR
#include "stb_image.h"
extern char **environ;
using namespace bench;
using stage::Stage;

struct Move { double arms = 0, legs = 0, sway = 0, hop = 0; };
struct Show { // the file
  std::string picture = "king"; std::vector<std::pair<double, double>> pins; std::vector<Mark> marks; double beat = 116; std::vector<Move> dance;
  static std::string number(double v) { char t[32]; snprintf(t, sizeof t, " %g", round(v * 10000) / 10); return t; }
  std::string print() const {
    std::string out = "picture " + picture + "\n"; for (auto &p : pins) out += "pin" + number(p.first) + number(p.second) + "\n";
    char c[32]; unsigned ink = Mark{}.colour; for (auto &m : marks) { if (m.what != 'c' && m.colour != ink) snprintf(c, sizeof c, "ink #%06x\n", ink = m.colour), out += c; out += m.what == 'l' ? "line" : m.what == 'c' ? "cut" : "fill"; for (auto &p : m.through) out += number(p.first) + number(p.second); out += "\n"; }
    char t[96]; snprintf(t, sizeof t, "beat %g\n", beat), out += t; for (auto &m : dance) snprintf(t, sizeof t, "step %g %g %g %g\n", m.arms, m.legs, m.sway, m.hop), out += t;
    return out;
  }
  std::string parse(const std::string &text) {
    *this = {}; std::string wrong; unsigned ink = Mark{}.colour; std::istringstream lines(text);
    for (std::string line; std::getline(lines, line);) {
      std::istringstream in(line); std::string kind; if (!(in >> kind) || kind[0] == '#') continue; std::vector<double> n; if (kind != "picture" && kind != "ink") for (double v; in >> v;) n.push_back(v);
      std::string rest; if (kind == "picture" || kind == "ink") in >> rest;
      if (kind == "picture" && !rest.empty()) picture = rest;
      else if (kind == "ink" && rest.size() == 7 && rest[0] == '#') ink = (unsigned)strtoul(rest.c_str() + 1, nullptr, 16);
      else if (kind == "pin" && n.size() == 2) pins.push_back({n[0] / 1000, n[1] / 1000});
      else if ((kind == "line" || kind == "cut") && n.size() >= 4 && n.size() % 2 == 0) { Mark m{kind[0], {}, ink}; for (size_t i = 0; i < n.size(); i += 2) m.through.push_back({n[i] / 1000, n[i + 1] / 1000}); marks.push_back(m); }
      else if (kind == "fill" && n.size() == 2) marks.push_back({'f', {{n[0] / 1000, n[1] / 1000}}, ink});
      else if (kind == "beat" && n.size() == 1 && n[0] >= 30 && n[0] <= 240) beat = n[0];
      else if (kind == "step" && !n.empty() && n.size() <= 4) { n.resize(4); dance.push_back({std::clamp(n[0], 0.0, 1.0), std::clamp(n[1], 0.0, 1.0), std::clamp(n[2], -1.0, 1.0), std::clamp(n[3], 0.0, 1.0)}); }
      else wrong += "! " + line + ": picture FILE|king|paper, pin X Y, ink #rrggbb, line|cut X Y X Y ..., fill X Y, beat 30-240, step ARMS LEGS SWAY HOP\n";
    }
    return wrong;
  }
};
static Show example() { Show s; for (auto &p : king::PINS) s.pins.push_back({p.first / 1600, p.second / 1600}); s.dance = {{1, 0, -0.5, 0}, {0, 1, 0.5, 0.6}, {1, 0, 0.5, 0}, {0, 1, -0.5, 0.6}, {1, 1, 0, 1}, {0, 0, 0, 0}, {1, 1, 0, 1}, {0.3, 0, 0, 0}}; return s; }

// How a phone was held when it took the picture (the JPEG's EXIF): 1 to 8.
static int heldAs(const std::string &b) {
  auto at = [&](size_t i) { return i < b.size() ? (unsigned)(unsigned char)b[i] : 0u; }; if (at(0) != 0xff || at(1) != 0xd8) return 1;
  for (size_t i = 2; i + 10 < b.size() && at(i) == 0xff;) { const size_t length = at(i + 2) << 8 | at(i + 3); if (at(i + 1) == 0xe1 && b.compare(i + 4, 4, "Exif") == 0) {
      const size_t t = i + 10; const bool little = at(t) == 'I'; auto two = [&](size_t k) { return little ? at(k) | at(k + 1) << 8 : at(k) << 8 | at(k + 1); }; auto four = [&](size_t k) { return little ? two(k) | two(k + 2) << 16 : two(k) << 16 | two(k + 2); };
      const size_t d = t + four(t + 4); for (unsigned n = 0; n < two(d) && n < 200; n++) if (two(d + 2 + n * 12) == 0x112) return std::clamp((int)two(d + 2 + n * 12 + 8), 1, 8); }
    if (at(i + 1) == 0xda || length < 2) break;
    i += 2 + length; }
  return 1;
}
static bool openPhoto(const std::string &path, Photo &out, std::string &wrong) {
  if (path == "king") return out = king::drawn(), true;
  if (path == "paper") { out = {1200, 1600, std::vector<unsigned char>((size_t)1200 * 1600 * 4, 255)}; for (size_t i = 0; i < out.rgba.size(); i += 4) out.rgba[i] = 0xf6, out.rgba[i + 1] = 0xf3, out.rgba[i + 2] = 0xec; return true; }
  const std::string bytes = readFile(path); if (bytes.empty()) return wrong = path + " is not there, or empty.", false;
  int w, h, n; unsigned char *raw = stbi_load_from_memory((const unsigned char *)bytes.data(), (int)bytes.size(), &w, &h, &n, 4);
  if (!raw) return wrong = bytes.find("ftyphe") < 12 || bytes.find("ftypmif") < 12 ? "That photo is HEIC, which I cannot read: choose JPEG (on an iPhone: Settings, Camera, Formats, Most compatible)." : path + " is no picture I can read: JPEG or PNG.", false;
  const int held = heldAs(bytes); const bool side = held > 4; const int W = side ? h : w, H = side ? w : h; const double by = std::max(1.0, std::max(W, H) / 1800.0); out.width = (int)(W / by), out.height = (int)(H / by), out.rgba.resize((size_t)out.width * out.height * 4);
  together(out.height, [&](int y) { for (int x = 0; x < out.width; x++) { unsigned sum[3] = {}, count = 0; for (int v = (int)(y * by); v < std::max((int)(y * by) + 1, (int)((y + 1) * by)); v++) for (int u = (int)(x * by); u < std::max((int)(x * by) + 1, (int)((x + 1) * by)); u++) { int a = u, b = v; // back to how the sensor had it
          switch (held) { case 2: a = W - 1 - u; break; case 3: a = W - 1 - u, b = H - 1 - v; break; case 4: b = H - 1 - v; break; case 5: a = v, b = u; break; case 6: a = v, b = W - 1 - u; break; case 7: a = H - 1 - v, b = W - 1 - u; break; case 8: a = H - 1 - v, b = u; break; default: break; }
          const unsigned char *p = raw + ((size_t)std::clamp(b, 0, h - 1) * w + std::clamp(a, 0, w - 1)) * 4; for (int c = 0; c < 3; c++) sum[c] += p[c]; count++; }
      unsigned char *o = &out.rgba[((size_t)y * out.width + x) * 4]; for (int c = 0; c < 3; c++) o[c] = (unsigned char)(sum[c] / count); o[3] = 255; } });
  stbi_image_free(raw); return true;
}

struct Jack : App {
  std::string path; Watch watch; Show show; Photo photo; std::string shown, wrong, said, tool; double saidFor = 0, clock = 0; std::vector<std::string> before;
  Puppet puppet; Stage stage; Picture picture; bool warm = false, dancing = true, flat = false; pid_t child = 0; std::string taking;
  struct Button { std::string name; float x, y, w, h; }; std::vector<Button> buttons, colours; unsigned ink = 0x33302e; Photo sheet; bool waits = false, guessed = false; // drawn on, not cut out yet; its joints are a guess nobody has touched
  static constexpr unsigned INKS[8] = {0x33302e, 0xd8433a, 0xe8853a, 0xf2bd2c, 0x4aa35a, 0x3b6fc4, 0x7d4fa8, 0xf3b58d};
  struct Finger { V2 from, at; double since; int cord = -1; bool moved = false; P2 drawn; int part = -1, pin = -1; }; std::map<int, Finger> fingers; std::vector<std::pair<double, double>> stroke; P2 home;

  void say(const std::string &text, double time = 6) { said = text, saidFor = time, stale = true; }
  bool upright() const { return canvas.height > canvas.width; }
  void sized() override {
    const float w = (float)canvas.width, gap = css(6), wide = std::min(css(84), (w - gap * 8) / 7); buttons.clear(); const char *names[] = {"New", "Photo", "Draw", "Cut", "Undo", "Print", flat ? "Play" : dancing ? "Stop" : "Dance"};
    for (int i = 0; i < 7; i++) buttons.push_back({names[i], w - (wide + gap) * (float)(7 - i), gap, wide, css(38)});
    colours.clear(); if (tool == "Draw") for (int i = 0; i < 8; i++) colours.push_back({"", gap + (wide * 0.62f + gap) * (float)(i % (upright() ? 8 : 1)), upright() ? css(52) : css(52) + css(44) * (float)i, wide * 0.62f, css(36)});
    fit(), stale = true;
  }
  void fit() { // the whole figure, its strings below it; or the whole photograph
    const float top = css(upright() && tool == "Draw" ? 96 : 52), room = (float)canvas.height - top - css(36), w = (float)canvas.width; const float wide = (float)(puppet.cut.width / std::max(1.0, puppet.unit())), high = (float)(puppet.cut.height / std::max(1.0, puppet.unit()));
    if (flat) { stage.zoom = std::min(w / wide, room / high), stage.left = (w - wide * stage.zoom) / 2, stage.top = top + (room - high * stage.zoom) / 2; }
    else { float x0 = 9, x1 = 0, y0 = 9, y1 = 0; for (int y = 0; y < puppet.cut.height; y += 4) for (int x = 0; x < puppet.cut.width; x += 4) if (puppet.cut.inside[(size_t)(y * puppet.cut.width + x)]) { const float u = (float)(x / puppet.unit()), v = (float)(y / puppet.unit()); x0 = std::min(x0, u), x1 = std::max(x1, u), y0 = std::min(y0, v), y1 = std::max(y1, v); }
      if (x1 <= x0) x0 = y0 = 0, x1 = y1 = 1; const float around = 0.07f, below = 0.20f; stage.zoom = std::min(w / (x1 - x0 + 2 * around), room / (y1 - y0 + around + below)), stage.left = w / 2 - (x0 + x1) / 2 * stage.zoom, stage.top = top + around * stage.zoom - y0 * stage.zoom + (room - (y1 - y0 + around + below) * stage.zoom) / 2; }
    stage.flat = flat;
  }
  P2 drawnAt(V2 at) const { return {(at.x - stage.left) / stage.zoom, (at.y - stage.top) / stage.zoom}; }

  void load() {
    wrong = show.parse(readFile(path)); std::string trouble; const std::string file = show.picture == "king" || show.picture == "paper" || show.picture[0] == '/' ? show.picture : path.substr(0, path.rfind('/') + 1) + show.picture;
    if (shown != file) { Photo next; if (!openPhoto(file, next, trouble)) { wrong += "! " + trouble + "\n"; if (photo.rgba.empty()) photo = king::drawn(), shown = "king"; } else photo = next, shown = file; }
    build();
  }
  void build() {
    const Cut cut = cutOut(photo, show.marks); if (cut.share <= 0 && show.picture != "paper") wrong += "! No drawing found on that paper: closer, with the paper all round it, and more light.\n";
    Photo even = show.picture == "paper" ? photo : evenly(photo, cut); for (auto &m : show.marks) colour(even, m); sheet = even, waits = false;
    stage.dress(even), puppet.take(cut); int lost = 0; for (auto &p : show.pins) lost += !puppet.joint({p.first, p.second}); if (lost) wrong += "! " + std::to_string(lost) + " of the pins hold nothing: a pin goes where a limb begins\n";
    if ((int)puppet.parts.size() > stage::MOST) wrong += "! more than 15 limbs\n";
    home = puppet.nail; stage.take(puppet), stage.fresh = true, fit(), stage.pose(puppet), picture.passes = 0, stale = true;
  }
  static void colour(Photo &p, const Mark &m) { // a line of wax; or a shape filled with it as far as the lines round it, hatched
    const double u = std::max(p.width, p.height); if (m.what == 'c' || m.through.empty()) return;
    auto put = [&](size_t i, float cover) { for (int c = 0; c < 3; c++) { unsigned char &at = p.rgba[i * 4 + (size_t)c]; at = (unsigned char)((float)at + ((float)(m.colour >> (16 - 8 * c) & 255) - (float)at) * cover); } };
    if (m.what == 'l') { const double r = u * 0.0038; std::vector<V2> line; for (auto &q : m.through) line.push_back({(float)(q.first * u), (float)(q.second * u)}); if (line.size() == 1) line.push_back(line[0]);
      float x0 = 1e9f, x1 = 0, y0 = 1e9f, y1 = 0; for (V2 q : line) x0 = std::min(x0, q.x), x1 = std::max(x1, q.x), y0 = std::min(y0, q.y), y1 = std::max(y1, q.y);
      for (int y = std::max(0, (int)(y0 - r - 1)); y <= std::min(p.height - 1.0, y1 + r + 1); y++) for (int x = std::max(0, (int)(x0 - r - 1)); x <= std::min(p.width - 1.0, x1 + r + 1); x++) { double far = 1e9; for (size_t i = 0; i + 1 < line.size(); i++) { const V2 a = line[i], d = line[i + 1] - a, q = V2{(float)x, (float)y} - a; const float t = std::clamp((q.x * d.x + q.y * d.y) / std::max(1e-6f, d.x * d.x + d.y * d.y), 0.0f, 1.0f); far = std::min(far, (double)hypotf(q.x - d.x * t, q.y - d.y * t)); if (far < r - 1) break; }
        if (far < r + 0.5) put((size_t)y * p.width + x, (float)std::clamp(r + 0.5 - far, 0.0, 1.0) * (0.86f + 0.14f * king::tooth((float)x, (float)y))); }
      return; }
    const int w = p.width, h = p.height, x = std::clamp((int)(m.through[0].first * u), 0, w - 1), y = std::clamp((int)(m.through[0].second * u), 0, h - 1); if (m.colour == Mark{}.colour) return;
    auto dark = [&](size_t i) { return p.rgba[i * 4] + p.rgba[i * 4 + 1] + p.rgba[i * 4 + 2] < 330; }; // over an old colour, never over a dark line
    std::vector<unsigned char> in((size_t)w * h); std::vector<size_t> next{(size_t)y * w + x}; if (dark(next[0])) return;
    in[next[0]] = 1; bool open = false; while (!next.empty()) { const size_t i = next.back(); next.pop_back(); const int a = (int)(i % (size_t)w), b = (int)(i / (size_t)w); if (!a || !b || a == w - 1 || b == h - 1) { open = true; break; } for (size_t to : {i - 1, i + 1, i - w, i + w}) if (!in[to] && !dark(to)) in[to] = 1, next.push_back(to); }
    if (open) return;
    for (int again = 0; again < 2; again++) { auto was = in; for (int b = 1; b < h - 1; b++) for (int a = 1; a < w - 1; a++) { const size_t i = (size_t)b * w + a; if (!was[i] && (was[i - 1] || was[i + 1] || was[i - w] || was[i + w]) && !dark(i)) in[i] = 1; } }
    for (int b = 0; b < h; b++) for (int a = 0; a < w; a++) if (const size_t i = (size_t)b * w + a; in[i]) { for (int c = 0; c < 3; c++) p.rgba[i * 4 + (size_t)c] = (unsigned char)(c == 0 ? 0xf6 : c == 1 ? 0xf3 : 0xec); put(i, std::clamp(0.92f + 0.16f * sinf(((float)a * 0.75f + (float)b * 0.66f) * 0.42f + 2 * sinf((float)b * 0.012f)) - 0.45f * king::tooth((float)a, (float)b), 0.0f, 1.0f)); }
  }
  bool onPaper() const { return flat && show.picture == "paper" && tool == "Draw"; }
  void bent() { if (!waits) return; if (show.pins.empty() || guessed) jointed(); else build(); } // drawn by hand: cut out now, with joints if it has none
  void keep() { before.push_back(show.print()); if (before.size() > 60) before.erase(before.begin()); }
  void save() { writeFile(path, show.print()), watch.changed(); }

  bool still() const { if (dancing || !fingers.empty()) return false; double most = 0; for (auto &p : puppet.parts) most = std::max({most, size(p.speed), fabs(p.spin) * 0.05}); return most < 0.004; }
  void draw() override {
    if (!warm) { warm = true, picture.open(Stage::SHADER, 3, [&] { stage.fresh = true, stage.fill(picture.compute); }, [&](float x, float y, uint32_t &) { return stage.at(x, y); }), stage.fresh = true; }
    const bool moving = !flat && !still(); if (moving) picture.passes = 0;
    const bool card = !onPaper() && picture.direct(canvas);
    if (card) {} else if (onPaper()) { together(canvas.height, [&](int y) { for (int x = 0; x < canvas.width; x++) { const float u = ((float)x + 0.5f - stage.left) / stage.zoom * (float)std::max(sheet.width, sheet.height), v = ((float)y + 0.5f - stage.top) / stage.zoom * (float)std::max(sheet.width, sheet.height); uint32_t &at = canvas.pixels[(size_t)y * canvas.width + x]; at = GROUND; if (u < 0 || v < 0 || u >= (float)sheet.width - 1 || v >= (float)sheet.height - 1) continue;
        const int i = (int)u, j = (int)v; const float a = u - (float)i, b = v - (float)j; const unsigned char *t = &sheet.rgba[((size_t)j * sheet.width + i) * 4], *s = t + sheet.width * 4; uint32_t c[3]; for (int n = 0; n < 3; n++) c[n] = (uint32_t)(((float)t[n] * (1 - a) + (float)t[n + 4] * a) * (1 - b) + ((float)s[n] * (1 - a) + (float)s[n + 4] * a) * b); at = 0xff000000u | c[2] << 16 | c[1] << 8 | c[0]; } }); }
    else picture.trace(canvas.width, canvas.height, moving, [&] { stage.fill(picture.compute); }, [&](float x, float y, uint32_t &) { return stage.at(x, y); }), picture.show(canvas);
    auto place = [&](double x, double y) { return V2{stage.left + (float)x * stage.zoom, stage.top + (float)y * stage.zoom}; };
    if (flat) for (size_t k = 1; k < puppet.parts.size(); k++) { const V2 o = place(puppet.parts[k].pin.x, puppet.parts[k].pin.y); canvas.disc(o, css(9), GROUND), canvas.disc(o, css(7), YELLOW); }
    if (flat) for (auto &[id, f] : fingers) if (f.pin >= 0 && f.moved) canvas.disc(f.at, css(11), GROUND), canvas.disc(f.at, css(9), YELLOW);
    if (stroke.size() > 1) { std::vector<V2> line; for (auto &p : stroke) line.push_back(place(p.first, p.second)); canvas.line(line, onPaper() ? stage.zoom * 0.0076f : css(4), tool == "Cut" ? RED : onPaper() ? rgb(ink) : YELLOW); }
    for (size_t i = 0; i < colours.size(); i++) { const Button &b = colours[i]; canvas.fill(b.x, b.y, b.w, b.h, rgb(INKS[i])), canvas.frame(b.x, b.y, b.w, b.h, INKS[i] == ink ? INK : GROUND, css(INKS[i] == ink ? 3 : 1)); }
    for (const Button &b : buttons) { const bool on = b.name == tool || b.name == "Play"; canvas.fill(b.x, b.y, b.w, b.h, on ? YELLOW : GROUND), canvas.frame(b.x, b.y, b.w, b.h, YELLOW, std::max(1.0f, roundf(canvas.scale))); const float s = css(15); canvas.text(b.x + (b.w - Canvas::textWidth(b.name, s)) / 2, b.y + (b.h - s) / 2, b.name, s, on ? GROUND : YELLOW); }
    std::string text = !said.empty() ? said : wrong.empty() ? hint() : wrong.substr(0, wrong.find('\n')); const float s = css(14); std::vector<std::string> lines{""}; std::istringstream words(text); for (std::string w; words >> w;) { if (!lines.back().empty() && Canvas::textWidth(lines.back() + " " + w, s) > (float)canvas.width - css(28)) lines.push_back(""); lines.back() += (lines.back().empty() ? "" : " ") + w; }
    if (!text.empty()) { float y = (float)canvas.height - css(8) - css(19) * (float)lines.size(); canvas.fill(0, y - css(6), (float)canvas.width, (float)canvas.height, GROUND, 0.85f); for (auto &l : lines) canvas.text(css(14), y, l, s, said.empty() && !wrong.empty() ? RED : INK), y += css(19); }
    if (card && !picture.put(canvas, moving, [&] { stage.fill(picture.compute); })) stage.fresh = stale = true;
  }
  std::string hint() const { return onPaper() ? (show.marks.empty() ? "Draw somebody: a head, a body, arms and legs, the lines touching." : "A tap inside a closed shape colours it. Then Play, or Cut out to give it joints.") : tool == "Draw" ? "Draw a line that is missing, or tap inside an open shape to fill it." : tool == "Cut" ? "Cut apart what should not hang together, right across it." : flat ? "It bends at the yellow dots: move one, tap one away, tap where one is missing. Then Play." : dancing ? "" : "Pull the red beads, or take it by a hand. Tap a limb where it should bend."; }

  bool tick(double time) override {
    clock += time; if (saidFor > 0 && (saidFor -= time) <= 0) said.clear(), stale = true;
    if (child > 0) { int status; if (waitpid(child, &status, WNOHANG) == child) { child = 0; if (WIFEXITED(status) && WEXITSTATUS(status) == 0) taken(); else say("No photo came."); } }
    if (watch.changed()) before.push_back(show.print()), load();
    if (flat) { if (picture.passes < 12) stale = true; return stale; }
    if (dancing && !show.dance.empty() && fingers.empty()) { const double at = clock * show.beat / 60; const size_t n = show.dance.size(), i = (size_t)at % n; const double part = at - floor(at); const Move &m = show.dance[i], &next = show.dance[(i + 1) % n];
      const double pulls[] = {m.arms, m.legs}; for (size_t c = 0; c < puppet.cords.size(); c++) { Cord &cord = puppet.cords[c]; const double pull = pulls[puppet.cords.size() == 1 && !cord.parts.empty() && puppet.parts[(size_t)cord.parts[0]].pin.y > puppet.parts[0].middle.y ? 1 : c]; cord.held = pull > 0 && part < 0.55, cord.to = puppet.parts[0].place(cord.rest) + P2{0, 0.075 * pull}; }
      const double ease = part * part * (3 - 2 * part); puppet.nail = home; swing = {(m.sway + (next.sway - m.sway) * ease) * 0.05, -0.045 * m.hop * sin(3.14159 * part)}; }
    else swing = swing * std::max(0.0, 1 - 5 * time);
    puppet.hung = home + swing; puppet.step(std::min(time, 0.05)), stage.pose(puppet);
    if (!still() || picture.passes < 12) stale = true;
    return stale || dancing || !fingers.empty();
  }
  P2 swing;

  void rest() { for (Part &p : puppet.parts) p.at = p.was = p.middle, p.turn = p.before = p.spin = 0, p.speed = {}; for (Cord &c : puppet.cords) c.held = false, c.pulled = 0; }
  bool jointed() { // a first guess, to be moved: false where it finds none
    show.pins.clear(), build(); for (P2 p : puppet.guess()) { const size_t had = puppet.parts.size(); puppet.joint(p); if (puppet.parts.size() > had) show.pins.push_back({p.x, p.y}); }
    save(), build(); return guessed = !show.pins.empty();
  }
  void lay(bool on) { flat = on, tool = "", stroke.clear(), fingers.clear(), puppet.grips.clear(); if (on) rest(), dancing = false; sized(), stage.pose(puppet), picture.passes = 0; }
  void taken() { keep(); show.picture = taking, show.pins.clear(), show.marks.clear(), shown.clear(), save(), load(), lay(true); if (wrong.empty()) say(jointed() ? "It could bend at the yellow dots: move one, tap one away, tap where one is missing. Then Play." : "Cut out. Tap where it should bend: shoulders, hips, neck. Then Play.", 12); }
  void press(const std::string &name) {
    if (name == "New") { keep(); const Show was = show; show = Show{}, show.picture = "paper", show.beat = was.beat, show.dance = was.dance, shown.clear(), save(), load(), lay(true), tool = "Draw", said.clear(); }
    if (name == "Photo" && !child) { char file[48]; snprintf(file, sizeof file, "photo-%ld", (long)time(nullptr)); taking = file; const std::string where = path.substr(0, path.rfind('/') + 1) + file; const char *args[] = {"upload", where.c_str(), nullptr}; if (posix_spawnp(&child, "upload", nullptr, nullptr, (char **)args, environ) != 0) child = 0, say("There is no upload here: put a picture in the file's `picture` line."); }
    if (name == "Draw" || name == "Cut") { const std::string was = tool; if (!flat) lay(true); tool = was == name ? "" : name; if (tool != "Draw") bent(); }
    if (name == "Undo") { if (before.empty()) say("Nothing to undo."); else { writeFile(path, before.back()), before.pop_back(), watch.changed(), load(); if (flat) rest(), stage.pose(puppet); } }
    if (name == "Play" || name == "Print") bent();
    if (name == "Play" && puppet.cut.share <= 0) { say("There is nobody on the paper yet."); return; }
    if (name == "Play") { lay(false), dancing = true, clock = 0; if (puppet.parts.size() < 2) say("I found no limbs: Draw or Cut lays it flat, then tap shoulders and hips.", 8); }
    if (name == "Dance") dancing = true, clock = 0;
    if (name == "Stop") { dancing = false; for (Cord &c : puppet.cords) c.held = false; }
    if (name == "Print") { Canvas page; float height; sheet::page(puppet, stage, page, height); const std::string out = path.substr(0, path.rfind('.')) + ".pdf"; pid_t to; const char *args[] = {"download", out.c_str(), nullptr};
      if (!writeFile(out, sheet::pdf(page))) say("Could not write " + out); else posix_spawnp(&to, "download", nullptr, nullptr, (char **)args, environ), say("One sheet of A4: cut out, pin, string. " + out); }
    sized();
  }
  void pin(P2 at, int part) { // sets one, or takes out the one that is there
    keep(), guessed = false; for (size_t i = 0; i < show.pins.size(); i++) if (hypot(show.pins[i].first - at.x, show.pins[i].second - at.y) < css(22) / stage.zoom) { show.pins.erase(show.pins.begin() + (long)i), save(), build(); return; }
    (void)part; const size_t had = puppet.parts.size(); show.pins.push_back({at.x, at.y}), build(); if (puppet.parts.size() == had) show.pins.pop_back(), before.pop_back(), wrong.clear(), build(), say("Nothing comes off there: tap where a limb begins."); else save();
  }
  float pinAway(size_t i, V2 at) const { // from the dot it made, or else from where it was put
    P2 p{show.pins[i].first, show.pins[i].second}; double near = 0.06; for (size_t k = 1; k < puppet.parts.size(); k++) if (const double d = size(puppet.parts[k].pin - P2{show.pins[i].first, show.pins[i].second}); d < near) near = d, p = puppet.parts[k].pin;
    return std::min(hypotf(stage.left + (float)p.x * stage.zoom - at.x, stage.top + (float)p.y * stage.zoom - at.y), hypotf(stage.left + (float)show.pins[i].first * stage.zoom - at.x, stage.top + (float)show.pins[i].second * stage.zoom - at.y)); }
  int under(V2 at, P2 &drawn) const { const P2 q = drawnAt(at); const auto order = puppet.order(); int found = -1; float near = css(12) / stage.zoom; for (int k = 0; k < stage.parts; k++) { const V2 d = stage.drawn(k, (float)q.x, (float)q.y); if (const float e = stage.edge(k, d.x, d.y); e < near) { near = std::min(e, 0.0f), found = order[(size_t)k], drawn = {d.x, d.y}; if (e < 0) break; } } return found; }
  void touch(int id, char phase, V2 at) override {
    if (phase == 'd') {
      for (const Button &b : buttons) if (at.x >= b.x && at.x < b.x + b.w && at.y >= b.y && at.y < b.y + b.h + css(6)) return press(b.name);
      for (size_t i = 0; i < colours.size(); i++) if (const Button &b = colours[i]; at.x >= b.x && at.x < b.x + b.w && at.y >= b.y && at.y < b.y + b.h) { ink = INKS[i], stale = true; return; }
      Finger f{at, at, clock}; const P2 q = drawnAt(at);
      if (flat && !tool.empty()) { const double u = puppet.unit(); if (q.x < 0 || q.y < 0 || q.x * u > puppet.cut.width || q.y * u > puppet.cut.height) return; stroke = {{q.x, q.y}}; }
      else if (!flat) {
        float near = css(40); for (size_t c = 0; c < puppet.cords.size(); c++) { const P2 b = puppet.cords[c].bead; const float d = hypotf(stage.left + (float)b.x * stage.zoom - at.x, stage.top + (float)b.y * stage.zoom - at.y); if (d < near) near = d, f.cord = (int)c; }
        if (dancing) { dancing = false; for (Cord &c : puppet.cords) c.held = false; sized(); }
        if (f.cord >= 0) puppet.cords[(size_t)f.cord].held = true, puppet.cords[(size_t)f.cord].to = q; else f.part = under(at, f.drawn);
      } else { f.part = under(at, f.drawn); float near = css(24); for (size_t i = 0; i < show.pins.size(); i++) if (const float d = pinAway(i, at); d < near) near = d, f.pin = (int)i; }
      fingers[id] = f, stale = true;
    } else if (auto found = fingers.find(id); found != fingers.end()) {
      Finger &f = found->second; f.at = at; const P2 q = drawnAt(at); if (length(at - f.from) > css(8)) f.moved = true;
      if (phase == 'm') {
        if (flat && !tool.empty()) { if (!stroke.empty() && hypot(stroke.back().first - q.x, stroke.back().second - q.y) > 0.004) stroke.push_back({q.x, q.y}); }
        else if (f.cord >= 0) puppet.cords[(size_t)f.cord].to = q;
        else if (f.part >= 0 && f.moved && !flat) puppet.grips[(uint32_t)id] = {f.part, f.drawn, q};
      } else {
        const Finger was = f; fingers.erase(found), puppet.grips.erase((uint32_t)id); if (was.cord >= 0) puppet.cords[(size_t)was.cord].held = false;
        if (flat && !tool.empty()) { keep(); const size_t had = show.marks.size(); if (stroke.size() > 1) show.marks.push_back({tool == "Cut" ? 'c' : 'l', stroke, ink}); else if (tool == "Draw" && !stroke.empty()) show.marks.push_back({'f', stroke, ink}); else before.pop_back();
          stroke.clear(); if (onPaper() && show.marks.size() > had) colour(sheet, show.marks.back()), waits = true, save(); else if (guessed) jointed(); else save(), build(); }
        else if (flat && was.pin >= 0) { keep(), guessed = false; if (was.moved) show.pins[(size_t)was.pin] = {q.x, q.y}; else show.pins.erase(show.pins.begin() + was.pin); save(), build(); if (was.moved && puppet.parts.size() < show.pins.size() + 1) press("Undo"), say("Nothing comes off there."); }
        else if (!was.moved && was.part >= 0 && clock - was.since < 0.4) pin(was.drawn, was.part);
      }
      stale = true;
    }
  }
  void key(const std::string &name) override { if (name == " ") press(flat ? "Play" : dancing ? "Stop" : "Dance"); if (name == "u") press("Undo"); }
};

static int usage() { return fputs("jumping-jack [FILE] | joints FILE | check FILE | picture FILE OUT.png [SECONDS] | sheet FILE OUT.pdf | time FILE WIDTH HEIGHT\n", stderr), 2; }
int main(int count, char **args) {
  const std::string first = count > 1 ? args[1] : ""; static Jack jack;
  if (first == "check" || first == "picture" || first == "sheet" || first == "time" || first == "joints") {
    if (count < (first == "check" || first == "joints" ? 3 : first == "time" ? 5 : 4)) return usage();
    jack.path = args[2]; if (readFile(jack.path).empty()) return fprintf(stderr, "jumping-jack: cannot read %s\n", args[2]), 1;
    jack.canvas.size(900, 1100), jack.load(), jack.sized(), jack.watch.path = jack.path, jack.watch.changed(); fputs(jack.wrong.c_str(), stderr);
    if (first == "joints") jack.jointed();
    if (first == "check" || first == "joints") { for (size_t i = 0; i < jack.puppet.parts.size(); i++) { const Part &p = jack.puppet.parts[i]; if (i) printf("limb %c on %s, pin %.0f %.0f%s\n", (char)('A' + i - 1), p.parent ? std::string(1, (char)('A' + p.parent - 1)).c_str() : "the body", p.pin.x * 1000, p.pin.y * 1000, p.stiff ? ", stiff" : ""); else printf("body about %.0f %.0f\n", p.middle.x * 1000, p.middle.y * 1000); } printf("%zu strings, %zu steps at %g a minute\n", jack.puppet.cords.size(), jack.show.dance.size(), jack.show.beat); return !jack.wrong.empty(); }
    if (first == "time") {
      double began = now(); jack.build(); printf("cut out of %d by %d points in %.0f ms; ", jack.photo.width, jack.photo.height, (now() - began) * 1000);
      jack.canvas.size(atoi(args[3]), atoi(args[4])), jack.sized(), jack.dancing = true; began = now(); for (int i = 0; i < 60; i++) jack.tick(1 / 60.0); printf("a step %.2f ms; ", (now() - began) * 1000 / 60);
      for (int i = 0; i < 20; i++) jack.draw(); began = now(); for (int i = 0; i < 30; i++) jack.draw(); return printf("a frame of the dance %.1f ms, %s, at every %d. point\n", (now() - began) * 1000 / 30, jack.picture.compute.well() ? "on the graphics card" : "on the processors", jack.picture.by), 0;
    }
    if (first == "sheet") { Canvas page; float height; sheet::page(jack.puppet, jack.stage, page, height); if (height <= 0) return fputs("it does not fit A4\n", stderr), 1; const std::string out = args[3]; if (out.size() > 4 && out.compare(out.size() - 4, 4, ".png") == 0) return writePng(out, page.pixels.data(), page.width, page.height) ? 0 : 1; return writeFile(out, sheet::pdf(page)) ? 0 : (perror(args[3]), 1); }
    const double until = count > 4 ? atof(args[4]) : 0; jack.dancing = until > 0; for (double t = 0; t < (until > 0 ? until : 4); t += 1 / 60.0) jack.tick(1 / 60.0);
    jack.dancing = false, jack.picture.passes = 0; for (int i = 0; i < 6; i++) jack.picture.trace(900, 1100, false, [] {}, [&](float x, float y, uint32_t &) { return jack.stage.at(x, y); }); jack.picture.show(jack.canvas); return writePng(args[3], jack.canvas.pixels.data(), 900, 1100) ? 0 : 1;
  }
  if (!first.empty() && first[0] == '-') return usage();
  jack.path = first.empty() ? "puppet.txt" : first; if (jack.path.find('/') == std::string::npos) jack.path = "./" + jack.path;
  if (access(jack.path.c_str(), F_OK) != 0 && !writeFile(jack.path, example().print())) return perror(jack.path.c_str()), 1;
  jack.watch.path = jack.path, jack.watch.changed(), jack.load(); return bench::run(jack, "Jumping jack", 900, 1000);
}
