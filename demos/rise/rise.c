/* rise: a program being built, as a city.
 *   rise PROJECTS           a line for each: name, folder, the arguments its make takes, the command that tries it
 * Each file is a house on a lot of its own, for as long as the project has it. A build runs under `seen`, and what the
 * compilers do is seen as they do it: a house goes up while its file is compiled, as high as that takes long; a header is as
 * high as the time all its readers spend in it; the program stands in the middle. An error is a fire in the house it is in.
 * A project's city goes up from the record of its build when the image was made (/usr/share/rise/NAME.seen); Rebuild and a
 * file saved in the editor start its make here. */
#include "town.h"
extern char **environ;
#include <ctype.h>
#include "card.h"
#include <poll.h>
#include <signal.h>
#include <sys/wait.h>
#include <whitney.h>

enum { GROUND = 0xff1c1c1c, BAR = 0xff262626, RAISED = 0xff303434, TEXT = 0xffd7e3e8, SOFT = 0xffa6b1b7, QUIET = 0xff6c7377, ACCENT = 0xff5cd4f2, ALERT = 0xff5a6cf0, EDGE = 0xff454b4e, VEIL = 0xd0202020 };
enum { MOST_ARCS = 3000, PROJECTS = 12 };
#define WORK "/tmp/rise"
#define SHARE "/usr/share/rise/"

typedef struct { float x, y, z; } vec;
static vec vec3(float x, float y, float z) { return (vec){x, y, z}; }
static vec plus(vec a, vec b, float by) { return (vec){a.x + b.x * by, a.y + b.y * by, a.z + b.z * by}; }
static float dot(vec a, vec b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static vec cross(vec a, vec b) { return (vec){a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x}; }
static vec unit(vec a) { return plus(vec3(0, 0, 0), a, 1 / sqrtf(dot(a, a))); }
static float hash(float n) { const float s = sinf(n * 127.1f + 11.7f) * 43758.547f; return s - floorf(s); }
static float mixed(float a, float b, float by) { return a + (b - a) * by; }
static float held_in(float low, float x, float high) { return x < low ? low : x > high ? high : x; }

static whitney_window *window;
static float scale = 1;
static int font, cell, row; /* whitney keeps the letters of one size: all words are of it */
static float letter;
static struct { char name[60], folder[500], how[400], tries[400]; } projects[PROJECTS];
static int project_count, project = -1;
static struct { float yaw, pitch, away, lens; vec at; float to_yaw, to_pitch, to_away; vec to_at; float beside, over; /* how far the picture's middle is moved, for what covers a part of the window */ double touched, rested /* since when no hand or key came */, drawn_back; } eye = {.lens = 1.75f};
static vec eye_at, right_, up_, forward_;
static struct { int from, to, lane; float heat; double born; } arcs[MOST_ARCS];
static int arc_next;
static int hovered = -1;
static double began_at;
static float night = 1, card_ms;
static int picture = -1, picture_width, picture_height;
static bool card_failed, was_building;
static bool built_here, all_asked, tries; /* the project shown; what it makes is to be tried as soon as it stands */
static double crowned; /* when the program stood */
static float tallest;
static struct { float x, z, half; } over, front; /* all land; what the eye looks over, one's own town with the shore of the other */

/* Both islands in one square, and the eye's place for all of it. */
static void look_over(void) {
  float low[2] = {1e9f, 1e9f}, high[2] = {-1e9f, -1e9f};
  for (int i = 0; i < 2; ++i) for (int k = 0; k < 2; ++k) if (town.land[i][2] > 0) low[k] = fminf(low[k], town.land[i][k] - town.land[i][2 + k]), high[k] = fmaxf(high[k], town.land[i][k] + town.land[i][2 + k]);
  over.x = (low[0] + high[0]) / 2, over.z = (low[1] + high[1]) / 2, over.half = fmaxf(high[0] - low[0], high[1] - low[1]) / 2;
  front.half = fmaxf(fminf(over.half, town.side * 1.2f), tallest * (tallest > town.side ? 1.15f : 0.85f)), front.x = fminf(over.x, town.side * 0.42f), front.z = 0;
}

#include "sights.h"

static int px(float css) { return (int)(css * scale + 0.5f); }
static bool narrow(void) { return whitney_width(window) < px(760); }
/* A phone's, upright or on its side: smaller words, and buttons as high as a finger needs. */
static bool held(void) { return narrow() || whitney_height(window) < px(480); }
static int button_high(void) { return held() ? px(44) : row + px(4); }

/* Each compiler has a colour of its own, in the city and in its row below. */
static const float inks[16][3] = {{0.25f, 0.85f, 1.15f}, {1.15f, 0.62f, 0.16f}, {0.30f, 1.0f, 0.55f}, {1.1f, 0.34f, 0.42f}, {0.50f, 0.55f, 1.3f}, {1.1f, 0.95f, 0.35f}, {0.95f, 0.42f, 1.05f}, {0.65f, 0.95f, 0.95f}, {0.20f, 0.55f, 1.2f}, {1.2f, 0.45f, 0.20f}, {0.55f, 1.05f, 0.25f}, {1.1f, 0.40f, 0.75f}, {0.40f, 0.95f, 0.85f}, {1.0f, 0.75f, 0.55f}, {0.72f, 0.55f, 1.15f}, {0.85f, 0.95f, 0.60f}};

/* ---- the build ---- */

/* The build that the image's record tells, faster. The town's time is then the record's. */
static struct { char *text, *at; double from, since, speed; } again;
static double town_time(double now) { return again.text ? again.since > 0 ? again.from + (now - again.since) * again.speed : again.from : now; }

static void happens(char what, int from, int to, int lane) {
  if (what != 'H' || town_time(clock_now()) - town.heard > 3) return;
  arcs[arc_next].from = from, arcs[arc_next].to = to, arcs[arc_next].born = clock_now(), arcs[arc_next].heat = 1, arcs[arc_next].lane = lane;
  arc_next = (arc_next + 1) % MOST_ARCS;
}

static enum { NOTHING, CHANGED, ALL } wants; /* what is to be built as soon as no build runs */
static void replay_to(double when) {
  while (again.text) {
    char *end = strchr(again.at, '\n');
    double at;
    if (!end) { free(again.text), again.text = NULL, wants = CHANGED; return; } /* what was left unbuilt here */
    if (sscanf(again.at + 1, " %lf", &at) == 1 && at > when) return;
    *end = 0, take_line(again.at), again.at = end + 1;
  }
}

static pid_t builder; /* make under seen, or the one that is ending */
static char plan_path[100]; /* what it will do, asked before it begins; empty once it is known */

/* The files make will compile now wait: their houses come down. */
static void take_plan(void) {
  static char line[1 << 16];
  FILE *plan = *plan_path ? fopen(plan_path, "r") : NULL;
  if (!plan) return;
  int planned = 0;
  while (fgets(line, sizeof(line), plan)) {
    if (!strstr(line, " -c ")) { /* What it makes of them. */
      char *made = strstr(line, " -o "), name[500];
      if (!made && !strncmp(line, "ar ", 3) && (made = strchr(line + 3, ' '))) --made, made -= 2;
      if (made && sscanf(made + 4, "%499s", name) == 1 && *name != '/') add_program(name);
      continue;
    }
    for (char *word = strtok(line, " \t\n"); word; word = strtok(NULL, " \t\n")) {
      if (kind_of(word) != SOURCE) continue;
      const int file = file_at(!strncmp(word, "./", 2) ? word + 2 : word);
      if (file >= 0) ++planned, town.houses[file].state = WAITS;
    }
  }
  if (planned) town.planned = planned;
  fclose(plan), unlink(plan_path), *plan_path = 0;
}

enum { MOST_COMPILERS = 12 }; /* three processes each, and the kernel has 56 for everything */
/* How many compile at once: a processor each but for the picture's, and no more than the programs' memory holds of the largest
 * compile measured (SQLite's, about 335 MiB). Four on a phone, where the browser gives the kernel less than its 16 GiB,
 * and where the system says four, as it does whatever the browser has until it asks. */
static long compilers(void) {
  const long processors = sysconf(_SC_NPROCESSORS_ONLN);
  unsigned long long budget = 0, most = 0;
  FILE *memory = fopen("/proc/memory", "r");
  if (memory) (void)!fscanf(memory, "budget %llu kernel %*s %llu", &budget, &most), fclose(memory);
  if (processors <= 4 || held() || most < 16ull << 30) return processors < 1 ? 1 : processors < 4 ? processors : 4;
  const long room = (long)(budget / (350ull << 20)), least = processors - 1 < room ? processors - 1 : room;
  return least < 4 ? 4 : least > MOST_COMPILERS ? MOST_COMPILERS : least;
}
/* Why it failed, where no compiler said an error: the last line of what make wrote. */
static char ended_so[200];
static void ends_badly(void) {
  char line[400];
  FILE *log = fopen(WORK "/log", "r");
  while (log && fgets(line, sizeof(line), log)) if (strspn(line, " \t\n") < strlen(line)) line[strcspn(line, "\n")] = 0, snprintf(ended_so, sizeof(ended_so), "%s", line);
  if (log) fclose(log);
}
/* Make is asked what there is to do, and does it where there is something. */
static void start_build(void) {
  static int nth;
  char command[2600], record[100];
  snprintf(record, sizeof(record), WORK "/%d.seen", ++nth), snprintf(plan_path, sizeof(plan_path), WORK "/%d.plan", nth);
  *ended_so = 0, unlink(WORK "/log");
  setenv("SEEN", record, 1), town.record = open(record, O_RDONLY | O_CREAT | O_CLOEXEC, 0644);
  snprintf(command, sizeof(command), "cd %s && make -n %s > %s.part 2> " WORK "/log; if grep -q -e ' -[co] ' -e '^ar ' %s.part; then mv %s.part %s; exec seen make -j%ld %s > " WORK "/log 2>&1; fi",
           town.root, projects[project].how, plan_path, plan_path, plan_path, plan_path, compilers(), projects[project].how);
  if (posix_spawnp(&builder, "/bin/slop", NULL, NULL, (char *[]){"slop", "-c", command, NULL}, environ)) builder = 0, snprintf(ended_so, sizeof(ended_so), "make cannot start"), ends_with(1, clock_now());
}

/* The compilers are told to end; what they still say is of no interest. */
static void end_build(void) {
  if (builder > 0) kill(builder, SIGTERM);
  if (town.record > 0) close(town.record);
  if (*plan_path) unlink(plan_path), *plan_path = 0;
  town.record = 0, town.held_count = 0, wants = NOTHING;
  for (int i = 0; i < town.count; ++i) if (town.houses[i].state == BUILDS) town.houses[i].state = town.houses[i].kind == PROGRAM ? LOT : WAITS;
}

/* What earlier builds made, away with it: make has everything to do again. */
static void clears(const char *folder) {
  char path[2200], name[1100];
  struct stat is;
  snprintf(path, sizeof(path), "%s/%s", town.root, folder);
  DIR *open = opendir(path);
  bool away = false;
  for (struct dirent *one; open;) {
    if (!(one = readdir(open))) { /* what goes moves what is left: once more, until none does */
      if (!away) break;
      away = false, rewinddir(open);
      continue;
    }
    if (one->d_name[0] == '.') continue;
    snprintf(name, sizeof(name), "%s%s%s", folder, *folder ? "/" : "", one->d_name), snprintf(path, sizeof(path), "%s/%s", town.root, name);
    const char *dot = strrchr(one->d_name, '.');
    const int file = file_at(name);
    if ((dot && (!strcmp(dot, ".o") || !strcmp(dot, ".a"))) || (file >= 0 && town.houses[file].kind == PROGRAM)) away |= !unlink(path);
    else if (!dot && !away && !lstat(path, &is) && S_ISDIR(is.st_mode)) clears(name);
  }
  if (open) closedir(open);
}

/* The whole city comes down and is built again, whatever goes on. */
static void rebuild(void) {
  free(again.text), again.text = NULL;
  end_build(), falls(), begins(clock_now()), crowned = 0, wants = ALL, built_here = true;
}

static char *whole(const char *path, size_t *length) {
  FILE *open = fopen(path, "r");
  struct stat is;
  if (!open || fstat(fileno(open), &is)) return open ? fclose(open), NULL : NULL;
  char *text = malloc((size_t)is.st_size + 1);
  text[*length = fread(text, 1, (size_t)is.st_size, open)] = 0;
  return fclose(open), text;
}

/* Its record is told from the first picture on, in 14 s at most. */
static void open_project(int which) {
  char record[600];
  size_t length;
  free(again.text), again.text = NULL;
  end_build();
  for (int i = 0; i < town.count; ++i) free(town.houses[i].path), free(town.houses[i].reads);
  for (int i = 0; i < town.folder_count; ++i) free(town.folders[i].name);
  free(town.spans);
  memset(&town, 0, sizeof(town)), memset(arcs, 0, sizeof(arcs)), hovered = -1;
  project = which, was_building = built_here = false, crowned = 0;
  snprintf(town.root, sizeof(town.root), "%s", projects[which].folder);
  walk(""), lay_out(), look_over();
  eye.at = vec3(0, town.side * 0.04f, 0);
  eye.yaw = -0.95f, eye.pitch = 0.07f, eye.away = town.side * 1.25f;
  eye.to_yaw = -0.35f, eye.to_pitch = narrow() ? 0.75f : 0.42f;
  began_at = clock_now(), eye.touched = eye.drawn_back = 0;
  snprintf(record, sizeof(record), SHARE "%s.seen", projects[which].name);
  if (!(again.text = whole(record, &length))) { rebuild(); return; }
  const char *last = again.text;
  for (const char *next = last; (next = strchr(next, '\n')) && next[1]; last = ++next) town.planned += next[1] == 'B';
  double end = 0;
  sscanf(again.text + 1, " %lf", &again.from), sscanf(last + 1, " %lf", &end);
  again.at = again.text, again.since = 0, again.speed = fmax(1, (end - again.from) / 14);
}

static void path_of(int file, char *path, size_t room) {
  const char *own = town.houses[file].path;
  snprintf(path, room, *own == '/' ? "%.0s%s" : "%s/%s", town.root, own);
}

/* The first line a compiler complains of in a file, 0 where none does. */
static const trouble *trouble_in(int file) {
  for (int i = 0; i < town.trouble_count; ++i) if (town.troubles[i].file == file) return &town.troubles[i];
  return NULL;
}

/* ---- the picture ---- */

static void see(void) {
  const float c = cosf(eye.pitch), s = sinf(eye.pitch);
  forward_ = vec3(-sinf(eye.yaw) * c, -s, -cosf(eye.yaw) * c);
  right_ = unit(cross(forward_, vec3(0, 1, 0))), up_ = cross(right_, forward_);
  eye_at = plus(eye.at, forward_, -eye.away);
  if (eye_at.y < 3) eye_at.y = 3;
  for (int i = 0; i < town.count; ++i) { /* over the roofs, never inside a house */
    const house *h = &town.houses[i];
    const float off = fmaxf(fmaxf(fabsf(eye_at.x - h->x) - h->half, fabsf(eye_at.z - h->z) - h->deep), 0), near = held_in(0, 1.3f - off / 20, 1);
    eye_at.y = fmaxf(eye_at.y, (h->shown + 8) * near * near * (3 - 2 * near));
  }
}

static float lens(void) { return eye.lens; }

/* A place's point in the window; false behind the eye. */
static bool seen_at(vec p, float *x, float *y, float *deep) {
  const vec d = plus(p, eye_at, -1);
  const float w = dot(d, forward_), width = (float)whitney_width(window), height = (float)whitney_height(window);
  if (w < 2) return false;
  *x = width / 2 * (1 + eye.beside) + dot(d, right_) * lens() / w * height / 2, *y = height / 2 * (1 - eye.over) - dot(d, up_) * lens() / w * height / 2;
  if (deep) *deep = w;
  return true;
}

static vec way_through(float x, float y) {
  const float width = (float)whitney_width(window), height = (float)whitney_height(window);
  return unit(plus(plus(plus(vec3(0, 0, 0), forward_, lens()), right_, (x - width / 2 * (1 + eye.beside)) / (height / 2)), up_, (height / 2 * (1 - eye.over) - y) / (height / 2)));
}

static int house_at(float x, float y) {
  const vec d = way_through(x, y), from = eye_at;
  float nearest = 1e9f;
  int found = -1;
  for (int i = 0; i < town.count; ++i) {
    const house *h = &town.houses[i];
    float in = 0, out = 1e9f;
    const float low[] = {h->x - h->half - from.x, -from.y, h->z - h->deep - from.z}, high[] = {h->x + h->half - from.x, fmaxf(h->shown, 1) - from.y, h->z + h->deep - from.z}, way[] = {d.x, d.y, d.z};
    for (int k = 0; k < 3; ++k) {
      const float by = fabsf(way[k]) < 1e-6f ? 1e6f : 1 / way[k], a = low[k] * by, b = high[k] * by;
      in = fmaxf(in, fminf(a, b)), out = fminf(out, fmaxf(a, b));
    }
    if (in < out && in < nearest) nearest = in, found = i;
  }
  return found;
}

static shown_house shown[MOST_HOUSES];
static shown_line lines[MOST_LINES];
static shown_spark sparks[MOST_SPARKS];
static uint32_t line_count, spark_count;

static void add_line(vec a, vec b, float wide, float arch, float red, float green, float blue, float head) {
  if (line_count < MOST_LINES) lines[line_count++] = (shown_line){{a.x, a.y, a.z, wide}, {b.x, b.y, b.z, arch}, {red, green, blue, head}};
}
static void add_spark(vec at, float size, float red, float green, float blue, float hides) {
  if (spark_count < MOST_SPARKS) sparks[spark_count++] = (shown_spark){{at.x, at.y, at.z, size}, {red, green, blue, hides}};
}
static vec top_of(const house *h) { return vec3(h->x, h->shown + 1, h->z); }

static long long largest; /* the program's bytes */
static float wanted_height(const house *h, double now) {
  if (h->kind == PROGRAM) {
    const bool lesser = strstr(h->path, ".a") || (h->size > 0 && h->size * 2 < largest);
    const float full = fmaxf(tallest * 1.18f, 70) * (lesser ? 0.45f : 1);
    if (h->state == STANDS && (!town.building || town.planned < 4)) return full;
    return town.building && town.planned ? full * fminf((float)town.done / (float)town.planned, 1) * 0.92f : 0;
  }
  if (h->state == LOT) return 0;
  if (h->state == WAITS) return 0.4f;
  if (h->state == BUILDS) {
    const house now_ = {.seconds = (float)(now - h->told)};
    return height_of(&now_);
  }
  if (h->state == FAILED) return fmaxf(height_of(h), 9);
  return height_of(h);
}

static void line(vec from, vec to, float wide, float arch, ink colour, float head) { add_line(from, to, wide, arch, colour.red, colour.green, colour.blue, head); }
static void spark(vec at, float size, ink colour, float hides) { add_spark(at, size, colour.red, colour.green, colour.blue, hides); }
static building seen_as(const house *h) { return (building){{h->x, 0, h->z}, h->half, h->deep, h->shown, hash((float)(h - town.houses) * 0.37f)}; }

static void matrix(float *to, vec x, vec y, vec z, vec w, float tx, float ty, float tz, float tw) {
  const vec all[] = {x, y, z, w};
  const float move[] = {tx, ty, tz, tw};
  for (int r = 0; r < 4; ++r) to[r] = all[r].x, to[4 + r] = all[r].y, to[8 + r] = all[r].z, to[12 + r] = move[r];
}

static const char *how_it_goes(void) { return again.text ? "replays" : town.building ? "building" : town.status ? "failed" : "stands"; }

/* For the state: what arrived here, and what was drawn. */
static struct { int count, x, y; } presses;
static struct { int count; double last; bool shown; } pictures;
/* What is shown, in words, for whoever else works here. */
static struct { int x, y, wide, high, what; char name[24]; } buttons[PROJECTS + 3];
static int button_count;
static int open_file(void);
static void say_panel(FILE *to);
static void say_state(void) {
  FILE *open = fopen(WORK "/state.part", "w");
  float x, y;
  if (!open) return;
  fprintf(open, "project %s %s\n%s %d of %d\n", projects[project].name, town.root, how_it_goes(), town.done, town.planned > town.done ? town.planned : town.done);
  if (open_file() >= 0) fprintf(open, "open %s\n", town.houses[open_file()].path);
  for (int i = 0; i < town.trouble_count; ++i) fprintf(open, "error %s:%d %s\n", town.houses[town.troubles[i].file].path, town.troubles[i].line, town.troubles[i].said);
  for (int i = 0; i < button_count; ++i) fprintf(open, "button %d %d %s\n", buttons[i].x + buttons[i].wide / 2, buttons[i].y + buttons[i].high / 2, buttons[i].name);
  static const char *const states[] = {"lot", "waits", "builds", "stands", "burns", "garden"};
  for (int i = 0; i < town.count; ++i) if (town.houses[i].folder >= 0 && seen_at(vec3(town.houses[i].x, town.houses[i].shown, town.houses[i].z), &x, &y, NULL)) fprintf(open, "house %.0f %.0f %s %.0f %s\n", x, y, states[town.houses[i].state], town.houses[i].shown, town.houses[i].path);
  say_panel(open);
  fprintf(open, "presses %d, the last at %d %d\n", presses.count, presses.x, presses.y);
  fprintf(open, "frames %d, the last %.1f s ago%s\n", pictures.count, clock_now() - pictures.last, pictures.shown ? "" : ", not told FRAME since");
  fclose(open), rename(WORK "/state.part", WORK "/state");
}

static int busy(void) {
  int count = 0;
  for (int i = 0; i < JOBS; ++i) count += town.jobs[i].id != 0;
  return count;
}

static void make_frame(shown_frame *f, int width, int height, double now) {
  const float time = (float)(now - began_at), aspect = (float)width / (float)height, l = lens();
  memset(f, 0, sizeof(*f));
  const vec none = vec3(0, 0, 0), x = plus(plus(none, right_, l / aspect), forward_, eye.beside), y = plus(plus(none, up_, l), forward_, eye.over);
  matrix(f->view, x, y, none, forward_, -dot(x, eye_at), -dot(y, eye_at), 2, -dot(forward_, eye_at));
  memcpy(f->mirrored, f->view, sizeof(f->view)); /* the world upside down below the water's face, at -7 */
  for (int r = 0; r < 4; ++r) f->mirrored[12 + r] += f->view[4 + r] * -14, f->mirrored[4 + r] = -f->view[4 + r];
  const vec sun = unit(sun_stands(night));
  const ink shine = sun_colour(night);
  const vec sx = unit(cross(vec3(0, 1, 0), sun)), sy = cross(sun, sx);
  const vec middle = vec3(over.x, 0, over.z);
  const float reach = over.half * 1.45f, deep = over.half * 1.6f + 400;
  matrix(f->sun_view, plus(none, sx, 1 / reach), plus(none, sy, 1 / reach), plus(none, sun, -0.5f / deep), none, -dot(sx, middle) / reach, -dot(sy, middle) / reach, 0.5f + 0.5f * dot(sun, middle) / deep, 1);
  memcpy(f->over, (float[]){over.x, over.z, over.half, crowned > 0 ? (float)(now - crowned) : 1000}, 16), memcpy(f->lands, town.land, 32);
  memcpy(f->eye, (float[]){eye_at.x, eye_at.y, eye_at.z, time}, 16);
  memcpy(f->sun, (float[]){sun.x, sun.y, sun.z, sun_shines(night)}, 16);
  memcpy(f->light, (float[]){shine.red, shine.green, shine.blue, night}, 16);
  memcpy(f->size, (float[]){(float)width, (float)height, town.side, 1}, 16);
  memcpy(f->chosen, (float[]){(float)(hovered >= 0 ? hovered : open_file()) + 1, tallest, town.building ? held_in(0.55f, 0.55f + 0.06f * (float)busy(), 1) : 0.6f, 0}, 16);
  memcpy(f->right, (float[]){right_.x, right_.y, right_.z, eye.beside}, 16), memcpy(f->up, (float[]){up_.x, up_.y, up_.z, eye.over}, 16);
  memcpy(f->forward, (float[]){forward_.x, forward_.y, forward_.z, l}, 16);
}

/* A folder's houses are of one kind; a great folder has several kinds, by the names' letters. */
static float district(const house *h) {
  if (h->folder < 0) return 0;
  const int part = town.folders[h->folder].count > 60 ? h->name[0] % 32 / 5 : 0;
  return hash((float)h->folder * 1.13f + (float)part * 0.37f + 0.2f);
}

/* The largest program: what all of it is for. */
static house *tower(void) {
  house *best = NULL;
  for (int i = 0; i < town.count; ++i) if (town.houses[i].kind == PROGRAM && !strstr(town.houses[i].path, ".a") && (!best || town.houses[i].size > best->size)) best = &town.houses[i];
  return best;
}

/* Whether the open file's house has others to show, before which the rest goes dim: a header its readers, a source its headers. */
static bool points_out(void) { return open_file() >= 0 && !town.building && (town.houses[open_file()].readers || town.houses[open_file()].read_count); }
static bool points_at(int i) {
  const house *c = &town.houses[open_file()], *h = &town.houses[i];
  return c->kind == HEADER ? h->kind == SOURCE && reads(h, open_file()) : c->kind == SOURCE && h->kind == HEADER && reads(c, i);
}

static void make_scene(double now, float passed) {
  const float time = (float)(now - began_at);
  line_count = spark_count = 0;
  tallest = 0;
  city.time = time, city.night = night, city.side = town.side, largest = tower() ? tower()->size : 0;
  for (int i = 0; i < town.count; ++i) if (town.houses[i].kind != PROGRAM) tallest = fmaxf(tallest, height_of(&town.houses[i]));
  for (int i = 0; i < town.count && i < MOST_HOUSES; ++i) {
    house *h = &town.houses[i];
    const float want = wanted_height(h, town_time(now)), by = 1 - expf(-passed * (want < h->shown ? 5 : 3));
    if (h->shown - want > 3 && h->kind != PROGRAM) for (int k = 0; k < 2; ++k) /* dust where a house comes down */
      spark(vec3(h->x + (hash(time + (float)(i + k)) - 0.5f) * 3 * h->half, 2 + 9 * hash(time * 1.3f + (float)(i - k)), h->z + (hash(time * 1.7f + (float)(i + k)) - 0.5f) * 3 * h->deep), 5, light(0.16f, 0.13f, 0.10f, 1), 0.35f);
    h->shown += (want - h->shown) * by, h->heat *= expf(-passed * 2.2f);
    if (h->shown < 0.05f && want == 0) h->shown = 0;
    float bright = 1;
    if (points_out() && i != open_file()) bright = points_at(i) || h->state == FAILED ? 1 : 0.16f;
    const int state = h->kind == PROGRAM && h->state != FAILED && town.building && h->shown < tallest ? BUILDS : h->state;
    shown[i] = (shown_house){{h->x, h->z, h->half, h->deep}, {0, h->shown, district(h), 1 + 97 * hash((float)i * 0.317f)}, {(float)h->kind, (float)state, h->heat, bright}};
    if (h->state == BUILDS && h->kind == SOURCE) crane(seen_as(h));
    if (h->state == FAILED) fire(seen_as(h));
  }
  if (crowned > 0 && now - crowned < 9 && tower()) fireworks(seen_as(tower()), (float)(now - crowned));
  birds();
  int flying = 0;
  for (int i = 0; i < MOST_ARCS; ++i) flying += arcs[i].born != 0 && now - arcs[i].born < 1.1;
  const float each = 0.8f * powf(80 / fmaxf((float)flying, 80), 0.7f); /* many side by side would only be white */
  for (int i = 0; i < MOST_ARCS; ++i) {
    const float age = (float)(now - arcs[i].born) / 0.9f;
    if (arcs[i].born == 0 || age > 1.25f) continue;
    const vec a = top_of(&town.houses[arcs[i].from]), b = top_of(&town.houses[arcs[i].to]);
    const float far = sqrtf((a.x - b.x) * (a.x - b.x) + (a.z - b.z) * (a.z - b.z)), k = points_out() && arcs[i].from != open_file() && arcs[i].to != open_file() ? 0.1f * each : each, *ink = inks[arcs[i].lane & 15];
    add_line(a, b, 0.5f, 12 + far * (0.17f + 0.2f * hash((float)i)), ink[0] * k, ink[1] * k, ink[2] * k, age);
  }
  if (points_out()) { /* all it reaches */
    const house *c = &town.houses[open_file()];
    for (int i = 0; i < town.count; ++i) {
      const house *h = &town.houses[i];
      if (!points_at(i)) continue;
      const vec a = top_of(c->kind == HEADER ? c : h), b = top_of(c->kind == HEADER ? h : c);
      const float far = sqrtf((a.x - b.x) * (a.x - b.x) + (a.z - b.z) * (a.z - b.z)), t = time * 0.45f + hash((float)i);
      add_line(a, b, 0.35f, 14 + far * 0.24f, 0.16f, 0.12f, 0.035f, -1);
      add_line(a, b, 0.7f, 14 + far * 0.24f, 1.8f, 1.15f, 0.32f, (t - floorf(t)) * 1.2f);
    }
  }
}

static bool card_answers(void) {
  answered answer;
  if (!all_of(the_card.in, &answer, sizeof(answer), true)) return false;
  card_ms = answer.milliseconds, card_failed = answer.failed;
  if (!answer.failed) whitney_image_surface(window, picture, answer.surface);
  return true;
}
static bool tell_card(int width, int height, float fine, double now) {
  const int wide = (int)fmaxf((float)width * fine, 1), high = (int)fmaxf((float)height * fine, 1);
  asked ask = {(uint32_t)width, (uint32_t)height, (uint32_t)wide, (uint32_t)high, (uint32_t)town.count, line_count, spark_count, (uint32_t)town.road_count, {{0}}};
  make_frame(&ask.frame, wide, high, now);
  const bool same = the_card.size[0] == ask.width && the_card.size[1] == ask.height && the_card.size[2] == ask.wide;
  memcpy(the_card.size, &ask.width, sizeof(the_card.size));
  /* The words are drawn while the card's process draws the city: its answer is read a picture later, but for a new size. */
  if ((the_card.asked && !card_answers()) || !all_of(the_card.out, &ask, sizeof(ask), false) || !all_of(the_card.out, shown, ask.houses * sizeof(*shown), false) || !all_of(the_card.out, lines, ask.lines * sizeof(*lines), false) ||
      !all_of(the_card.out, sparks, ask.sparks * sizeof(*sparks), false) || !all_of(the_card.out, town.roads, ask.roads * sizeof(road), false) || (!same && !card_answers())) {
    close(the_card.in), close(the_card.out), the_card.in = -1;
    return false;
  }
  the_card.asked = same;
  return !card_failed;
}

/* The card reads its shaders while the city is walked round already; false until it draws. */
static bool card_draws_now(void) {
  if (card_failed) return false;
  if (the_card.in < 0) { card_failed = !card_starts(SHARE "city.wgsl"); return false; }
  struct pollfd says = {the_card.in, POLLIN, 0};
  if (the_card.ready || poll(&says, 1, 0) <= 0) return the_card.ready;
  int failed = 0;
  card_failed = !all_of(the_card.in, &failed, sizeof(failed), true) || failed;
  return the_card.ready = !card_failed;
}

/* ---- words over it ---- */

static int wide_of(const char *what) { return (int)ceilf((float)strlen(what) * letter); }
static void put(int x, int middle, const char *what, uint32_t colour) { whitney_text(window, x, middle + font * 3 / 10, what, colour, font); }

static void veil(int x, int y, int wide, int high, uint32_t colour) {
  const whitney_vertex corners[] = {{(float)x, (float)y, 0, 0, colour}, {(float)(x + wide), (float)y, 0, 0, colour}, {(float)(x + wide), (float)(y + high), 0, 0, colour}, {(float)x, (float)(y + high), 0, 0, colour}};
  whitney_triangles(window, corners, (const uint32_t[]){0, 1, 2, 0, 2, 3}, 6, -1, 0, 0, -1, -1);
}

#include "panel.h"
#include "terminal.h"
static struct { int x, y, wide, high; } taken[80];
static int taken_count;
static bool room_for(int x, int y, int wide, int high) {
  if (x < 0 || y < 0 || x + wide > city_wide || y + high > city_high) return false;
  for (int i = 0; i < taken_count; ++i) if (x < taken[i].x + taken[i].wide && taken[i].x < x + wide && y < taken[i].y + taken[i].high && taken[i].y < y + high) return false;
  return true;
}
static void take_room(int x, int y, int wide, int high) {
  if (taken_count < 80) taken[taken_count].x = x, taken[taken_count].y = y, taken[taken_count].wide = wide, taken[taken_count].high = high, ++taken_count;
}

static bool sign(vec at, const char *what, uint32_t colour, float mast) {
  float x, y;
  if (!seen_at(at, &x, &y, NULL)) return false;
  const int wide = wide_of(what) + px(10), high = row - px(3), left = (int)x - wide / 2, top = (int)(y - (float)px(mast)) - high;
  if (!room_for(left, top, wide, high)) return false;
  take_room(left, top, wide, high);
  veil((int)x, top + high, px(1), (int)y - top - high, (colour & 0xffffff) | 0x90000000);
  veil(left, top, wide, high, 0xc0202020), put(left + px(5), top + high / 2, what, colour);
  return true;
}

#include "code.h"
static int open_file(void) { return code.file; }

enum { REBUILD = PROJECTS, TRY, CLOSE }; /* below them, the projects */
static int line_x, line_y; /* where the next button of the line above goes */
static void presses_at(int x, int y, int wide, int high, const char *what, int does) {
  if (button_count < (int)(sizeof(buttons) / sizeof(*buttons))) buttons[button_count].x = x, buttons[button_count].y = y, buttons[button_count].wide = wide, buttons[button_count].high = high, buttons[button_count].what = does, snprintf(buttons[button_count++].name, sizeof(buttons->name), "%s", what);
}
static int button(int x, int y, const char *what, int does, bool lit) {
  const int wide = wide_of(what) + px(16), high = button_high();
  whitney_fill(window, x, y, wide, high, lit ? ACCENT : RAISED), put(x + px(8), y + high / 2, what, lit ? BAR : ACCENT);
  presses_at(x, y, wide, high, what, does);
  take_room(x, y, wide, high);
  return x + wide + px(6);
}

static void in_line(const char *what, int does, bool lit) {
  if (line_x + wide_of(what) + px(28) > city_wide) line_x = px(12), line_y += button_high() + px(6);
  line_x = button(line_x, line_y, what, does, lit);
}

static void time_told(char *to, size_t room, double seconds) {
  if (seconds < 0.1) snprintf(to, room, "%.0f ms", seconds * 1000);
  else if (seconds < 60) snprintf(to, room, "%.1f s", seconds);
  else snprintf(to, room, "%d min %d s", (int)seconds / 60, (int)seconds % 60);
}

static int lanes_top;
static void draw_lanes(double now) {
  now = town_time(now);
  const int width = city_wide, height = city_high;
  int lanes = 1;
  for (int i = 0; i < town.span_count; ++i) if (town.spans[i].lane >= lanes) lanes = town.spans[i].lane + 1;
  for (int i = 0; i < JOBS; ++i) if (town.jobs[i].id && town.jobs[i].lane >= lanes) lanes = town.jobs[i].lane + 1;
  const int each = px(lanes > 8 ? 8 : 11), top = lanes_top = height - lanes * each - px(8);
  veil(0, top - px(6), width, height - top + px(6), 0xc0181818);
  const double end = town.building ? now : town.ended, all = fmax(end - town.began, 1);
  for (int i = 0; i < town.span_count + JOBS; ++i) {
    span s;
    if (i < town.span_count) s = town.spans[i];
    else if (town.jobs[i - town.span_count].id) { const job *j = &town.jobs[i - town.span_count]; s = (span){j->lane, j->file, 0, j->began, now}; }
    else continue;
    const float x0 = (float)((s.began - town.began) / all) * (float)width, x1 = (float)((s.ended - town.began) / all) * (float)width;
    const bool mine = s.file == open_file() || s.file == hovered || (open_file() >= 0 && town.houses[open_file()].kind == HEADER && reads(&town.houses[s.file], open_file()));
    const float *ink = inks[s.lane & 15], shade = 125 + 50 * hash((float)s.file);
    const uint32_t plain = 0xff000000 | (uint32_t)fminf(255, ink[2] * shade) << 16 | (uint32_t)fminf(255, ink[1] * shade) << 8 | (uint32_t)fminf(255, ink[0] * shade), dull = 0xff000000 | (plain >> 2 & 0x3f3f3f);
    whitney_fill(window, (int)x0, top + s.lane * each, (int)fmaxf(x1 - x0 - 1, 1), each - px(1.5f), s.failed ? ALERT : i >= town.span_count ? 0xffe8f4ff : points_out() && !mine ? dull : plain);
  }
  take_room(0, top - px(6), width, height - top + px(6));
}

/* The first of the wordings, longest first, that `room` pixels hold; else the last. */
static const char *fitting(int room, const char *const *words) {
  while (words[1] && (int)strlen(*words) * cell > room) ++words;
  return *words;
}

/* The open file: its name, what the compilers say of it, all its text; or what was built, tried. */
static void draw_panel(double now) {
  char facts[200], wrong[500] = "";
  if (trial.open) {
    draw_trial();
    draw_around(projects[project].name, built_here ? "as it was compiled here" : "as it was compiled with this page", held() ? "Tap the city: closed" : fitting((panel.wide - px(24)), (const char *const[]){"A shell: type on. A click on the city closes it", "A click on the city closes it", NULL}), NULL);
  } else {
    const house *h = &town.houses[code.file];
    const trouble *own = trouble_in(code.file), *any = own ? own : town.trouble_count ? town.troubles : NULL;
    if (own) snprintf(wrong, sizeof(wrong), "Line %d: %s", own->line, own->said);
    else if (any) snprintf(wrong, sizeof(wrong), "%s, line %d: %s", town.houses[any->file].name, any->line, any->said);
    if (h->state == BUILDS) snprintf(facts, sizeof(facts), "%.1f s so far", town_time(now) - h->told);
    else if (code.foreign) snprintf(facts, sizeof(facts), "the compiler's own, read by %d files", h->readers);
    else if (h->kind == HEADER) snprintf(facts, sizeof(facts), "read by %d files", h->readers);
    else if (h->seconds > 0) snprintf(facts, sizeof(facts), "%.1f s, %d headers", h->seconds, h->read_count);
    else snprintf(facts, sizeof(facts), "%s", h->state == WAITS ? "waits for a compiler" : "not compiled here");
    draw_code(own ? own->line : 0);
    draw_around(wide_of(h->path) + 20 * cell < panel.wide ? h->path : h->name, facts,
                code.foreign ? "Only to be read" : held() ? "Tap the city: saved and compiled" : fitting(panel.wide - px(24), (const char *const[]){"Ctrl+S saves and compiles, Escape does so and closes", "Ctrl+S saves, Escape saves and closes", NULL}), *wrong ? wrong : NULL);
  }
  const int x = panel.x + panel.wide - panel.head, y = panel.y; /* its cross */
  const bool over_ = last.x >= (float)x && last.y >= (float)y && last.x < (float)(x + panel.head) && last.y < (float)(y + panel.head);
  whitney_text(window, x + (panel.head - cell) / 2, y + panel.head / 2 + font * 3 / 10, "\u00d7", over_ ? ACCENT : SOFT, font), presses_at(x, y, panel.head, panel.head, "close", CLOSE);
}

static void say_panel(FILE *to) {
  if (!panel.up) return;
  fprintf(to, "panel %d %d %d %d, the city %d %d\n", panel.x, panel.y, panel.wide, panel.high, city_wide, city_high);
  if (bar.grip) fprintf(to, "bar %d %d-%d, the grip %d-%d\n", bar.x + bar.wide / 2, bar.y, bar.y + bar.high, bar.at, bar.at + bar.grip);
  if (trial.open) fprintf(to, "tried\n"), say_trial(to);
  else if (code.row_count) fprintf(to, "lines %d-%d of %d\n", code.rows[(int)code.top].line, code.rows[(int)code.top + panel.rows < code.row_count ? (int)code.top + panel.rows - 1 : code.row_count - 1].line, code.rows[code.row_count - 1].line);
}

static void draw_words(double now) {
  const int width = city_wide, left = px(12);
  char told[600], much[40];
  taken_count = button_count = 0;
  draw_lanes(now);
  line_x = left, line_y = px(10);
  for (int i = 0; i < project_count; ++i) in_line(projects[i].name, i, i == project);
  line_x += px(12), in_line("Rebuild", REBUILD, false);
  if (!strcmp(how_it_goes(), "stands") && *projects[project].tries) in_line("Try it", TRY, trial.open);
  int y = line_y + button_high() + row / 2 + px(4);
  const char *name = projects[project].name;
  time_told(much, sizeof(much), (town.building ? town_time(now) : town.ended) - town.began);
  if (card_failed) snprintf(told, sizeof(told), "The city needs a graphics card: this browser gives none (WebGPU)");
  else if (again.text && again.speed < 1.5) snprintf(told, sizeof(told), "%s: %d of %d files compiled", name, town.done, town.planned);
  else if (again.text) snprintf(told, sizeof(told), "%s's build, %.0f times as fast: %d of %d files compiled", name, again.speed, town.done, town.planned);
  else if (town.building && !town.done && !busy()) snprintf(told, sizeof(told), "%s: make begins", name);
  else if (town.building) snprintf(told, sizeof(told), "%s: %d of %d compiled, %d at work, %s", name, town.done, town.planned > town.done ? town.planned : town.done, busy(), much);
  else if (town.status && town.trouble_count) snprintf(told, sizeof(told), "%s: an error in %s, line %d", name, town.houses[town.troubles[0].file].name, town.troubles[0].line);
  else if (town.status) snprintf(told, sizeof(told), "%s: the build has failed. %s", name, ended_so);
  else if (!town.done) snprintf(told, sizeof(told), "%s stands", name);
  else snprintf(told, sizeof(told), town.done == 1 ? "%s stands: %d file compiled in %s" : "%s stands: %d files compiled in %s", name, town.done, much);
  if ((int)strlen(told) > (width - 2 * left) / cell) told[(width - 2 * left) / cell] = 0;
  veil(left - px(4), y - row / 2, wide_of(told) + px(8), row, VEIL), take_room(left - px(4), y - row / 2, wide_of(told) + px(8), row);
  put(left, y, told, town.status && !town.building ? ALERT : TEXT);
  y += row + px(4);
  if (!panel.up) {
    const char *hint = held() ? "Touch a house: its file opens" : fitting(width - 2 * left, (const char *const[]){"Each house is a file, as high as it took to compile. Click one to change it", "Each house is a file: click one", NULL});
    veil(left - px(4), y - row / 2, wide_of(hint) + px(8), row, VEIL), put(left, y, hint, SOFT), take_room(left - px(4), y - row / 2, wide_of(hint) + px(8), row);
  }
  /* In the city: what burns, who builds, the program, the houses that cost most, the districts. */
  for (int i = 0; i < town.trouble_count; ++i) {
    snprintf(told, sizeof(told), "%s:%d  %.70s", town.houses[town.troubles[i].file].name, town.troubles[i].line, town.troubles[i].said);
    if (narrow() && strlen(told) > 34) told[34] = 0;
    sign(plus(top_of(&town.houses[town.troubles[i].file]), vec3(0, 22, 0), 1), told, ALERT, 30);
  }
  if (hovered >= 0) sign(top_of(&town.houses[hovered]), town.houses[hovered].path, ACCENT, 16);
  if (code.file >= 0) sign(top_of(&town.houses[code.file]), town.houses[code.file].name, ACCENT, 16);
  for (int i = 0; i < town.count; ++i) if (town.houses[i].kind == PROGRAM && !strstr(town.houses[i].path, ".a")) sign(top_of(&town.houses[i]), town.houses[i].path, ACCENT, 20);
  for (int i = 0; i < JOBS; ++i) if (town.jobs[i].id && town.jobs[i].file != code.file) sign(plus(top_of(&town.houses[town.jobs[i].file]), vec3(0, 14, 0), 1), town.houses[town.jobs[i].file].name, TEXT, 14);
  if (!panel.up && now - began_at > 3) {
    int high[4] = {-1, -1, -1, -1};
    for (int i = 0; i < town.count; ++i) {
      if (town.houses[i].kind == PROGRAM || town.houses[i].state == BUILDS) continue;
      for (int k = 0; k < 4; ++k) if (high[k] < 0 || town.houses[i].shown > town.houses[high[k]].shown) { memmove(high + k + 1, high + k, sizeof(int) * (size_t)(3 - k)), high[k] = i; break; }
    }
    for (int k = 0; k < 4; ++k) if (high[k] >= 0 && town.houses[high[k]].shown > 20) {
      time_told(much, sizeof(much), town.houses[high[k]].seconds);
      snprintf(told, sizeof(told), "%s %s", town.houses[high[k]].name, much), sign(top_of(&town.houses[high[k]]), told, TEXT, 14);
    }
  }
  for (int i = 0; i < town.folder_count; ++i) if (town.folders[i].count > 4 && *town.folders[i].name) sign(vec3(town.folders[i].x, 24, town.folders[i].z), town.folders[i].name, SOFT, 8);
}

static void measure(void) {
  font = px(held() ? 14 : 17), row = px(held() ? 23 : 27);
  letter = (float)whitney_text(window, 0, -px(200), "0000000000000000000000000000000000000000", TEXT, font) / 40, cell = (int)ceilf(letter);
}

static void draw(double now) {
  const int width = whitney_width(window), height = whitney_height(window);
  whitney_fill(window, 0, 0, width, height, GROUND);
  if (picture >= 0) whitney_blit(window, 0, 0, width, height, picture, 0);
  place_panel(code.file >= 0 || trial.open, now);
  if (panel.up) whitney_fill(window, city_wide < width ? city_wide : 0, city_wide < width ? 0 : city_high, width, height, GROUND);
  draw_words(now);
  if (panel.up) draw_panel(now);
  whitney_present(window, 0, 0, width, height);
}

/* ---- the hand ---- */

static struct { bool down, moved; float x, y, from_x, from_y, yaw, pitch, away, apart; vec at; int fingers; float at_x[2], at_y[2]; double last; uint32_t first; } hand; /* first: the contact that is down */

/* Its file is written, where it was changed; what depends on it falls at once and make is asked. */
static void saves(void) {
  char path[2200];
  const int file = code.file;
  path_of(file, path, sizeof(path));
  if (!code_saved(path)) return;
  replay_to(1e300);
  const bool all = wants == ALL;
  end_build(), town.planned = 0;
  for (int i = 0; i < town.count; ++i) {
    house *h = &town.houses[i];
    if (h->kind == SOURCE && (i == file || (h->state != LOT && h->state != GARDEN && reads(h, file)))) h->state = WAITS;
    town.planned += h->state == WAITS;
  }
  begins(clock_now()), crowned = 0, wants = all ? ALL : CHANGED, built_here = true;
}

static void leaves(void) {
  if (code.file >= 0) saves(), code_closes(), eye.touched = clock_now();
  trial_closes(), tries = false, bar.held = false;
}

/* The house comes to the middle of what the file's text leaves of the city. */
static void enters(int file) {
  char path[2200];
  const house *h = &town.houses[file];
  if (h->kind == PROGRAM || file == code.file) return;
  leaves(), path_of(file, path, sizeof(path)), code_opens(file, path, trouble_in(file) ? trouble_in(file)->line : 1);
  hovered = -1, eye.to_at = vec3(h->x, h->shown * 0.4f, h->z), eye.to_yaw = eye.yaw, eye.to_pitch = eye.pitch, eye.to_away = eye.away, eye.touched = clock_now();
}

/* A city that stands and is left alone for a while is seen whole again. */
static void draw_back(double now) {
  if (panel.up || town.building || town.status || eye.touched == 0 || now - fmax(eye.rested, crowned) < 15) return;
  const float turns = 6.2831853f * roundf((eye.yaw + 0.32f) / 6.2831853f);
  eye.yaw -= turns, eye.to_yaw = eye.yaw, eye.touched = 0, eye.drawn_back = now;
}
/* A hand or a key; a press, the wheel or a key holds an eye that draws back where it is. */
static void wakes(bool holds) {
  eye.rested = clock_now();
  if (!holds || eye.touched != 0 || eye.rested - eye.drawn_back > 6) return;
  eye.to_yaw = eye.yaw, eye.to_pitch = eye.pitch, eye.to_away = eye.away, eye.to_at = eye.at, eye.touched = eye.rested;
}

static void does(int what) {
  leaves();
  if (what == REBUILD) rebuild();
  else if (what == TRY) tries = true;
  else if (what != CLOSE) open_project(what);
}

static struct { bool held, moved; float y, top; } page;
static bool over_panel; /* the wheel's then */

static void bar_moves(float y) {
  const float to = bar_row(y);
  if (trial.open) trial_scrolls(lroundf(to) - (long)trial_seen().offset);
  else code.to = to;
}
/* The wheel, or a finger, over the panel: so many rows. */
static void panel_turns(float rows) {
  if (!trial.open) { code.to += rows; return; }
  trial.wheel += rows;
  const long whole_ = (long)trial.wheel;
  trial.wheel -= (float)whole_;
  if (whole_) trial_scrolls(whole_);
}

static void pointer(const whitney_record *r) {
  const float x = (float)r->x, y = (float)r->y;
  over_panel = in_panel(x, y), last.x = x, last.y = y;
  const bool primary = r->flags & DOLLY_ARETHA_PRIMARY;
  const int finger = hand.down && r->a != hand.first && !primary ? 1 : 0;
  if (r->action == DOLLY_ARETHA_PRESS) {
    ++presses.count, presses.x = r->x, presses.y = r->y;
    for (int i = 0; i < button_count && !finger; ++i) if (r->x >= buttons[i].x && r->x < buttons[i].x + buttons[i].wide && r->y >= buttons[i].y && r->y < buttons[i].y + buttons[i].high) return does(buttons[i].what);
    if (!finger && in_bar(x, y)) { bar_pressed(y), bar_moves(y); return; }
    if (!finger && in_panel(x, y)) { page.held = true, page.moved = false, page.y = page.top = y; return; }
    if (finger) hand.fingers = 2, hand.apart = 0;
    else hand.first = r->a, hand.fingers = 1, hand.down = true, hand.moved = false, hand.from_x = x, hand.from_y = y, hand.yaw = eye.to_yaw, hand.pitch = eye.to_pitch;
    hand.at_x[finger] = x, hand.at_y[finger] = y;
    return;
  }
  if (bar.held) {
    if (r->action == DOLLY_ARETHA_MOVE) bar_moves(y);
    else if (r->action == DOLLY_ARETHA_RELEASE) bar.held = false;
    return;
  }
  if (page.held && r->action == DOLLY_ARETHA_MOVE) {
    if (page.moved || fabsf(y - page.y) > 8 * scale) page.moved = true, panel_turns((page.top - y) / (float)panel.each), page.top = y;
    return;
  }
  if (page.held && r->action == DOLLY_ARETHA_RELEASE) {
    page.held = false;
    if (!page.moved && code.file >= 0) code.cursor = place_at((int)floorf(code.top + (y - (float)panel.in_y) / (float)panel.each), (int)((x - (float)code.x) / letter + 0.3f)), code.typed = clock_now();
    return;
  }
  if (r->action == DOLLY_ARETHA_MOVE) {
    hand.at_x[finger] = x, hand.at_y[finger] = y, hand.x = x, hand.y = y;
    if (!hand.down) { hovered = x < (float)city_wide && y < (float)lanes_top ? house_at(x, y) : -1; return; }
    if (hand.fingers == 2) {
      const float apart = hypotf(hand.at_x[0] - hand.at_x[1], hand.at_y[0] - hand.at_y[1]);
      if (hand.apart == 0) hand.apart = apart, hand.away = eye.to_away;
      eye.to_away = held_in(60, hand.away * hand.apart / fmaxf(apart, 1), over.half * 5), hand.moved = true, eye.touched = clock_now();
      return;
    }
    const float dx = (x - hand.from_x) / scale, dy = (y - hand.from_y) / scale;
    if (fabsf(dx) + fabsf(dy) > 6) hand.moved = true, hovered = -1;
    if (hand.moved) eye.to_yaw = hand.yaw - dx * 0.0055f, eye.to_pitch = held_in(0.03f, hand.pitch + dy * 0.0045f, 1.45f), eye.touched = clock_now();
    return;
  }
  if (r->action == DOLLY_ARETHA_RELEASE && hand.down) {
    if (hand.fingers == 2 || hand.moved) { hand.down = false; return; }
    hand.down = false;
    if (x >= (float)city_wide || y >= (float)city_high) { leaves(); return; }
    if (y >= (float)lanes_top) {
      const double end = town.building ? town_time(clock_now()) : town.ended, at = town.began + (end - town.began) * x / city_wide;
      int lanes = 1;
      for (int i = 0; i < town.span_count; ++i) if (town.spans[i].lane >= lanes) lanes = town.spans[i].lane + 1;
      const int lane = ((int)y - lanes_top) / px(lanes > 8 ? 8 : 11);
      for (int i = 0; i < town.span_count; ++i) if (town.spans[i].lane == lane && town.spans[i].began <= at && town.spans[i].ended >= at) { enters(town.spans[i].file); return; }
      return;
    }
    const int file = house_at(x, y);
    if (file >= 0) enters(file);
    else leaves();
  }
}

static void key(const whitney_record *r) {
  if (!panel.up || (r->type == DOLLY_ARETHA_KEY && r->action == DOLLY_ARETHA_RELEASE)) return;
  const char *text = (const char *)r->data;
  const size_t length = r->type == DOLLY_ARETHA_TEXT ? r->text_length : r->key_length;
  const bool control = r->modifiers & (DOLLY_ARETHA_CONTROL | DOLLY_ARETHA_META);
  if (trial.open) {
    static char clip[262145];
    const long got = control && length == 1 && (*text | 32) == 'v' ? whitney_clip_read(clip, sizeof(clip) - 1) : 0;
    if (got > 0) trial_sends(clip, (size_t)got);
    else if (r->type == DOLLY_ARETHA_TEXT) trial_sends(text + r->key_length + r->code_length, length), trial_ends();
    else trial_keyed(r);
  } else if (code.file < 0) return;
  else if (r->type == DOLLY_ARETHA_TEXT) changes(code.cursor, 0, text + r->key_length + r->code_length, length);
  else if (length == 6 && !memcmp(text, "Escape", 6)) leaves();
  else if (control && length == 1 && (*text | 32) == 's') saves();
  else if (control && length == 1 && (*text | 32) == 'v') {
    static char clip[262145];
    const long got = whitney_clip_read(clip, sizeof(clip) - 1);
    if (got > 0) changes(code.cursor, 0, clip, (size_t)got);
  } else code_key(text, length, r->modifiers);
}

static bool read_projects(const char *path) {
  FILE *open = fopen(path, "r");
  char line[1300];
  while (open && project_count < PROJECTS && fgets(line, sizeof(line), open)) {
    __typeof__(projects[0]) *p = &projects[project_count];
    char *at = line, *part;
    line[strcspn(line, "\n")] = 0;
    if ((part = strsep(&at, "\t")) && *part) snprintf(p->name, sizeof(p->name), "%s", part);
    if ((part = strsep(&at, "\t"))) snprintf(p->folder, sizeof(p->folder), "%s", part);
    if ((part = strsep(&at, "\t"))) snprintf(p->how, sizeof(p->how), "%s", part);
    if ((part = strsep(&at, "\t"))) snprintf(p->tries, sizeof(p->tries), "%s", part);
    project_count += *p->folder != 0;
  }
  if (open) fclose(open);
  return project_count > 0;
}

int main(int count, char **arguments) {
  if (count == 3 && !strcmp(arguments[1], "-card")) return card(arguments[2]);
  own_name = arguments[0];
  if (count != 2 || !read_projects(arguments[1])) return fputs("usage: rise PROJECTS\n", stderr), 2;
  mkdir(WORK, 0755);
  signal(SIGPIPE, SIG_IGN);
  window = whitney_open("rise", 1200, 800);
  if (!window) return fputs("rise: no window\n", stderr), 1;
  whitney_command(window, "fill 1");
  happened = happens;
  card_draws_now();
  /* The size its manager gives it, so that the first picture is not of another. */
  struct pollfd sized = {whitney_fd(window), POLLIN, 0};
  for (bool given = false; !given && poll(&sized, 1, 2000) > 0;) {
    whitney_record first;
    while (!given && whitney_read_contacts(window, &first, 1) > 0) {
      if (first.type != DOLLY_ARETHA_RESIZE || first.x <= 0 || first.y <= 0) continue;
      if (first.a) scale = (float)first.a / 1000;
      whitney_resize(window, first.x, first.y), given = true;
    }
  }
  measure(), open_project(0), draw(clock_now()); /* words at once, while the card reads its shaders */
  bool waiting = false;
  float fine = 1;
  for (double last = clock_now(), slow = last, said = 0;;) {
    struct pollfd ready[] = {{whitney_fd(window), POLLIN, 0}, {trial.master, POLLIN, 0}};
    poll(ready, 2, 30);
    whitney_record records[32];
    for (int got; (got = whitney_read_contacts(window, records, 32)) > 0;) for (int i = 0; i < got; ++i) {
      const whitney_record *r = &records[i];
      if (r->type == DOLLY_ARETHA_FRAME) waiting = false;
      else if (r->type == DOLLY_ARETHA_CLOSE) return 0;
      else if (r->type == DOLLY_ARETHA_RESIZE && r->x > 0 && r->y > 0) {
        if (r->a) scale = (float)r->a / 1000;
        whitney_resize(window, r->x, r->y), waiting = false;
      } else if (r->type == DOLLY_ARETHA_POINTER) wakes(r->action == DOLLY_ARETHA_PRESS), pointer(r);
      else if (r->type == DOLLY_ARETHA_DROPPED) hand.down = page.held = bar.held = false;
      else if (r->type == DOLLY_ARETHA_KEY || r->type == DOLLY_ARETHA_TEXT) wakes(true), key(r);
      else if (r->type == DOLLY_ARETHA_SCROLL && over_panel) panel_turns((float)r->y / 1000 * (r->action ? 3 : 1 / (float)panel.each));
      else if (r->type == DOLLY_ARETHA_SCROLL) wakes(true), eye.to_away = held_in(60, eye.to_away * powf(1.0014f, (float)r->y / 1000 * (r->action ? 40 : 1)), over.half * 5), eye.touched = clock_now();
    }
    const double now = clock_now();
    const bool draws = card_draws_now();
    if (again.text && !(again.since > 0) && (draws || card_failed)) again.since = began_at = now;
    take_plan();
    if (again.text) replay_to(town_time(now));
    else take_record();
    int status;
    if (builder && waitpid(builder, &status, WNOHANG) == builder) {
      builder = 0, take_record();
      if (town.building && !wants && !again.text) ends_with(town.done || all_asked || !WIFEXITED(status) || WEXITSTATUS(status) ? 1 : 0, town.heard); /* it ended without a word */
      if (town.status && !town.trouble_count) ends_badly();
    }
    if (!builder && wants) {
      if ((all_asked = wants == ALL)) clears("");
      wants = NOTHING, start_build();
    }
    trial_reads(now), reaps_trial();
    if (tries && !builder && !wants && !town.building && !again.text) {
      tries = false;
      if (!town.status) trial_opens(town.root, projects[project].tries);
    }
    if (was_building && !town.building && !town.status && town.done) crowned = now;
    else if (town.building) crowned = 0;
    was_building = town.building;
    draw_back(now);
    pictures.shown = !waiting; /* Told whether it draws or not: a picture that stands still is seen there. */
    if (now - said > 0.5) said = now, say_state();
    if (!waiting) {
      const float passed = held_in(0, (float)(now - last), 0.1f);
      last = now;
      measure();
      const float flight = now - began_at < 9 && eye.touched == 0 ? 0.55f : now - eye.drawn_back < 6 && eye.touched == 0 ? 0.9f : 5, by = 1 - expf(-passed * flight);
      if (now - eye.touched > 25 && !panel.up) eye.to_yaw = mixed(eye.to_yaw, -0.32f + 0.30f * sinf((float)(now - began_at) * 0.05f), 1 - expf(-passed * 0.4f));
      eye.yaw = mixed(eye.yaw, eye.to_yaw, by), eye.pitch = mixed(eye.pitch, eye.to_pitch, by), eye.away = mixed(eye.away, eye.to_away, by);
      const float all_wide = (float)whitney_width(window), all_high = (float)whitney_height(window); /* the city's middle, in what the panel leaves */
      const float beside = narrow() || !panel.up ? 0 : (float)city_wide / all_wide - 1, over_ = narrow() && panel.up ? held_in(0, 1 - (float)(lanes_top - 2 * button_high()) / all_high, 0.6f) : 0;
      eye.beside = mixed(eye.beside, beside, by), eye.over = mixed(eye.over, over_, by), eye.at = plus(eye.at, plus(eye.to_at, eye.at, -1), by);
      look_over();
      if (eye.touched == 0) eye.to_at = vec3(front.x * (narrow() ? 0.2f : 1), fmaxf(front.half * 0.06f, tallest * (tallest > town.side ? 0.55f : 0.3f)), front.z), eye.to_away = front.half * (narrow() ? 2.7f : eye.drawn_back > 0 ? 2.2f : 1.75f) * (1 - eye.beside);
      if (crowned > 0 && now - crowned < 7 && eye.touched == 0 && tower()) { /* The eye goes to what has been made. */
        const house *made_ = tower();
        eye.to_at = vec3(made_->x, made_->shown * 0.95f, made_->z), eye.to_away = fmaxf(made_->shown * 2.6f, 190), eye.to_pitch = 0.16f;
      } else if (eye.touched == 0) eye.to_pitch = narrow() ? 0.75f : 0.42f;
      /* Night while it is built, dawn as its end comes near; a short build is an evening. */
      const float far = town.planned ? held_in(0, (float)town.done / (float)town.planned * 2 - 1, 1) : 0;
      const float dawn = !town.building ? town.status || (crowned > 0 && now - crowned < 5) ? 0.72f : 0 : town.planned < town.count / 8 ? 0.5f : 1 - 0.5f * far;
      night += held_in(-passed * 0.16f, dawn - night, passed * 0.2f);
      see();
      /* Fewer pixels where the card takes longer than a frame has. */
      if (now - slow > 1.5) {
        slow = now;
        if (card_ms > 13 && fine > 0.45f) fine *= 0.8f;
        else if (card_ms < 6 && fine < 1) fine = fminf(1, fine * 1.25f);
      }
      const int width = whitney_width(window), height = whitney_height(window);
      if (width != picture_width || height != picture_height) {
        if (picture < 0) picture = whitney_image(window, width, height);
        else whitney_image_resize(window, picture, width, height);
        picture_width = width, picture_height = height;
      }
      make_scene(now, passed);
      if (draws) tell_card(width, height, fine, now);
      draw(now);
      waiting = true, ++pictures.count, pictures.last = now;
    }
  }
}
