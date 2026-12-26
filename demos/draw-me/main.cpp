// draw-me: a language model on the visitor's graphics card writes six small programs at once. Dolly compiles each as its
// lines come, and each draws a moving picture. A program begins with the light, the sky, the land and the season the model
// chose: the six begin with its six likeliest words for the light. Touch one, and it keeps its light and goes on under six
// skies, and so on; or touch any word, and its six likeliest words go on there.
//     draw-me MODELS RECORDING     MODELS: a line "NAME PACKAGE FILE MEGABYTES" each, the smallest first
#include "pictures.hpp"
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <memory>
#include <set>
#include <spawn.h>
#include <sstream>
#include <sys/wait.h>
using namespace bench;
extern char **environ;

// A program of its own beside this one: lines in, lines out.
struct Child {
  pid_t pid = -1; int in = -1, out = -1; std::string got; int code = -1;
  bool start(const std::vector<std::string> &words) {
    stop(); int to[2], from[2]; if (pipe(to) || pipe(from)) return false;
    for (int own : {to[1], from[0]}) fcntl(own, F_SETFD, FD_CLOEXEC); fcntl(from[0], F_SETFL, O_NONBLOCK);
    posix_spawn_file_actions_t files; posix_spawn_file_actions_init(&files);
    posix_spawn_file_actions_adddup2(&files, to[0], 0), posix_spawn_file_actions_adddup2(&files, from[1], 1), posix_spawn_file_actions_adddup2(&files, from[1], 2);
    posix_spawn_file_actions_addclose(&files, to[0]), posix_spawn_file_actions_addclose(&files, from[1]);
    std::vector<char *> argv; for (auto &w : words) argv.push_back(const_cast<char *>(w.c_str())); argv.push_back(nullptr);
    const bool good = posix_spawnp(&pid, argv[0], &files, nullptr, argv.data(), environ) == 0; posix_spawn_file_actions_destroy(&files);
    close(to[0]), close(from[1]), in = to[1], out = from[0], got.clear(), code = -1; if (!good) pid = -1; return good;
  }
  void say(const std::string &line) { if (in >= 0 && write(in, line.data(), line.size()) < 0) {} }
  void take() { char part[65536]; for (ssize_t n; out >= 0 && (n = read(out, part, sizeof part)) > 0;) got.append(part, (size_t)n); }
  bool line(std::string &to) { size_t end = got.find('\n'); if (end == std::string::npos) take(), end = got.find('\n'); if (end == std::string::npos) return false; to = got.substr(0, end), got.erase(0, end + 1); return true; }
  bool ended() { int status; if (pid > 0 && waitpid(pid, &status, WNOHANG) == pid) take(), code = WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status), pid = -1; return pid < 0; }
  void stop() { if (pid > 0) { kill(pid, SIGKILL); waitpid(pid, nullptr, 0); pid = -1; } if (in >= 0) close(in); if (out >= 0) close(out); in = out = -1; }
  ~Child() { stop(); }
};

static std::string plain(const std::string &text) { std::string out; for (size_t i = 0; i < text.size(); i++) { if (text[i] != '%') out += text[i]; else if (i + 2 < text.size()) out += (char)strtol(text.substr(i + 1, 2).c_str(), nullptr, 16), i += 2; } return out; }
static std::string escaped(const std::string &text) { std::string out; for (unsigned char c : text) { char code[4]; if (c > 32 && c != '%' && c != 127) out += (char)c; else snprintf(code, sizeof code, "%%%02x", c), out += code; } return out.empty() ? "%" : out; }
static std::string number(double v, int after = 0) { char text[32]; snprintf(text, sizeof text, "%.*f", after, v); return text; }

struct Likely { int id; float p; std::string text; };
struct Word { float ms, p; int id; std::string text; std::vector<Likely> could; };
struct Model { std::string name, url, sha256, file; double bytes; std::string size() const { return std::to_string((int)lround(bytes / 1e6)) + " MB"; } };
struct Box { float x = 0, y = 0, w = 0, h = 0; bool has(V2 p) const { return p.x >= x && p.y >= y && p.x < x + w && p.y < y + h; } };

constexpr int WIDTH = 6, COMPILERS = 3, KEPT = 5; // answers at once; compilers at once; earlier choices whose programs go on
static const char *BEGIN = "```c\nvoid picture(float t) {\n    from(\"", *ROOM = "/tmp/draw-me";
static const std::vector<std::string> WISHES = {"a dragon over the mountains", "an owl in the forest at night", "northern lights", "a castle in a storm", "a campfire in the snow"};

// A program the model wrote, at work: it is asked what is in its picture at a time, and says the scene.
struct Program {
  Child child; std::string path; double asked = 0, said = 0; bool moves = false; // moves: its scene is another one at another time
  bool start(const std::string &program, const std::string &name) { path = program; return child.start({path, name}); }
  // A scene that stays the same is asked for four times a second: the drawing keeps the time.
  bool due() const { return !asked && (moves || now() - said > 0.25); }
  void ask(double t) { asked = now(), child.say(number(t, 3) + "\n"); }
  bool answered(drawn::Scene &scene) {
    std::string said; if (!asked || !child.line(said) || said.size() != 2 * sizeof scene) return false; asked = 0, this->said = now();
    drawn::Scene next; for (size_t i = 0; i < sizeof next; i++) ((unsigned char *)&next)[i] = (unsigned char)strtoul(said.substr(2 * i, 2).c_str(), nullptr, 16);
    next.time = scene.time, next.rose = scene.rose, moves = memcmp(&next, &scene, sizeof next) != 0, scene = next; return true;
  }
  bool stuck() const { return asked && now() - asked > 5; }
};

// What the model was asked about the names it wrote that nothing here draws: how such an animal looks, in its own words.
// "" is not answered yet, "-" is no animal. animal() in things.cpp draws from the words.
struct Looks {
  std::map<std::string, std::string> known; std::vector<std::string> wanted, asked; std::string header; // asked: what the person's words name, as a program calls it; header: things.h
  bool draws(const std::string &name) const { const auto it = known.find(name); return it != known.end() && it->second != "-"; }
  void want(const std::string &name) { known[name] = "", wanted.push_back(name); }
  std::string defines(const std::string &code) const { std::string out; for (auto &[name, words] : known) if (words != "-" && code.find(name + "(") != std::string::npos) out += "#define " + name + "(...) (" + (isAsked(name) ? "asked(\"animal\"), " : "") + "animalAs(\"" + words + (forgets(name, words) ? ", hump" : "") + "\", ##__VA_ARGS__))\n";
    for (auto &name : asked) if (header.find("void " + name + "(") != std::string::npos) out += "#define " + name + "(...) (asked(\"" + name + "\"), " + name + "(__VA_ARGS__))\n"; return out; }
  bool isAsked(const std::string &name) const { return std::find(asked.begin(), asked.end(), name) != asked.end(); }
  // A camel is not known without its hump, and the model forgets it: added here, and the page says so.
  static bool forgets(const std::string &name, const std::string &words) { return (name == "camel" || name == "dromedary") && words.find("hump") == std::string::npos; }
  // Asked what a night looks like, the model describes an animal: a time of the day is none.
  static bool isTime(const std::string &name) { return std::string(" night day dawn morning noon evening dusk sunset sunrise midnight twilight ").find(" " + name + " ") != std::string::npos; }
  // What stands under the line that calls NAME.
  std::string told(const std::string &line) const {
    for (auto &[name, words] : known) if (words != "-") if (const size_t at = line.find(name + "("); at != std::string::npos && (at == 0 || !isalpha((unsigned char)line[at - 1]))) return words.empty() ? "// asking the model how " + a(name) + " looks" : "// its words for " + a(name) + ": " + words + (forgets(name, words) ? ". The hump was added by hand" : "") + ". Drawn from them by hand-written code."; return "";
  }
  static std::string a(const std::string &name) { return (name.back() == 's' ? "" : strchr("aeiou", name[0]) ? "an " : "a ") + name; }
};
static Looks looks;

// The things that TEXT names, "a cat and a dog under the stars": of each part between "and" the last word before "in", "over"
// and the like; then the places that can be drawn, "in the desert". HEADER is things.h: a thing it has is called by its name there, any other in the singular. A time of day is no thing.
static std::vector<std::string> namedIn(const std::string &text, const std::string &header) {
  std::map<std::string, std::string> has; std::istringstream lines(header); for (std::string l; std::getline(lines, l);) { char name[64], is[64]; if (sscanf(l.c_str(), "#define %63[a-z] %63[a-z]", name, is) == 2) has[name] = is; else if (sscanf(l.c_str(), "void %63[a-z](", name) == 1) has[name] = name; }
  const auto among = [](const std::string &word, const char *words) { return strstr(words, (" " + word + " ").c_str()) != nullptr; };
  std::string low; for (unsigned char c : text) if (c > 127) return {}; else low += c == ',' || c == '&' || c == '.' ? " and " : c == '-' || c == '\'' ? "" : isalpha(c) ? std::string(1, (char)tolower(c)) : " ";
  std::vector<std::string> all, places, part; bool past = false; std::istringstream in(low + " and");
  for (std::string word; in >> word;) {
    if (among(word, " of ") && !part.empty() && among(part.back(), " picture painting drawing photo image view scene pair group couple flock herd pack ")) { part.clear(); continue; }
    if (!among(word, " and with ")) { past |= among(word, " in on at over under by near above below behind beside between through across along around from to of into before after during against inside outside next like while when where who that which is are was called named made for as "); if (!past) part.push_back(word); else if (has.count(word) && !among(word, " window glass storm lights village town city from sky animal asked ")) places.push_back(has[word]); continue; }
    past = false; const bool one = !part.empty() && among(part[0], " a an one my the "); if (one) part.erase(part.begin());
    // "a cat sits", "a cat playing": the thing stands before what it does.
    while (part.size() > 1 && !has.count(part.back())) { const std::string &last = part.back(); const auto ends = [&](const char *with) { const size_t n = strlen(with); return last.size() > n && !last.compare(last.size() - n, n, with); }; if ((ends("ing") && !among(last, " evening morning spring lightning building painting drawing king ring wing wedding ")) || ends("ly") || (one && ends("s") && !ends("ss") && !ends("us") && !ends("is"))) part.pop_back(); else break; }
    std::string name = part.empty() ? "" : part.back(); part.clear(); if (name.size() < 2 || among(name, " night day evening morning dawn dusk noon midnight sunset sunrise twilight winter summer autumn spring storm weather sky landscape scene picture something anything nothing it me you world place asked animal from ")) continue;
    if (has.count(name)) name = has[name]; else { const auto ends = [&](const char *with, size_t cut, const char *put) { const size_t n = strlen(with); if (name.size() <= n + 1 || name.compare(name.size() - n, n, with)) return false; name = name.substr(0, name.size() - cut) + put; return true; }; ends("ss", 0, "") || ends("us", 0, "") || ends("is", 0, "") || ends("ies", 3, "y") || ends("lves", 3, "f") || ends("xes", 2, "") || ends("ches", 2, "") || ends("shes", 2, "") || ends("s", 1, ""); if (has.count(name)) name = has[name]; }
    if (all.size() < 2 && std::find(all.begin(), all.end(), name) == all.end()) all.push_back(name);
  }
  for (auto &name : places) if (all.size() < 3 && std::find(all.begin(), all.end(), name) == all.end()) all.push_back(name);
  return all;
}

// One answer, the program of it that runs, and the newer one that takes its place without a stop: the clock is everybody's.
struct World {
  std::vector<Word> words; int stem = 0; bool ended = false; std::string path, name, trouble; // the first STEM words are its parent's; the library varies its places by the name
  Child cc; int builds = 0; size_t built = 0; bool whole = false, again = false; std::string building; // built: the words in the newest build
  std::map<int, std::string> struck; // the lines the compiler refused, the function's first is 1, and why: they are left out, and the rest is built
  std::unique_ptr<Program> runs, next; drawn::Scene scene; bool drawable = false;

  std::string text(size_t many) const { std::string all; for (size_t i = 0; i < many; i++) all += words[i].text; return all.substr(0, all.find("```")); }

  // What is written, as a function: all of it, or, until its last brace is there, its whole lines with their open braces
  // closed, once there is a sky. So the picture comes with the lines.
  std::string source(size_t many) const {
    const std::string all = text(many); const size_t end = all.rfind('\n'); int deep = 1; for (char c : all) if ((deep += c == '{' ? 1 : c == '}' ? -1 : 0) == 0) return all;
    if (end == std::string::npos) return ""; const std::string body = all.substr(0, end + 1); deep = 1; bool open = false; std::istringstream in(body);
    for (std::string line; std::getline(in, line);) { if (const size_t note = line.find("//"); note != std::string::npos) line.erase(note); for (char c : line) deep += c == '{' ? 1 : c == '}' ? -1 : 0; if (const size_t last = line.find_last_not_of(" \t"); last != std::string::npos) open = !strchr(";{}", line[last]); }
    return deep < 1 || open || body.find("sky(") == std::string::npos ? "" : body + std::string((size_t)deep, '}') + "\n";
  }
  bool wantsBuild(bool first) const { return cc.pid <= 0 && (again || (!whole && trouble.empty() && words.size() > built && (ended || (built == 0 && stem && first) || (words.size() > (size_t)stem && words.back().text.find('\n') != std::string::npos)))); }
  // What stays of the parent is built once, by the first of the six, and each begins with that program.
  void beginAs(const World &first, double t) {
    if (runs || next || !first.runs || first.built > (size_t)stem || !stem) return; next = std::make_unique<Program>(); if (next->start(first.runs->path, name)) next->ask(t); else next.reset();
  }
  void build() {
    const bool common = !built && stem; if (!again) built = common ? (size_t)stem : words.size(); again = false;
    std::string body = source(built); if (body.empty()) { if (ended && built == words.size()) trouble = "nothing was written"; return; }
    std::istringstream in(BEGIN + 5 + body); std::string code; int n = 0; for (std::string line; std::getline(in, line);) code += (struck.count(++n) ? "" : line) + "\n";
    whole = ended && built == words.size(), building = path + "-" + std::to_string(builds++), writeFile(building + ".cpp", "#include <things.h>\n" + looks.defines(code) + "#line 1 \"picture\"\n" + code);
    if (!cc.start({"c++", "-O0", "-w", "-I/usr/share/draw-me", building + ".cpp", "/usr/lib/draw-me/things.o", "-lm", "-o", building})) trouble = "there is no compiler here";
  }
  // The name in the compiler's WHY that nothing here draws, or "".
  static std::string missing(const std::string &why) {
    const size_t from = why.find('\''), to = from == std::string::npos ? from : why.find('\'', from + 1); if (to == std::string::npos || (why.find("undeclared") == std::string::npos && why.find("not declared") == std::string::npos)) return "";
    return why.substr(from + 1, to - from - 1);
  }
  // The word shown when none is touched: the newest, and of a finished program the last that names something.
  int latest() const {
    int at = (int)words.size() - 1; if (!ended) return at;
    while (at > 0 && std::none_of(words[(size_t)at].text.begin(), words[(size_t)at].text.end(), [](unsigned char c) { return isalpha(c); })) at--; return at;
  }
  // Follows its compiler and its programs. Whether there is something new to draw.
  bool follow(double t) {
    if (cc.pid > 0 && cc.ended()) {
      if (cc.code == 0) { next = std::make_unique<Program>(); if (next->start(building, name)) next->ask(t); else next.reset(); }
      else {
        std::istringstream in(cc.got); int line = 0; std::string why = "it does not compile"; for (std::string said; !line && std::getline(in, said);) if (const size_t at = said.find("error: "); at != std::string::npos) { why = said.substr(at + 7); if (sscanf(said.c_str(), "picture:%d:", &line) != 1) break; }
        const std::string name = missing(why); if (line > 1 && !name.empty() && !looks.known.count(name) && text(words.size()).find(name + "(") != std::string::npos) Looks::isTime(name) ? (void)(looks.known[name] = "-") : looks.want(name);
        if (looks.draws(name) && readFile(building + ".cpp").find("#define " + name + "(") == std::string::npos) again = true;
        else if (line > 1 && struck.size() < 8 && struck.insert({line, name.empty() ? "the compiler refuses this" : Looks::isTime(name) ? "only sky() draws " + Looks::a(name) : "nothing here draws " + Looks::a(name) + " yet"}).second) again = true; else if (whole) trouble = why;
      }
    }
    const bool waited = drawable && scene.animalCount > 0 && scene.animals[1].w < 0; if (next && next->answered(scene)) { if (waited && scene.animals[1].w >= 0) scene.rose = (float)t; return drawable = true, runs = std::move(next), true; }
    if (next && (next->stuck() || next->child.ended())) { next.reset(); if (whole && !runs) trouble = "its picture takes too long"; }
    if (!runs) return false;
    const bool fresh = runs->answered(scene);
    if (runs->stuck()) { runs.reset(); return false; }
    if (runs->due()) runs->ask(t);
    return fresh;
  }
  // The choice that word AT is the first word of, such as "sky", or nothing: what stands in quotes. The place's own name is in BEGIN.
  std::string choice(int at) const {
    if (at == 0) return "from"; const std::string before = text((size_t)at); if (before.size() < 3 || before.compare(before.size() - 2, 2, "(\"") != 0) return "";
    size_t start = before.size() - 2; while (start && isalpha((unsigned char)before[start - 1])) start--; return before.substr(start, before.size() - 2 - start);
  }
  // The thing whose name word AT is a part of, where it is called.
  std::string called(int at) const {
    const std::string all = text(words.size()); size_t from = text((size_t)at).size(), to = from; while (from < all.size() && isspace((unsigned char)all[from])) from++; to = from;
    while (from && isalpha((unsigned char)all[from - 1])) from--; while (to < all.size() && isalpha((unsigned char)all[to])) to++; return to > from && to < all.size() && all[to] == '(' ? all.substr(from, to - from) : "";
  }
  // Where a touch goes on: the next choice, which everything after it follows from. After the last, the name of a thing,
  // the one where the model wavered most, and the more is still to come the better.
  int wavered() const {
    for (int i = stem + 1; i < (int)words.size(); i++) if (choice(i) == "sky") return i;
    int best = -1; float most = 0; const int all = (int)words.size();
    for (int i = 1; i < all; i++) if (const Word &w = words[(size_t)i]; w.could.size() >= (size_t)WIDTH && i != stem && !called(i).empty() && !looks.isAsked(called(i)) && isalpha((unsigned char)w.text[w.text.find_first_not_of(" \n") == std::string::npos ? 0 : w.text.find_first_not_of(" \n")])) { const float k = w.could[WIDTH - 1].p * (1 - 0.7f * (float)i / (float)all) * (i > stem ? 1 : 0.2f); if (k > most) most = k, best = i; }
    return best;
  }
};
using Worlds = std::vector<std::shared_ptr<World>>;

struct NextWord : App {
  // A recording plays from the first moment, until the visitor's own model writes.
  enum State { RECORDED, FETCHING, WAKING, LIVE, FAILED } state = RECORDED;
  struct Line { double at; std::string text; }; std::vector<Line> tape; std::string tapeFrom; size_t tapeAt = 0; double tapeClock = 0;
  std::vector<Model> models; int chosen = -1; Child fetch, model, check; bool able = false, checked = false; float woken = 0; std::string trouble, card, wish = WISHES[0], mine = WISHES[0], typed; bool own = false, editing = false; double come = 0, whole = 0; unsigned seed = 1; int made = 0; // wish: what the six shown are of, a recording's too; mine: the visitor's, own: once it was entered, editing: the field was touched; come, whole: megabytes
  struct Step { Worlds worlds; int taken = -1; }; std::vector<Step> path; // the tree: six at a time, and which of them was gone on from
  int shown = 0, held = -1; double drew = 0; Watch ended{std::string(ROOM) + "/ended", "none"}; bool lost = false, checking = false; std::string list; std::string things, opened; double clock = 0; bool writing = false; int owed = 0; std::string asking, answer[2]; float sure0 = 0; bool cut = false; FILE *session = nullptr; double begun = 0; // lost: the page says that the browser ended it last time, while the model was loaded; shown: whose words are read; held: the word looked at
  bool told = false; Box code{}, likely{}, numbers{}, trail{}, field{}, act{}; std::vector<Box> tiles; std::vector<std::pair<Box, std::function<void()>>> buttons; std::vector<std::pair<Box, int>> places;
  V2 down{}; float trailed = 100, scroll = 0, scrolled = 0; bool dragged = false, wide = true;

  Pictures pictures; int noted = -1; bool fresh = true; // fresh: the writing changed, not the pictures alone
  void changed() { stale = fresh = true; }

  bool live() const { return state == LIVE; }
  bool busy() const { return state == WAKING || (writing && live()); } // a model has the card
  Worlds none; Worlds &worlds() { return path.empty() ? none : path.back().worlds; }
  World *looked() { return shown < (int)worlds().size() ? worlds()[(size_t)shown].get() : nullptr; }
  void note(const std::string &line) { if (session) fprintf(session, "%.0f %s\n", (now() - begun) * 1000, line.c_str()), fflush(session); }

  // ---- The tree ----
  void grow(const std::vector<Word> &stem, const std::map<int, std::string> &struck = {}, const std::string &name = "") {
    int line = 2; for (auto &w : stem) line += (int)std::count(w.text.begin(), w.text.end(), '\n'); // where the first new word stands
    Step next; for (int i = 0; i < WIDTH; i++) { auto w = std::make_shared<World>(); w->words = stem, w->stem = (int)stem.size(), w->path = std::string(ROOM) + "/w" + std::to_string(made++), w->name = name.empty() ? wish + "/" + std::to_string(i) : name, w->struck.insert(struck.begin(), struck.lower_bound(line)); next.worlds.push_back(w); }
    path.push_back(std::move(next)), held = -1, opened.clear(), scroll = 0, writing = true, owed++, changed();
  }
  // The things that belong to a weather or a light are offered when the wish can mean them: a small model takes snow and the
  // moon at every hour if it may. What it was not offered it can still write, and then it stands.
  static std::string offered(const std::string &ask, const std::string &wish) {
    const auto says = [&](const char *words) { std::string low; for (char c : wish) low += (char)tolower((unsigned char)c); std::istringstream in(words); for (std::string w; in >> w;) if (low.find(w) != std::string::npos) return true; return false; };
    const bool dark = says("night moon star aurora northern galaxy midnight dark"), bright = says("day dawn morning noon sun summer evening bright"); std::set<std::string> without;
    if (!says("snow winter cold ice icy frost frozen christmas ski arctic")) without.insert("snow"); if (!says("rain storm wet thunder shower drizzle")) without.insert("rain");
    if (says("desert sahara dune")) without.insert("sea"), without.insert("boat"); if (bright && !dark) without.insert("moon"), without.insert("stars"); if (dark && !bright) without.insert("sun");
    std::istringstream in(ask); std::string out; for (std::string line; std::getline(in, line);) { const size_t first = line.find_first_not_of(' '), end = line.find('('); if (first == std::string::npos || end == std::string::npos || !without.count(line.substr(first, end - first))) out += line + "\n"; } return out;
  }
  void begin() {
    path.clear(), shown = 0; if (!live()) owed = 0, asking.clear(), looks = {}; looks.header = readFile("/usr/share/draw-me/things.h"), looks.asked = namedIn(wish, looks.header); grow({}); note("begin " + escaped(wish)); if (!live()) return;
    // What it is asked: the parts of ask.txt in turn, the visitor's and its own, and the wish after the last.
    std::string ask = offered(readFile("/usr/share/draw-me/ask.txt"), wish), all = "new\n"; while (!ask.empty() && ask.back() == '\n') ask.pop_back(); ask += " " + wish;
    all += turns(ask); std::string must; for (auto &name : looks.asked) must += " " + name; model.say(all + "begin " + escaped(BEGIN) + (must.empty() ? "" : "\nmust" + must) + "\nwrite " + std::to_string(WIDTH) + " " + std::to_string(seed) + " 0.5 120 " + escaped("```") + "\n"), seed += 100;
  }
  // The answers go on from world B, its first AT words kept: the likeliest word for that place in the first one, and so on.
  void fork(int b, int at) {
    if (b < 0 || b >= (int)worlds().size()) return; const World &from = *worlds()[(size_t)b]; if (at < 0) at = from.wavered(); if (at < 0 || at >= (int)from.words.size()) return;
    for (auto &w : worlds()) w->cc.stop(); note("fork " + std::to_string(b) + " " + std::to_string(at));
    const std::vector<Word> stem(from.words.begin(), from.words.begin() + at); const auto struck = from.struck; const auto name = from.name; path.back().taken = b, shown = 0; grow(stem, struck, at ? name : ""); if (!live()) return;
    std::string line = "fork " + std::to_string(WIDTH); for (auto &w : stem) line += " " + std::to_string(w.id); model.say(line + "\n");
  }
  void back(size_t to) { if (live()) model.say("stop\n"); path.resize(to + 1), path.back().taken = -1, shown = 0, held = -1, changed(); }

  // Between two pictures: how does a thing look that it wrote and nothing here draws? Two answers, their first words its two
  // likeliest. That it is no animal counts only when it is fairly sure: it says so of a dragon too, at 12 %.
  void askLooks() {
    if (!live()) { // a recording has its answers with it
      for (auto &name : std::exchange(looks.wanted, {})) if (std::none_of(tape.begin(), tape.end(), [&](const Line &l) { return l.text == "look " + name; })) learn(name, "-");
      return;
    }
    if (owed || !asking.empty() || looks.wanted.empty()) return; asking = looks.wanted.front(), looks.wanted.erase(looks.wanted.begin()), note("look " + asking), answer[0].clear(), answer[1].clear(), owed++, writing = true;
    std::string ask = readFile("/usr/share/draw-me/looks.txt"), all = "aside\nnew\n"; while (!ask.empty() && ask.back() == '\n') ask.pop_back(); ask += " " + Looks::a(asking); all += turns(ask); model.say(all + "begin %\nwrite 2 1 0 40 " + escaped("\n") + "\n");
  }
  void learn(const std::string &name, const std::string &words) {
    std::string is; for (char c : words) if (isalnum((unsigned char)c) || c == ' ' || c == ',' || c == '-') is += c; while (!is.empty() && is.back() == ' ') is.pop_back(); looks.known[name] = is.empty() ? "-" : is;
    for (auto &w : worlds()) if (w->text(w->words.size()).find(name + "(") != std::string::npos && w->built) w->again = true; changed();
  }
  void answered(bool all) {
    const std::string name = std::exchange(asking, ""); if (!all) { looks.wanted.push_back(name); return; } // a hand came between: later
    const bool none = answer[0].find("not an") != std::string::npos; learn(name, none && sure0 >= 0.22f ? "-" : answer[none].find("not an") != std::string::npos ? "-" : answer[none]);
  }
  static std::string turns(const std::string &ask) { std::string all; for (size_t at = 0, turn = 0; at < ask.size(); turn++) { const size_t end = std::min(ask.find("\n====\n", at), ask.size()); all += (turn % 2 ? "assistant " : "user ") + escaped(ask.substr(at, end - at)) + "\n", at = end + 6; } return all; }

  // ---- What the model says ----
  void hear(const std::string &line) {
    std::istringstream in(line); std::string what, t; in >> what; size_t b = 0;
    if (what == "loading") in >> woken, changed();
    else if (what == "ready") in >> card, state = LIVE, owed = 0, asking.clear(), wish = mine, begin();
    else if (what == "look") in >> asking, owed++, answer[0].clear(), answer[1].clear();
    else if (!asking.empty() && (what == "word" || what == "end")) {
      std::string id; float p = 0, ms; in >> b; if (b > 1) return; if (what == "end") { in >> t; if (t == "stopped") cut = true; return; }
      in >> ms >> id >> p >> t; if (!b && answer[0].empty()) sure0 = p; answer[b] += plain(t);
    }
    else if (what == "word" && in >> b && b < worlds().size()) {
      Word w; in >> w.ms >> w.id >> w.p >> t, w.text = plain(t); for (Likely l; in >> l.id >> l.p >> t;) l.text = plain(t), w.could.push_back(l);
      worlds()[b]->words.push_back(std::move(w)), changed();
    }
    else if (what == "end" && in >> b >> t && b < worlds().size()) { if (t != "stopped") worlds()[b]->ended = true; }
    else if (what == "idle") { owed = std::max(0, owed - 1), writing = owed > 0; if (!asking.empty()) answered(!std::exchange(cut, false)); changed(); }
    else if (what == "error") in >> t, fail("The model stopped: " + plain(t));
    // Of a recording: what the hand did.
    else if (what == "begin") in >> t, wish = plain(t), begin();
    else if (what == "fork") { int at; in >> b >> at, fork((int)b, at); }
  }
  void fail(const std::string &why) { if (live()) tapeAt = 0; model.stop(), state = FAILED, trouble = why, note("failed " + escaped(why)), // the recording goes on in its place
     changed(); }

  // ---- A model of the visitor's ----
  void choose(int i) {
    readModels();
    chosen = i, lost = false, trouble.clear(), woken = 0, come = whole = 0, own = true, editing = false, note("choose " + escaped(models[(size_t)i].name)); if (access(models[(size_t)i].file.c_str(), R_OK) == 0) return wake();
    const Model &m = models[(size_t)i]; state = FETCHING, checking = false, changed(); if (!fetch.start({"draw-me-fetch", m.url, m.sha256, m.file})) fail("The program that fetches the model did not start.");
  }
  // models: a line for each, its name, address, SHA-256, file and bytes.
  void readModels() { models.clear(); std::istringstream in(readFile(list)); for (Model m; in >> m.name >> m.url >> m.sha256 >> m.file >> m.bytes;) models.push_back(m); }
  // How much of the file is there; the last line draw-me-fetch wrote says how it ended.
  void watchFetch() {
    const Model &m = models[(size_t)chosen]; struct stat part; const double was = come; whole = m.bytes / 1e6; if (!checking && stat((m.file + ".part").c_str(), &part) == 0) come = (double)part.st_size / 1e6; if ((long)come != (long)was) changed();
    for (std::string l; fetch.line(l);) { if (l == "checking") checking = true, changed(); else if (!l.empty()) trouble = l; }
    if (fetch.ended()) { if (fetch.code == 0) trouble.clear(), wake(); else fail(trouble.empty() ? "The model did not come." : trouble); }
  }
  void wake() { note("load"), state = WAKING, changed(); if (!model.start({"draw-me-model", models[(size_t)chosen].file})) fail("The model did not start"); }

  // ---- Time ----
  bool tick(double seconds) override {
    clock += std::min(seconds, 0.1); std::string said;
    if (!live()) play(seconds);
    if (state == FETCHING) watchFetch();
    if (model.pid > 0) { while (model.line(said)) note(said), hear(said); if (model.ended() && state != FAILED) fail("This device could not hold the model of " + models[(size_t)chosen].size() + "."); }
    if (state == RECORDED && !lost && ended.changed()) lost = true, changed();
    if (!checked && check.ended()) checked = true, changed(), able = check.got.rfind("card ", 0) == 0 || check.got.find("\ncard ") != std::string::npos; if (able && !told) told = true, note("able");
    askLooks(); int busy = 0; for (auto &w : worlds()) busy += w->cc.pid > 0;
    while (busy < COMPILERS) { // whoever was built least often is next
      World *next = nullptr; for (auto &w : worlds()) if (w->wantsBuild(w == worlds()[0]) && (!next || w->builds < next->builds)) next = w.get();
      if (!next) break; next->build(), busy += next->cc.pid > 0;
    }
    bool moves = false; for (size_t s = 0; s < path.size(); s++) for (int i = 0; i < (int)path[s].worlds.size(); i++) {
      World &w = *path[s].worlds[(size_t)i]; const bool now = s + 1 == path.size(), goes = now || (i == path[s].taken && s + 1 + KEPT >= path.size());
      if (!goes) { w.runs.reset(), w.next.reset(); continue; }
      if (now && i) w.beginAs(*path[s].worlds[0], clock); const bool had = w.drawable; const std::string trouble = w.trouble; const bool built = w.cc.pid > 0; w.follow(clock); moves |= w.drawable; if (w.drawable != had || w.trouble != trouble || built != (w.cc.pid > 0)) changed();
    }
    // The card belongs to the words first: while they are written, the pictures go on ten times a second.
    if (moves && now() - drew > (writing && live() ? 0.1 : 0)) stale = true;
    return true;
  }
  // The recording: a real run's own lines and what its hand did, at the times they came. The programs in it are compiled here.
  void play(double seconds) {
    if (tape.empty()) return; if (tapeAt >= tape.size()) { if ((tapeClock += seconds) < 12) return; tapeAt = 0, tapeClock = 0; } if (tapeAt == 0) tapeClock = 0;
    tapeClock += seconds; while (tapeAt < tape.size() && tape[tapeAt].at <= tapeClock * 1000) { hear(tape[tapeAt++].text); } if (tapeAt >= tape.size()) tapeClock = 0;
  }

  // ---- The page ----
  void sized() override { changed(); }
  void lay() {
    const float w = (float)canvas.width, h = (float)canvas.height, m = css(12), gap = css(6), top = css(84); wide = w > h; tiles.clear();
    // At the top one line: "Draw me" and the field; beside it, or on an upright page at the foot, what can be done next.
    const float after = m + Canvas::textWidth("Draw me", css(20)) + css(10); field = {after, css(10), wide ? css(400) : w - after - m, css(38)}; act = wide ? Box{field.x + field.w + css(8), field.y, css(340), field.h} : Box{m, h - css(48), w - 2 * m, css(38)};
    // Wide: a grid of three by three, of which the picture looked at takes two by two. Upright: two by three, all alike.
    const int across = wide ? 3 : 2, downward = 3; const float space = wide ? w * 0.74f - m : w - 2 * m; float tw = (space - gap * (float)(across - 1)) / (float)across;
    if (wide) tw = std::min(tw, ((h - top - css(80)) / (float)downward - gap) * 1.6f); const float th = tw / 1.6f; const auto cell = [&](int x, int y, int many = 1) { return Box{m + (float)x * (tw + gap), top + (float)y * (th + gap), tw * (float)many + gap * (float)(many - 1), th * (float)many + gap * (float)(many - 1)}; };
    static const int AROUND[5][2] = {{2, 0}, {2, 1}, {0, 2}, {1, 2}, {2, 2}}; for (int i = 0, k = 0; i < WIDTH; i++) if (!wide) tiles.push_back(cell(i % 2, i / 2)); else if (i == shown) tiles.push_back(cell(0, 0, 2)); else tiles.push_back(cell(AROUND[k][0], AROUND[k][1])), k++;
    const float under = top + (float)downward * (th + gap);
    if (wide) { const float left = m + (float)across * (tw + gap) + css(10), room = w - left - m; trail = {m, under + css(4), left - 2 * m, h - under - css(12)}; numbers = {left, h - css(76), room, css(64)}; likely = {left, numbers.y - css(200), room, css(190)}; code = {left, top, room, likely.y - top - m}; }
    else { trail = {m, under, w - 2 * m, css(path.size() < 2 && !promise().empty() ? 56 : 46)}; numbers = {m, (live() ? h : act.y) - css(24), w - 2 * m, css(18)}; likely = {m, numbers.y - css(112), w - 2 * m, css(106)}; code = {m, trail.y + trail.h + css(8), w - 2 * m, likely.y - trail.y - trail.h - css(16)}; }
  }
  // The part of things.cpp and things.wgsl that draws NAME: from the line "//= NAME ..." to the next of these.
  std::string drawnBy(std::string name) const {
    if (name.empty()) return ""; if (looks.draws(name)) name = "animal"; std::istringstream in(things); std::string out; bool its = false;
    for (std::string line; std::getline(in, line);) { if (line.rfind("//=", 0) == 0) its = (line + " ").find(" " + name + " ") != std::string::npos; else if (its) out += line + "\n"; } return out;
  }
  void writeThing(Box b) {
    const float size = css(wide ? 12 : 10), row = size * 1.35f, cell = Canvas::textWidth("m", size); const int across = std::max(8, (int)(b.w / cell)); canvas.text(b.x, b.y, (looks.draws(opened) ? "animal" : opened) + "() was written by hand. Touch to close.", css(12), YELLOW); b.y += css(20), b.h -= css(20);
    std::vector<std::string> lines; std::istringstream in(drawnBy(opened)); for (std::string l; std::getline(in, l);) { for (; (int)l.size() > across; l = "    " + l.substr((size_t)across)) lines.push_back(l.substr(0, (size_t)across)); lines.push_back(l); }
    const float most = std::max(0.0f, (float)lines.size() * row - b.h); scroll = std::clamp(scroll, 0.0f, most); const float up = most - scroll; for (size_t i = 0; i < lines.size(); i++) if (const float y = b.y + (float)i * row - up; y >= b.y - 1 && y + row <= b.y + b.h + 1) canvas.text(b.x, y, lines[i], size, INK);
  }
  uint32_t sure(float p) const { return mix(rgb(0x6a655d), YELLOW, std::clamp(p, 0.0f, 1.0f)); }
  float button(Box b, const std::string &label, std::function<void()> does, bool strong = false) {
    const float size = css(13); canvas.fill(b.x, b.y, b.w, b.h, strong ? YELLOW : PANEL), canvas.frame(b.x, b.y, b.w, b.h, strong ? YELLOW : LINE, css(1)); canvas.text(b.x + (b.w - Canvas::textWidth(label, size)) / 2, b.y + (b.h - size) / 2, label, size, strong ? GROUND : INK), buttons.push_back({b, does}); return b.w;
  }
  static std::string visible(const std::string &t) { std::string out; for (char c : t) out += c == '\n' ? "\u21b5" : c == ' ' ? "\u00b7" : std::string(1, c); return out; }
  static std::string percent(float p) { return p < 0.001f ? "<0.1 %" : number(p * 100, p < 0.1f ? 1 : 0) + " %"; }
  static std::string fitting(std::string t, float size, float room) { while (!t.empty() && Canvas::textWidth(t, size) > room) t.pop_back(); return t; }

  // A world's words as code, each as strong as the model was sure of it; a full line goes on below. From the end, SCROLL up.
  void whyNot(const std::string &why, float x, float y, float size, float row, Box b) { x += css(8), size *= 0.85f; if (x + Canvas::textWidth(why, size) <= b.x + b.w) canvas.text(x, y + (row - size) / 2, why, size, RED); }
  void writeCode(const World &w, Box b, float size, bool touchable) {
    const float cell = Canvas::textWidth("m", size), row = roundf(size * 1.45f); const int across = std::max(8, (int)(b.w / cell)); int column = 0, line = 0, i = -1; if (touchable) places.clear();
    struct Glyph { int column, line, word; std::string c; bool struck; int own; }; std::vector<Glyph> all; int own = 1; const std::string whole = std::string(BEGIN + 5) + w.text(w.words.size()); // own: the program's line
    const auto lineAt = [&](int n) { size_t at = 0; while (--n && at != std::string::npos) at = whole.find('\n', at), at += at != std::string::npos; return at == std::string::npos ? "" : whole.substr(at, whole.find('\n', at) - at); };
    auto lay = [&](const std::string &t) { for (const char *at = t.c_str(); *at;) { const char *from = at; const int c = Canvas::codepoint(at); if (c == '\n') { all.push_back({column, line, i, "", false, own}), column = 0, line++; if (const std::string told = looks.told(lineAt(own)); !told.empty() && !w.struck.count(own)) for (std::string rest = told; !rest.empty(); line++) { size_t n = std::min(rest.size(), (size_t)across - 4); if (n < rest.size()) n = std::max(rest.rfind(' ', n), (size_t)1); for (size_t k = 0; k < n; k++) all.push_back({(int)k + 4, line, -2, rest.substr(k, 1), false, 0}); rest = n < rest.size() ? rest.substr(n + 1) : ""; } own++; continue; } if (column >= across) column = 2, line++; all.push_back({column++, line, i, std::string(from, at), w.struck.count(own) > 0}); } };
    size_t left = w.text(w.words.size()).size(); lay(BEGIN + 5); for (i = 0; i < (int)w.words.size() && left; i++) { const std::string t = w.words[(size_t)i].text.substr(0, left); lay(t), left -= t.size(); }
    const float most = std::max(0.0f, (float)(line + 1) * row - b.h); float up = most; if (touchable) scrolled = std::clamp(most - scroll, 0.0f, most), scroll = most - scrolled, up = scrolled; const int look = held >= 0 ? held : w.latest();
    for (auto &g : all) {
      const float x = b.x + (float)g.column * cell, y = b.y + (float)g.line * row - up; if (y < b.y - 1 || y + row > b.y + b.h + 1) continue; const bool here = w.stem && g.word == w.stem;
      if (touchable && g.word >= 0) { places.push_back({{x, y, cell, row}, g.word}); if (g.word == look) canvas.fill(x, y, cell, row, rgb(0x4a4636)); if (here) canvas.fill(x, y + row - css(2), cell, css(2), RED); }
      if (!g.c.empty()) canvas.text(x, y + (row - size) / 2, g.c, size, g.struck ? LINE : g.word == -2 ? INK : g.word < 0 ? QUIET : here ? RED : sure(w.words[(size_t)g.word].p));
      if (g.struck) canvas.fill(x, y + row / 2, cell, css(1), RED);
      if (g.c.empty() && w.struck.count(g.own)) whyNot(w.struck.at(g.own), x, y, size, row, b);
    }
  }
  // While the words come, large: the wish, the program so far, and at its end what the next word could be, how likely each is and
  // which was taken. On a wide page it lies on the picture that comes of it.
  bool staged(const World &w) { return &w == looked() && !w.ended && opened.empty() && held < 0; }
  void writeStage(const World &w, Box b) {
    const float m = wide ? css(14) : 0, size = css(wide ? 18 : 14), row = roundf(size * 1.4f), cell = Canvas::textWidth("m", size), part = css(wide ? 22 : 19); constexpr int MANY = 4;
    if (w.drawable && wide) canvas.fill(b.x, b.y, b.w, b.h, GROUND, 0.6f); b = {b.x + m, b.y + m, b.w - 2 * m, b.h - 2 * m}; canvas.text(b.x, b.y, fitting("\"" + wish + "\"", size, b.w), size, INK); b.y += row * 1.4f, b.h -= row * 1.4f;
    struct Piece { std::string text; uint32_t colour; float x; int line; bool struck; int why; }; std::vector<Piece> all; int line = 0, own = 1; float x = 0, last = 0; // own: the program's line
    const auto lay = [&](const std::string &t, uint32_t colour) { last = x; for (size_t at = 0; at <= t.size();) { const size_t end = std::min(t.find('\n', at), t.size()); std::string bit = t.substr(at, end - at); if (x > 0 && x + (float)bit.size() * cell > b.w) line++, x = 2 * cell; if (last > x) last = x; all.push_back({bit, w.struck.count(own) ? LINE : colour, x, line, w.struck.count(own) > 0, end < t.size() && w.struck.count(own) ? own : 0}), x += (float)bit.size() * cell; if (end == t.size()) break; line++, own++, x = last = 0, at = end + 1; } };
    lay(BEGIN + 5, QUIET); for (size_t i = 0; i < w.words.size(); i++) if (w.words[i].text.find('`') == std::string::npos) lay(w.words[i].text, i + 1 == w.words.size() ? YELLOW : sure(w.words[i].p));
    const int rows = std::max(1, (int)((b.h - part * MANY - css(8)) / row)), first = std::max(0, line + 1 - rows); for (auto &p : all) if (const float y = b.y + (float)(p.line - first) * row; p.line >= first) { canvas.text(b.x + p.x, y, p.text, size, p.colour); if (p.struck) canvas.fill(b.x + p.x, y + size / 2, (float)p.text.size() * cell, css(1), RED); if (p.why) whyNot(w.struck.at(p.why), b.x + p.x + (float)p.text.size() * cell, y - (row - size) / 2, size, row, b); }
    if (w.words.empty()) return; const Word &word = w.words.back(); const float broad = std::min(b.w, css(300)), small = css(13); const Box box{b.x + std::min(last, b.w - broad), b.y + (float)(line - first + 1) * row, broad, part * MANY};
    for (int i = 0; i < std::min((int)word.could.size(), MANY); i++) {
      const Likely &l = word.could[(size_t)i]; const bool took = l.id == word.id; const float y = box.y + part * (float)i, bar = (box.w - css(170)) * l.p; const std::string much = percent(l.p);
      canvas.fill(box.x, y, box.w, part, took ? rgb(0x4a4636) : PANEL), canvas.text(box.x + css(8), y + (part - small) / 2, fitting(visible(l.text), small, css(96)), small, took ? YELLOW : INK), canvas.fill(box.x + css(108), y + part / 2 - css(4), std::max(bar, css(1)), css(8), took ? YELLOW : LINE), canvas.text(box.x + box.w - css(8) - Canvas::textWidth(much, small), y + (part - small) / 2, much, small, took ? YELLOW : QUIET);
    }
    canvas.frame(box.x, box.y, box.w, box.h, LINE, css(1));
  }
  void paint(World &w, Box b, bool large) { w.scene.time = (float)clock, pictures.add(canvas, w.scene, (int)roundf(b.x), (int)roundf(b.y), (int)b.w, (int)b.h, large); }
  void writeWorld(int i) {
    World &w = *worlds()[(size_t)i]; const Box b = tiles[(size_t)i]; const float small = css(wide ? 13 : 11), m = css(6); canvas.fill(b.x, b.y, b.w, b.h, PANEL);
    if (w.drawable) paint(w, b, i == shown); if (wide && staged(w)) return writeStage(w, b), canvas.frame(b.x, b.y, b.w, b.h, YELLOW, css(2)), buttons.push_back({b, [this, i] { fork(i, -1); }});
    if (!w.drawable) writeCode(w, {b.x + m, b.y + m, b.w - 2 * m, b.h - 2 * m - css(20)}, css(wide ? 11 : 8), false);
    // What sets it apart: its own words from the fork to the end of the line; and how far it is.
    std::string says; if (w.words.size() > (size_t)w.stem) { const std::string name = w.choice(w.stem), kept = w.text((size_t)w.stem), all = w.text(w.words.size()); says = all.size() > kept.size() ? all.substr(kept.size(), all.find_first_of(name.empty() ? "\n" : "\"\n", kept.size()) - kept.size()) : ""; says = (name.empty() ? "" : name + " ") + fitting(says, small, b.w * 0.55f); }
    std::string  at = !w.trouble.empty() ? "cc: " + w.trouble : w.ended ? w.whole && w.cc.pid <= 0 ? "" : "compiling" : std::to_string(w.words.size()) + " words";
    if (!says.empty() || !at.empty()) { const float y = b.y + b.h - css(20); canvas.fill(b.x, y, b.w, css(20), GROUND, 0.75f), canvas.text(b.x + m, y + css(4), says, small, RED); const float left = says.empty() ? 0 : Canvas::textWidth(says, small) + css(12); if (Canvas::textWidth(at, small) > b.w - 2 * m - left) at.clear(); canvas.text(b.x + b.w - m - Canvas::textWidth(at, small), y + css(4), at, small, INK); }
    if (i == shown) canvas.frame(b.x, b.y, b.w, b.h, YELLOW, css(2)); buttons.push_back({b, [this, i] { if (i != shown) shown = i, held = -1, scroll = 0, opened.clear(); else fork(i, -1); }});
  }
  // What is asked for is given to every program: the one thing in it the model did not choose.
  std::string promise() const {
    if (!live() || looks.asked.empty()) return "";
    for (auto &name : looks.asked) if (const auto it = looks.known.find(name); it != looks.known.end() && it->second == "-") return "Nothing here draws " + Looks::a(name) + " yet, so it is missing. ";
    return "What you ask for must appear; where and with what, the model decides. ";
  }
  // The way here: each choice's program goes on, small; a touch goes back to it.
  void writeTrail() {
    const float th = trailed = std::min(trail.h, css(wide ? 200 : 46)), tw = th * 1.6f; const int room = std::max(1, (int)(trail.w / (tw + css(6)))); const int from = std::max(0, (int)path.size() - 1 - std::min(room, KEPT));
    if (path.size() < 2) {
      const float size = css(wide ? 14 : 11); std::string line, word; float y = trail.y + css(2);
      std::istringstream in(std::string("The model's program says what is in the picture. ") + promise() + std::string("How a thing is drawn was written by hand: touch a name such as sky( to read it.") + (live() ? " Touch a picture to see it large, touch it again for six skies." : ""));
      while (in >> word) { if (!line.empty() && Canvas::textWidth(line + " " + word, size) > trail.w) canvas.text(trail.x, y, line, size, QUIET), y += size * 1.4f, line.clear(); line += (line.empty() ? "" : " ") + word; }
      canvas.text(trail.x, y, line, size, QUIET); return;
    }
    float x = trail.x; for (size_t s = (size_t)from; s + 1 < path.size(); s++, x += tw + css(6)) { World &w = *path[s].worlds[(size_t)path[s].taken]; const Box b = {x, trail.y, tw, th}; canvas.fill(b.x, b.y, b.w, b.h, PANEL); if (w.drawable) paint(w, b, false); canvas.frame(b.x, b.y, b.w, b.h, LINE, css(1)); if (live()) buttons.push_back({b, [this, s] { back(s); }}); }
  }
  void writeLikely(const World &w) {
    const int at = held >= 0 ? held : w.latest(); if (at < 0 || at >= (int)w.words.size()) return; const Word &word = w.words[(size_t)at]; const float small = css(12), size = css(13); float y = likely.y;
    canvas.text(likely.x, y, looks.isAsked(w.called(at)) ? "You asked for this. The model leaned to" : held >= 0 ? "What it could have been" : w.ended ? "How sure it was of this word" : "Its next word, and how sure it is", small, QUIET), y += css(18); const int many = std::min((int)word.could.size(), wide ? 8 : 4); const float line = (likely.y + likely.h - y) / (float)std::max(1, many);
    for (int i = 0; i < many; i++, y += line) {
      const Likely &l = word.could[(size_t)i]; const bool took = l.id == word.id; const float h = line - css(2), bar = (likely.w - css(160)) * l.p; canvas.fill(likely.x, y, likely.w, h, took ? rgb(0x3a382f) : PANEL), canvas.fill(likely.x + css(105), y + h / 2 - css(3), std::max(bar, css(1)), css(6), took ? YELLOW : LINE);
      canvas.text(likely.x + css(6), y + (h - size) / 2, fitting(visible(l.text), size, css(92)), size, took ? YELLOW : INK); const std::string part = percent(l.p); canvas.text(likely.x + likely.w - css(6) - Canvas::textWidth(part, small), y + (h - small) / 2, part, small, QUIET);
    }
  }
  // Each step's time as a bar, the newest at the right: in a step every answer takes one word.
  void writeNumbers(const World &w) {
    std::vector<float> times; size_t six = w.words.size(); for (auto &o : worlds()) six = std::min(six, o->words.size()); // the steps all six took part in
    for (size_t i = (size_t)w.stem + 1; i < six; i++) times.push_back(w.words[i].ms); if (times.empty()) return; float all = 0; for (float t : times) all += t; int open = 0; for (auto &o : worlds()) open += !o->ended;
    const float mean = all / (float)times.size(), small = css(12); canvas.text(numbers.x, numbers.y, models[(size_t)std::max(chosen, 0)].name + ": " + number(1000 * WIDTH / mean) + " words a second", small, QUIET); if (!wide) return;
    std::vector<float> order = times; std::sort(order.begin(), order.end()); const float most = std::max(1.0f, order[order.size() * 19 / 20] * 1.3f), bar = css(3), top = numbers.y + css(18), high = numbers.h - css(18); const size_t many = (size_t)(numbers.w / bar), from = times.size() > many ? times.size() - many : 0;
    for (size_t i = from; i < times.size(); i++) { const float t = std::min(1.0f, times[i] / most) * high; canvas.fill(numbers.x + (float)(i - from) * bar, top + high - t, bar - css(1), t, YELLOW); }
  }
  std::string heading() {
    const std::string size = models[(size_t)std::max(chosen, 0)].size(), mean = "\"" + mine + "\"", meanwhile = " Until then, a recording.";
    switch (state) {
      case RECORDED: return checked && !able ? "No graphics card for the model here (WebGPU). " + tapeFrom : lost ? "This device could not hold the model last time. " + tapeFrom : own ? "To draw " + mean + ", press the yellow button: it fetches the model, " + size + " from Hugging Face." + meanwhile : tapeFrom;
      case FETCHING: return "Fetching the model. Then it draws " + mean + "." + meanwhile;
      case WAKING: return "The model goes onto your graphics card. Then it draws " + mean + "." + meanwhile;
      case LIVE: return !worlds().empty() && worlds()[0]->words.empty() ? "The model reads " + mean + "." : "A language model in this tab writes six programs that draw it, word by word. Nothing leaves this computer.";
      case FAILED: return trouble + " This is a recording.";
    }
    return "";
  }
  std::string loaded() const {
    if (state == FETCHING) return checking ? "Checking the file" : number(come) + " of " + number(whole) + " MB fetched";
    return state == WAKING ? number(woken * 100) + " % on your graphics card" : "Looking for your graphics card";
  }
  // The session tells when the pictures become coarser or finer, and for what: how long a frame usually took, in ms, and
  // whether a model has the card.
  void noteLevel() { if (pictures.level() == noted) return; noted = pictures.level(), note("level " + std::to_string(noted) + " " + number(pictures.usual() * 1000, 1) + (busy() ? " busy" : " free")); }
  void draw() override {
    drew = now(); if (!fresh && pictures.show(canvas, clock, false, busy())) return noteLevel(); // the pictures alone went on
    fresh = false, pictures.clear(), lay(), buttons.clear(), places.clear(); std::fill(canvas.pixels.begin(), canvas.pixels.end(), GROUND); const float m = css(12);
    canvas.text(m, css(19), "Draw me", css(20), YELLOW); { std::string rest = heading(); float y = css(55); const float size = css(12), room = (float)canvas.width - 2 * m; for (int line = 0; line < 2 && !rest.empty(); line++) { size_t n = rest.size(); while (n && Canvas::textWidth(rest.substr(0, n), size) > room) { const size_t cut = rest.rfind(' ', n - 1); n = cut == std::string::npos ? 0 : cut; } canvas.text(m, y, rest.substr(0, n), size, state == FAILED ? RED : INK), y += css(14), rest = n < rest.size() && n ? rest.substr(n + 1) : ""; } }
    for (int i = 0; i < (int)worlds().size(); i++) writeWorld(i);
    writeTrail(); if (World *w = looked()) { if (!wide && staged(*w)) writeStage(*w, {code.x, code.y, code.w, likely.y + likely.h - code.y}); else opened.empty() ? writeCode(*w, code, css(wide ? 13 : 11), true) : writeThing(code), writeLikely(*w); writeNumbers(*w); }
    // What is asked for: typed, or one of these. It can be typed from the first moment. The model is fetched only by the button that says its size.
    const bool none = checked && !able; const float size = css(13); const Model &model = models[(size_t)std::max(chosen, 0)];
    { const std::string text = !typed.empty() ? typed + "_" : editing ? "_" : own ? mine : wish; std::string end = text; while (Canvas::textWidth(end, css(14)) > field.w - css(20)) end.erase(0, 1); if (!none) canvas.fill(field.x, field.y, field.w, field.h, PANEL), canvas.frame(field.x, field.y, field.w, field.h, typed.empty() && !editing ? LINE : YELLOW, css(1)), buttons.push_back({field, [this] { editing = true; }});
      canvas.text(field.x + css(none ? 0 : 10), field.y + (field.h - css(14)) / 2, end, css(14), INK); if (editing && typed.empty()) canvas.text(field.x + css(26), field.y + (field.h - css(14)) / 2, "type anything, then Enter", css(14), QUIET); }
    if (state == FETCHING || state == WAKING || !checked) {
      const float part = state == FETCHING ? (float)(come / std::max(whole, 1.0)) : woken; canvas.fill(act.x, act.y, act.w, act.h, PANEL), canvas.fill(act.x, act.y + act.h - css(4), act.w * std::clamp(part, 0.0f, 1.0f), css(4), YELLOW), canvas.frame(act.x, act.y, act.w, act.h, LINE, css(1)), canvas.text(act.x + css(10), act.y + (act.h - size) / 2, loaded(), size, INK);
    } else if (able && !live()) button(act, std::string(chosen >= 0 || lost ? "Try again" : own ? "Draw it" : "Draw your own") + " (" + model.size() + " from Hugging Face)", [this] { take(); choose(std::max(chosen, 0)); }, true);
    if (live() && wide) { float x = act.x; for (auto &w : WISHES) { const float bw = Canvas::textWidth(w, size) + css(20); if (x + bw > (float)canvas.width - m) break; x += button({x, act.y, bw, act.h}, w, [this, w] { wish = mine = w, typed.clear(), begin(); }, w == mine) + css(6); } }
    if (pictures.onCard(canvas) && !pictures.show(canvas, clock, true, busy())) changed(); // the card is gone: once more, on the processors
    noteLevel();
  }

  // ---- Hands ----
  void touch(int, char phase, V2 at) override {
    if (phase == 'd') down = at, dragged = false;
    if (phase == 'm' && code.has(down) && (dragged || fabsf(at.y - down.y) > css(8))) dragged = true, scroll += at.y - down.y, down = at, changed();
    if (phase != 'u' || dragged) return;
    for (auto &b : buttons) if (b.first.has(down) && b.first.has(at)) { auto does = b.second; does(), changed(); return; }
    float near = css(20); int found = -1; for (auto &[box, word] : places) { const float dx = std::max({box.x - at.x, 0.0f, at.x - box.x - box.w}), dy = std::max({box.y - at.y, 0.0f, at.y - box.y - box.h}), far = hypotf(dx, dy); if (far < near) near = far, found = word; }
    changed(); if (!opened.empty()) { opened.clear(), scroll = 0; return; } if (found < 0) { held = -1; return; }
    if (const std::string name = looked()->called(found); !drawnBy(name).empty()) opened = name, scroll = 1e9f; else fork(shown, found);
  }
  void take() { if (!typed.empty()) mine = typed, typed.clear(), own = true; editing = false; }
  void key(const std::string &k) override {
    if (checked && !able) return; const std::string c = k == "space" || k == "Space" ? " " : k; changed();
    if (k == "Escape") typed.clear(), editing = false;
    else if (k == "BackSpace" || k == "Backspace") { if (!typed.empty()) typed.pop_back(); }
    else if (k == "Return" || k == "Enter") { take(); if (live()) wish = mine, begin(); }
    else if (c.size() == 1 && c[0] >= 32 && c[0] < 127 && typed.size() < 60 && (c != " " || !typed.empty())) typed += c;
  }
  void wheel(V2 at, float by) override { if (code.has(at)) scroll -= by, changed(); }

  bool load(const char *from, const char *recording) {
    list = from, readModels();
    std::istringstream run(readFile(recording)); std::getline(run, tapeFrom); for (std::string l; std::getline(run, l);) if (const size_t gap = l.find(' '); gap != std::string::npos) tape.push_back({atof(l.c_str()), l.substr(gap + 1)});
    for (auto &l : tape) if (l.text.rfind("word ", 0) == 0) { const double early = std::max(0.0, l.at - 400); for (auto &o : tape) o.at = std::max(0.0, o.at - early); break; } // it begins with its first word
    mkdir(ROOM, 0755), session = fopen((std::string(ROOM) + "/session").c_str(), "we"), begun = now(), pictures.shader = readFile("/usr/share/draw-me/things.wgsl"), things = readFile("/usr/share/draw-me/things.cpp") + "\n" + pictures.shader; if (!check.start({"draw-me-model", "check"})) checked = true; return !models.empty();
  }
};

int main(int argc, char **argv) {
  signal(SIGPIPE, SIG_IGN); static NextWord app;
  if (argc != 3 || !app.load(argv[1], argv[2])) return fputs("usage: draw-me MODELS RECORDING\n", stderr), 2;
  return run(app, "Draw me", 1600, 900);
}
