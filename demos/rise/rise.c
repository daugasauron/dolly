/* rise: a program being built, as a city.
 *   rise PROJECTS           a line for each: name, folder, the arguments its make takes, what to run once it stands
 * Each file is a house on a lot of its own, for as long as the project has it. A build runs under `seen`, and what the
 * compilers do is seen as they do it: a house goes up while its file is compiled, as high as that takes long; a header is as
 * high as the time all its readers spend in it; the program stands in the middle. An error is a fire in the house it is in.
 * A file that anyone changes is built again, with what depends on it. */
#include "town.h"
extern char **environ;
#include <dolly/audio.h>
#include <ctype.h>
#include "card.h"
#include <poll.h>
#include <signal.h>
#include <sys/wait.h>
#include <whitney.h>

enum { GROUND = 0xff1c1c1c, BAR = 0xff262626, RAISED = 0xff303434, TEXT = 0xffd7e3e8, SOFT = 0xffa6b1b7, QUIET = 0xff6c7377, ACCENT = 0xff5cd4f2, ALERT = 0xff5a6cf0, VEIL = 0xd0202020 };
enum { MOST_ARCS = 3000, PROJECTS = 12 };
#define WORK "/tmp/rise"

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
static struct { char name[60], folder[500], how[400], run[200]; } projects[PROJECTS];
static int project_count, project = -1;
static struct { float yaw, pitch, away, lens; vec at; float to_yaw, to_pitch, to_away; vec to_at, aside /* while a house is chosen */; float beside, over, to_beside, to_over; /* how far the picture's middle is moved, for what covers a part of the window */ double touched, rested /* since when no hand or key came */, drawn_back; } eye = {.lens = 1.75f};
static vec eye_at, right_, up_, forward_;
static struct { int from, to, lane; float heat; double born; } arcs[MOST_ARCS];
static int arc_next;
static int chosen = -1, hovered = -1, followed = -1 /* the eye flew to it */;
static char sought[60]; /* part of a name, typed */
static struct { int file; char *was; size_t length; } broken = {-1};
static double began_at, looked;
static float night = 1, card_ms;
static int picture = -1, picture_width, picture_height;
static pid_t builder;
static bool build_asked, card_failed;
static bool was_building;
static long cursor; /* in the code of the house one is in, -1 for none */
static bool invited, pulled; /* the code of `height` was opened for whoever comes; somebody has pulled a number */
static double crowned; /* when the program stood */
static char plan_path[100];
static double plan_asked; /* 0 once it is known */
static float tallest;
static struct { float x, z, half; } over, front; /* all land; what the eye looks over, one's own town with the shore of the other */

/* Both islands in one square, and the eye's place for all of it. */
static void look_over(void) {
  float low[2] = {1e9f, 1e9f}, high[2] = {-1e9f, -1e9f};
  for (int i = 0; i < 2; ++i) for (int k = 0; k < 2; ++k) if (town.land[i][2] > 0) low[k] = fminf(low[k], town.land[i][k] - town.land[i][2 + k]), high[k] = fmaxf(high[k], town.land[i][k] + town.land[i][2 + k]);
  over.x = (low[0] + high[0]) / 2, over.z = (low[1] + high[1]) / 2, over.half = fmaxf(high[0] - low[0], high[1] - low[1]) / 2;
  front.half = fmaxf(fminf(over.half, town.side * 1.2f), tallest * (tallest > town.side ? 1.15f : 0.85f)), front.x = fminf(over.x, town.side * 0.42f), front.z = 0;
}

static char *whole(const char *path, size_t *length);
static int crowned_house; /* a house that burnt and stands again */
#include "self.h"

static int px(float css) { return (int)(css * scale + 0.5f); }
static bool narrow(void) { return whitney_width(window) < px(760); }
/* A phone's, upright or on its side: smaller words, and buttons as high as a finger needs. */
static bool held(void) { return narrow() || whitney_height(window) < px(480); }
static int button_high(void) { return held() ? px(44) : row + px(4); }

/* Each compiler has a colour of its own, in the city and in its row below. */
static const float inks[16][3] = {{0.25f, 0.85f, 1.15f}, {1.15f, 0.62f, 0.16f}, {0.30f, 1.0f, 0.55f}, {1.1f, 0.34f, 0.42f}, {0.50f, 0.55f, 1.3f}, {1.1f, 0.95f, 0.35f}, {0.95f, 0.42f, 1.05f}, {0.65f, 0.95f, 0.95f}, {0.20f, 0.55f, 1.2f}, {1.2f, 0.45f, 0.20f}, {0.55f, 1.05f, 0.25f}, {1.1f, 0.40f, 0.75f}, {0.40f, 0.95f, 0.85f}, {1.0f, 0.75f, 0.55f}, {0.72f, 0.55f, 1.15f}, {0.85f, 0.95f, 0.60f}};

/* ---- the build ---- */

/* The last build shown once more from its record, faster. The town's time is then the record's. */
static struct { char *text, *at; double from, since, speed; } again;
static double town_time(double now) { return again.text ? again.from + (now - again.since) * again.speed : now; }

static void happens(char what, int from, int to, int lane) {
  if (what != 'H' || town_time(clock_now()) - town.heard > 3) return;
  arcs[arc_next].from = from, arcs[arc_next].to = to, arcs[arc_next].born = clock_now(), arcs[arc_next].heat = 1, arcs[arc_next].lane = lane;
  arc_next = (arc_next + 1) % MOST_ARCS;
}

static void replay_to(double when) {
  while (again.text) {
    char *end = strchr(again.at, '\n');
    double at;
    if (!end) { free(again.text), again.text = NULL; return; }
    if (sscanf(again.at + 1, " %lf", &at) == 1 && at > when) return;
    *end = 0, take_line(again.at), again.at = end + 1;
  }
}

/* The files make would compile now wait: their houses come down. */
static bool take_plan(void) {
  FILE *plan = town.began < plan_asked ? NULL : fopen(plan_path, "r"); /* its build is the one now seen */
  static char line[1 << 16];
  if (!plan) return false;
  town.planned = 0;
  while (plan && fgets(line, sizeof(line), plan)) {
    if (!strstr(line, " -c ")) { /* What it makes of them. */
      char *made = strstr(line, " -o "), name[500];
      if (!made && !strncmp(line, "ar ", 3) && (made = strchr(line + 3, ' '))) --made, made -= 2;
      if (made && sscanf(made + 4, "%499s", name) == 1 && *name != '/') add_program(name);
      continue;
    }
    for (char *word = strtok(line, " \t\n"); word; word = strtok(NULL, " \t\n")) {
      if (kind_of(word) != SOURCE) continue;
      const int file = file_at(!strncmp(word, "./", 2) ? word + 2 : word);
      if (file < 0) continue;
      ++town.planned;
      if (town.building && town.houses[file].told < town.began) town.houses[file].state = WAITS;
    }
  }
  return fclose(plan), true;
}

static pid_t runs(const char *command) {
  pid_t child;
  return posix_spawnp(&child, "/bin/slop", NULL, NULL, (char *[]){"slop", "-c", (char *)command, NULL}, environ) ? 0 : child;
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
static void start_build(void) {
  static int nth;
  char command[1600];
  if (builder) { build_asked = true; return; }
  build_asked = false;
  snprintf(command, sizeof(command), "cd %s && exec seen make -j%ld %s > " WORK "/log 2>&1", town.root, compilers(), projects[project].how);
  plan_asked = clock_now(), builder = runs(command);
  /* What it will do is asked beside it. */
  snprintf(plan_path, sizeof(plan_path), WORK "/plan-%d", ++nth);
  snprintf(command, sizeof(command), "cd %s && make -n %s > %s.part 2>/dev/null; mv %s.part %s", town.root, projects[project].how, plan_path, plan_path, plan_path);
  runs(command);
}

static void stop_build(void) {
  if (!builder) return;
  int status;
  kill(builder, SIGTERM), waitpid(builder, &status, 0), builder = 0, build_asked = false;
  FILE *open = fopen(getenv("SEEN"), "a");
  if (open) fprintf(open, "Q %.4f 143\n", clock_now()), fclose(open);
}

static bool replays; /* the build that the record tells is to be shown first */
static char *whole(const char *path, size_t *length);
static void open_project(int which) {
  char record[600], shipped[600], *text;
  size_t length;
  replays = false;
  free(again.text), again.text = NULL;
  stop_build();
  if (town.record > 0) close(town.record);
  for (int i = 0; i < town.count; ++i) free(town.houses[i].path), free(town.houses[i].reads);
  for (int i = 0; i < town.folder_count; ++i) free(town.folders[i].name);
  free(town.spans), free(broken.was);
  memset(&town, 0, sizeof(town)), memset(arcs, 0, sizeof(arcs)), broken.file = -1, broken.was = NULL, chosen = hovered = followed = -1;
  project = which, was_building = false, crowned = 0;
  snprintf(town.root, sizeof(town.root), "%s", projects[which].folder);
  /* What was seen of its earlier builds comes again, at once. */
  snprintf(record, sizeof(record), WORK "/%s.seen", projects[which].name);
  if (!strcmp(projects[which].name, "Pasted")) unlink(record);
  snprintf(shipped, sizeof(shipped), "/usr/share/rise/%s.seen", projects[which].name);
  if (access(record, R_OK) && (text = whole(shipped, &length))) { /* built when the image was: its city goes up as it did then */
    FILE *open = fopen(record, "w");
    if (open) fwrite(text, 1, length, open), fclose(open);
    free(text), replays = true;
  }
  setenv("SEEN", record, 1);
  unlink("/tmp/seen"), symlink(record, "/tmp/seen"); /* where a compiler started from anywhere else writes */
  town.record = open(record, O_RDONLY | O_CREAT | O_CLOEXEC, 0644);
  town.self = !strcmp(projects[which].how, "self"), cursor = -1;
  if (town.self) self_opens();
  else walk("");
  lay_out();
  look_over();
  eye.at = vec3(0, town.side * 0.04f, 0);
  eye.yaw = -0.95f, eye.pitch = 0.07f, eye.away = town.side * 1.25f;
  eye.to_yaw = -0.35f, eye.to_pitch = narrow() ? 0.75f : 0.42f;
  began_at = clock_now(), eye.touched = eye.drawn_back = 0;
  if (!town.self && !replays) start_build(); /* It would be the record's last build, with nothing in it. */
}

static void replay(void) {
  size_t length;
  char *text = whole(getenv("SEEN"), &length), *from = text;
  for (char *next = text; next && (next = strstr(next, "\nR "));) from = ++next;
  if (!text || *from != 'R') { free(text); return; }
  double when = 0, end = 0;
  sscanf(from + 1, " %lf", &when);
  for (int i = 0; i < town.count; ++i) {
    house *h = &town.houses[i];
    if (h->kind == HEADER || h->told < when) continue;
    forget_reads(h), h->seconds = 0, h->state = WAITS;
  }
  end = town.ended;
  town.planned = 0;
  for (const char *next = from; (next = strstr(next, "\nB ")); ++next) ++town.planned;
  again.text = text, again.at = from, again.from = when, again.since = clock_now(), again.speed = fmax(1, (end - when) / 14);
  chosen = followed = -1, eye.touched = 0;
}

static bool files_changed(void) {
  bool any = false;
  char path[2200];
  struct stat is;
  for (int i = 0; i < town.count; ++i) {
    house *h = &town.houses[i];
    if (h->kind == PROGRAM) continue;
    snprintf(path, sizeof(path), "%s/%s", town.root, h->path);
    if (stat(path, &is) || (is.st_mtim.tv_sec == h->changed.tv_sec && is.st_mtim.tv_nsec == h->changed.tv_nsec)) continue;
    h->changed = is.st_mtim, h->size = is.st_size, any = true;
  }
  return any;
}

static char *whole(const char *path, size_t *length) {
  FILE *open = fopen(path, "r");
  struct stat is;
  if (!open || fstat(fileno(open), &is)) return open ? fclose(open), NULL : NULL;
  char *text = malloc((size_t)is.st_size + 1);
  text[*length = fread(text, 1, (size_t)is.st_size, open)] = 0;
  return fclose(open), text;
}

static void path_of(int file, char *path, size_t room) { snprintf(path, room, "%s/%s", town.root, town.houses[file].path); }

static void touch_it(int file) {
  char path[2200];
  path_of(file, path, sizeof(path));
  utimensat(AT_FDCWD, path, NULL, 0);
}

static void mend_it(void) {
  char path[2200];
  if (broken.file < 0) return;
  path_of(broken.file, path, sizeof(path));
  FILE *open = fopen(path, "w");
  if (open) fwrite(broken.was, 1, broken.length, open), fclose(open);
  free(broken.was), broken.was = NULL, broken.file = -1;
}

/* A line no compiler takes, at the file's end; inside the guard of a header. */
static void break_it(int file) {
  char path[2200];
  mend_it();
  path_of(file, path, sizeof(path));
  if (!(broken.was = whole(path, &broken.length))) return;
  broken.file = file;
  char *end = broken.was + broken.length, *guard = NULL;
  if (town.houses[file].kind == HEADER) for (char *at = broken.was; (at = strstr(at, "#endif")); ++at) if (at == broken.was || at[-1] == '\n') guard = at;
  const size_t before = guard && end - guard < 200 ? (size_t)(guard - broken.was) : broken.length;
  FILE *open = fopen(path, "w");
  if (!open) return;
  fwrite(broken.was, 1, before, open), fputs("int broken = ; /* rise put this here */\n", open), fwrite(broken.was + before, 1, broken.length - before, open), fclose(open);
}

/* A terminal in the city's right half, where cher and a wide screen have room for both; the city is whole again when it closes. */
static void in_terminal(const char *command) {
  FILE *open = fopen(WORK "/shell", "w");
  if (!open) return;
  fprintf(open, "#!/bin/slop\ncd %s\n%s\nexport SHELL=/bin/slop\nexec /bin/slop\n", town.root, command), fclose(open);
  chmod(WORK "/shell", 0755);
  char *was = getenv("SHELL"), kept[300] = "";
  if (was) snprintf(kept, sizeof(kept), "%s", was);
  setenv("SHELL", WORK "/shell", 1);
  pid_t child;
  posix_spawnp(&child, "/bin/slop", NULL, NULL, (char *[]){"slop", "-c", "cherctl open --beside rise rise-terminal || exec terminal", NULL}, environ);
  setenv("SHELL", *kept ? kept : "/bin/slop", 1);
}

static int line_of(int file) {
  for (int i = 0; i < town.trouble_count; ++i) if (town.troubles[i].file == file) return town.troubles[i].line;
  return 1;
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

static int dearest_header(void) {
  int best = -1;
  for (int i = 0; i < town.count; ++i) if (town.houses[i].kind == HEADER && town.houses[i].folder >= 0 && town.houses[i].readers > 1 && (best < 0 || town.houses[i].seconds > town.houses[best].seconds)) best = i;
  return best;
}

/* Typed letters look for a file's name; Enter goes there. */
static int found_file(void) {
  int best = -1;
  for (int i = 0; *sought && i < town.count; ++i) {
    const char *at = strstr(town.houses[i].name, sought);
    if (at && (best < 0 || strlen(town.houses[i].name) + (at != town.houses[i].name) * 100 < strlen(town.houses[best].name) + (strstr(town.houses[best].name, sought) != town.houses[best].name) * 100)) best = i;
  }
  return best;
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

/* As its function says; a house of other towns as its compiling takes long. */
static float tall_of(const house *h) {
  static float lasting = 30;
  if (!town.self) return height_of(h);
  CITYS(height_, "height", height);
  if (height) lasting = held_in(0, height((float)places[h - town.houses].lines), 900);
  return isfinite(lasting) ? lasting : 0;
}

static float wanted_height(const house *h, double now) {
  if (town.self && h->kind != PROGRAM) return h->state == LOT ? 0 : tall_of(h) * (h->state == BUILDS ? 0.3f : 1);
  if (h->kind == PROGRAM) {
    const bool library = strstr(h->path, ".a") != NULL;
    const float full = fmaxf(tallest * 1.18f, 70) * (library ? 0.45f : 1);
    if (h->state == STANDS && !town.building) return full;
    if (h->state == STANDS && now - h->told < 1) return full;
    return town.planned ? full * (h->state == STANDS && town.planned < 4 ? 1 : fminf((float)town.done / (float)town.planned, 1) * 0.92f) : full;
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

/* What the city's own functions draw with. */
GIVEN void line(vec from, vec to, float wide, float arch, ink colour, float head) { add_line(from, to, wide, arch, colour.red, colour.green, colour.blue, head); }
GIVEN void spark(vec at, float size, ink colour, float hides) { add_spark(at, size, colour.red, colour.green, colour.blue, hides); }
static building seen_as(const house *h) { return (building){{h->x, 0, h->z}, h->half, h->deep, h->shown, hash((float)(h - town.houses) * 0.37f)}; }
typedef void (*for_house)(building);
typedef void (*for_age)(building, float);

static void matrix(float *to, vec x, vec y, vec z, vec w, float tx, float ty, float tz, float tw) {
  const vec all[] = {x, y, z, w};
  const float move[] = {tx, ty, tz, tw};
  for (int r = 0; r < 4; ++r) to[r] = all[r].x, to[4 + r] = all[r].y, to[8 + r] = all[r].z, to[12 + r] = move[r];
}

static const char *how_it_goes(void) { return again.text ? "replays" : town.building ? "building" : !town.builds ? "waits" : town.status ? "failed" : "stands"; }

/* For the state: what arrived here, and what was drawn. */
static struct { int count, x, y; } presses;
static struct { int count; double last; bool shown; } pictures;
static void numbers_told(FILE *to);
/* What is shown, in words, for whoever else works here. */
static struct { int x, y, wide, high, what; char name[24]; } buttons[48];
static int button_count;
static void say_state(void) {
  FILE *open = fopen(WORK "/state.part", "w");
  if (!open) return;
  fprintf(open, "project %s %s\n%s %d of %d\n", projects[project].name, town.root, how_it_goes(), town.done, town.planned > town.done ? town.planned : town.done);
  if (town.self) fprintf(open, "highest %.0f, lights %u, night %.2f, eye %.0f away\n", tallest, spark_count, night, eye.to_away);
  if (chosen >= 0) fprintf(open, "chosen %s\n", town.houses[chosen].path);
  for (int i = 0; i < town.trouble_count; ++i) if (town.troubles[i].file >= 0) fprintf(open, "error %s:%d %s\n", town.houses[town.troubles[i].file].path, town.troubles[i].line, town.troubles[i].said);
  for (int i = 0; i < town.count; ++i) if (town.houses[i].state == FAILED) fprintf(open, "burns %s\n", town.houses[i].path);
  for (int i = 0; i < button_count; ++i) fprintf(open, "button %d %d %s\n", buttons[i].x + buttons[i].wide / 2, buttons[i].y + buttons[i].high / 2, buttons[i].name);
  if (chosen >= 0 && part_of(chosen) >= 0) numbers_told(open);
  fprintf(open, "presses %d, the last at %d %d\n", presses.count, presses.x, presses.y);
  fprintf(open, "frames %d, the last %.1f s ago%s\n", pictures.count, clock_now() - pictures.last, pictures.shown ? "" : ", not told FRAME since");
  fclose(open), rename(WORK "/state.part", WORK "/state");
}

static int busy(void) {
  int count = 0;
  for (int i = 0; i < JOBS; ++i) count += town.jobs[i].id != 0;
  return count;
}

typedef vec (*stands_)(float);
typedef float (*shines_)(float);
typedef ink (*colour_)(float);
static void make_frame(shown_frame *f, int width, int height, double now) {
  const float time = (float)(now - began_at), aspect = (float)width / (float)height, l = lens();
  memset(f, 0, sizeof(*f));
  const vec none = vec3(0, 0, 0), x = plus(plus(none, right_, l / aspect), forward_, eye.beside), y = plus(plus(none, up_, l), forward_, eye.over);
  matrix(f->view, x, y, none, forward_, -dot(x, eye_at), -dot(y, eye_at), 2, -dot(forward_, eye_at));
  memcpy(f->mirrored, f->view, sizeof(f->view)); /* the world upside down below the water's face, at -7 */
  for (int r = 0; r < 4; ++r) f->mirrored[12 + r] += f->view[4 + r] * -14, f->mirrored[4 + r] = -f->view[4 + r];
    CITYS(stands_, "hour", sun_stands);
  CITYS(shines_, "hour", sun_shines);
  CITYS(colour_, "hour", sun_colour);
  const vec sun = sun_stands ? unit(sun_stands(night)) : vec3(0, 1, 0);
  const ink shine = sun_colour ? sun_colour(night) : (ink){1, 1, 1};
  const vec sx = unit(cross(vec3(0, 1, 0), sun)), sy = cross(sun, sx);
  const vec middle = vec3(over.x, 0, over.z);
  const float reach = over.half * 1.45f, deep = over.half * 1.6f + 400;
  matrix(f->sun_view, plus(none, sx, 1 / reach), plus(none, sy, 1 / reach), plus(none, sun, -0.5f / deep), none, -dot(sx, middle) / reach, -dot(sy, middle) / reach, 0.5f + 0.5f * dot(sun, middle) / deep, 1);
  memcpy(f->over, (float[]){over.x, over.z, over.half, crowned > 0 ? (float)(now - crowned) : 1000}, 16), memcpy(f->lands, town.land, 32);
  memcpy(f->eye, (float[]){eye_at.x, eye_at.y, eye_at.z, time}, 16);
  memcpy(f->sun, (float[]){sun.x, sun.y, sun.z, sun_shines ? sun_shines(night) : 0}, 16);
  memcpy(f->light, (float[]){shine.red, shine.green, shine.blue, night}, 16);
  memcpy(f->size, (float[]){(float)width, (float)height, town.side, 1}, 16);
  memcpy(f->chosen, (float[]){(float)(hovered >= 0 ? hovered : chosen) + 1, tallest, town.building ? held_in(0.55f, 0.55f + 0.06f * (float)busy(), 1) : 0.6f, knob}, 16);
  memcpy(f->right, (float[]){right_.x, right_.y, right_.z, eye.beside}, 16), memcpy(f->up, (float[]){up_.x, up_.y, up_.z, eye.over}, 16);
  memcpy(f->forward, (float[]){forward_.x, forward_.y, forward_.z, l}, 16);
}

/* A folder's houses are of one kind; a great folder has several kinds, by the names' letters. */
static float district(const house *h) {
  if (h->folder < 0) return 0;
  const int part = town.folders[h->folder].count > 60 ? h->name[0] % 32 / 5 : 0;
  return hash((float)h->folder * 1.13f + (float)part * 0.37f + 0.2f);
}

static house *tower(void) {
  for (int i = 0; i < town.count; ++i) if (town.houses[i].kind == PROGRAM && !strncmp(projects[project].run, "./", 2) && !strncmp(projects[project].run + 2, town.houses[i].path, strlen(town.houses[i].path))) return &town.houses[i];
  for (int i = 0; i < town.count; ++i) if (town.houses[i].kind == PROGRAM && !strstr(town.houses[i].path, ".a")) return &town.houses[i];
  return NULL;
}

/* Whether the chosen house waits for compilers that are at work elsewhere. */
static bool waits(void) { return chosen >= 0 && !town.self && town.houses[chosen].kind == SOURCE && town.houses[chosen].state == WAITS && busy(); }
/* Whether the chosen house has others to show, before which the rest goes dim. */
static bool points_out(void) { return chosen >= 0 && (waits() || town.houses[chosen].readers || town.houses[chosen].read_count); }
/* Whether it has house `i` to show: a waiting one the compilers' houses, a header its readers, a source its headers. */
static bool points_at(int i) {
  const house *c = &town.houses[chosen], *h = &town.houses[i];
  if (waits()) return h->kind == SOURCE && h->state == BUILDS;
  if (town.self) return reads(c, i) || reads(h, chosen);
  return c->kind == HEADER ? h->kind == SOURCE && reads(h, chosen) : c->kind == SOURCE && h->kind == HEADER && reads(c, i);
}

static void flies(int from, int to, int lane) {
  arcs[arc_next].from = from, arcs[arc_next].to = to, arcs[arc_next].born = clock_now(), arcs[arc_next].heat = 1, arcs[arc_next].lane = lane, arc_next = (arc_next + 1) % MOST_ARCS;
}
/* The windows are as bright as a function was called for the last picture, and calls fly from house to house. The card
 * does not tell its calls: there the names in the code say who calls whom. */
static void lives(double now) {
  static double last;
  const bool turn = now - last > 0.09;
  if (turn) last = now;
  for (int i = 0; i < town.count; ++i) {
    const float lit = called[i].count > 0 ? fminf(1, 0.25f + log10f(called[i].count) * 0.25f) : 0;
    town.houses[i].heat = fmaxf(town.houses[i].heat, lit);
    if (turn && called[i].count > 0 && called[i].by >= 0 && rand() % 8 == 0) flies(called[i].by, i, i % 7);
    if (turn && called[i].count <= 0 && town.houses[i].read_count && rand() % 14 == 0) flies(i, town.houses[i].reads[rand() % town.houses[i].read_count].file, i % 7);
    called[i].count = 0, called[i].by = -1;
  }
}

/* What the city's `sound` says, a fifth of a second ahead. */
typedef float (*sound_)(double);
static void sounds(void) {
  static dolly_audio audio;
  static uint64_t heard;
  static float both[2 * 2048];
  CITYS(sound_, "sound", sound);
  dolly_audio_status is;
  if (!town.self || !sound || (!audio.scope && dolly_audio_open(&audio) < 0)) return;
  while (dolly_audio_get_status(&audio, &is) == 0 && is.queued_frames < DOLLY_AUDIO_RATE / 5) {
    for (int i = 0; i < 2048; ++i, ++heard) {
      const float moved = sound((double)heard / DOLLY_AUDIO_RATE);
      both[2 * i] = both[2 * i + 1] = moved >= -1 && moved <= 1 ? moved : moved > 1 ? 1 : moved < -1 ? -1 : 0;
    }
    if (dolly_audio_write(&audio, both, 2048) < 0) break;
  }
}

static void make_scene(double now, float passed) {
  const float time = (float)(now - began_at);
  line_count = spark_count = 0;
  tallest = 0;
  city.time = time, city.night = night, city.side = town.side;
  if (town.self) lives(now);
  CITYS(for_house, "crane", crane);
  CITYS(for_house, "fire", fire);
  CITYS(for_age, "fireworks", fireworks);
  for (int i = 0; i < town.count; ++i) if (town.houses[i].kind != PROGRAM) tallest = fmaxf(tallest, tall_of(&town.houses[i]));
  for (int i = 0; i < town.count && i < MOST_HOUSES; ++i) {
    house *h = &town.houses[i];
    const float want = wanted_height(h, town_time(now)), by = 1 - expf(-passed * (want < h->shown ? 5 : 3));
    h->shown += (want - h->shown) * by, h->heat *= expf(-passed * 2.2f);
    if (h->shown < 0.05f && want == 0) h->shown = 0;
    float bright = 1;
    if (points_out() && i != chosen) bright = points_at(i) || h->state == FAILED || h->state == BUILDS ? 1 : waits() ? 0.35f : 0.16f;
    const int state = h->kind == PROGRAM && h->state != FAILED && town.building && h->shown < tallest ? BUILDS : h->state;
    shown[i] = (shown_house){{h->x, h->z, h->half, h->deep}, {0, h->shown, district(h), 1 + 97 * hash((float)i * 0.317f)}, {(float)h->kind, (float)state, h->heat, bright}};
    if (h->state == BUILDS && (h->kind == SOURCE || town.self) && crane) crane(seen_as(h));
    if (h->state == FAILED && fire) fire(seen_as(h));
  }
  if (crowned > 0 && now - crowned < 9 && fireworks && (town.self || tower())) fireworks(seen_as(town.self ? &town.houses[crowned_house] : tower()), (float)(now - crowned));
  for (int i = 0; i < town.count && town.self; ++i) { /* Each `void NAME(void)` draws, once a picture. */
    const each_ draws_ = draws_itself(i) ? (each_)dlsym(parts[part_of(i)].library, town.houses[i].name) : NULL;
    if (draws_) draws_();
  }
  int flying = 0;
  for (int i = 0; i < MOST_ARCS; ++i) flying += arcs[i].born != 0 && now - arcs[i].born < 1.1;
  const float each = 0.8f * powf(80 / fmaxf((float)flying, 80), 0.7f); /* many side by side would only be white */
  for (int i = 0; i < MOST_ARCS; ++i) {
    const float age = (float)(now - arcs[i].born) / 0.9f;
    if (arcs[i].born == 0 || age > 1.25f) continue;
    const vec a = top_of(&town.houses[arcs[i].from]), b = top_of(&town.houses[arcs[i].to]);
    const float far = sqrtf((a.x - b.x) * (a.x - b.x) + (a.z - b.z) * (a.z - b.z)), k = points_out() && !waits() && arcs[i].from != chosen && arcs[i].to != chosen ? 0.1f * each : each, *ink = inks[arcs[i].lane & 15];
    add_line(a, b, 0.5f, 12 + far * (0.17f + 0.2f * hash((float)i)), ink[0] * k, ink[1] * k, ink[2] * k, age);
  }
  if (points_out()) { /* all it reaches */
    const house *c = &town.houses[chosen];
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
    close(the_card.in), close(the_card.out), the_card.in = -1, shader_asked = clock_now() + 1;
    return false;
  }
  the_card.asked = same;
  return !card_failed;
}

/* ---- words over it ---- */

static int wide_of(const char *what) { return (int)ceilf((float)strlen(what) * letter); }
static void put(int x, int middle, const char *what, uint32_t colour) { whitney_text(window, x, middle + font * 3 / 10, what, colour, font); }

static void veil(int x, int y, int wide, int high, uint32_t colour) {
  const whitney_vertex corners[] = {{(float)x, (float)y, 0, 0, colour}, {(float)(x + wide), (float)y, 0, 0, colour}, {(float)(x + wide), (float)(y + high), 0, 0, colour}, {(float)x, (float)(y + high), 0, 0, colour}};
  whitney_triangles(window, corners, (const uint32_t[]){0, 1, 2, 0, 2, 3}, 6, -1, 0, 0, -1, -1);
}

static struct { int x, y, wide, high; } taken[80];
static int taken_count;
static bool room_for(int x, int y, int wide, int high) {
  if (x < 0 || y < 0 || x + wide > whitney_width(window) || y + high > whitney_height(window)) return false;
  for (int i = 0; i < taken_count; ++i) if (x < taken[i].x + taken[i].wide && taken[i].x < x + wide && y < taken[i].y + taken[i].high && taken[i].y < y + high) return false;
  return true;
}
static void take_room(int x, int y, int wide, int high) {
  if (taken_count < 80) taken[taken_count].x = x, taken[taken_count].y = y, taken[taken_count].wide = wide, taken[taken_count].high = high, ++taken_count;
}

static int sign_x, sign_y; /* the right upper corner of the last one */
static bool sign(vec at, const char *what, uint32_t colour, float mast) {
  float x, y;
  if (!seen_at(at, &x, &y, NULL)) return false;
  const int wide = wide_of(what) + px(10), high = row - px(3), left = (int)x - wide / 2, top = (int)(y - (float)px(mast)) - high;
  if (!room_for(left, top, wide, high)) return false;
  take_room(left, top, wide, high);
  veil((int)x, top + high, px(1), (int)y - top - high, (colour & 0xffffff) | 0x90000000);
  veil(left, top, wide, high, 0xc0202020), put(left + px(5), top + high / 2, what, colour);
  sign_x = left + wide, sign_y = top;
  return true;
}

#include "code.h"
enum { AS_IT_CAME = 15, AGAIN = 1, REPLAY, TOUCH, BREAK, OPEN, RUN, OUT, DEAREST, FIRST_PROJECT = 20, FIRST_PLACE = 60 };
static int line_x, line_y; /* where the next button of the line above goes */
static int button(int x, int y, const char *what, int does, bool lit) {
  const int wide = wide_of(what) + px(16), high = button_high();
  whitney_fill(window, x, y, wide, high, lit ? ACCENT : RAISED), put(x + px(8), y + high / 2, what, lit ? BAR : ACCENT);
  if (button_count < 48) buttons[button_count].x = x, buttons[button_count].y = y, buttons[button_count].wide = wide, buttons[button_count].high = high, buttons[button_count].what = does, snprintf(buttons[button_count++].name, sizeof(buttons->name), "%s", what);
  take_room(x, y, wide, high);
  return x + wide + px(6);
}

static void in_line(const char *what, int does, bool lit) {
  if (line_x + wide_of(what) + px(28) > whitney_width(window)) line_x = px(12), line_y += button_high() + px(6);
  line_x = button(line_x, line_y, what, does, lit);
}

static void time_told(char *to, size_t room, double seconds) {
  if (seconds < 0.1) snprintf(to, room, "%.0f ms", seconds * 1000);
  else if (seconds < 60) snprintf(to, room, "%.1f s", seconds);
  else snprintf(to, room, "%d min %d s", (int)seconds / 60, (int)seconds % 60);
}

static int by_seconds(const void *a, const void *b) {
  const float one = ((const read_ *)a)->seconds, two = ((const read_ *)b)->seconds;
  return (one < two) - (one > two);
}

static int lanes_top;
static void draw_lanes(double now) {
  if (town.self) { lanes_top = whitney_height(window); return; }
  now = town_time(now);
  const int width = whitney_width(window), height = whitney_height(window);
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
    const bool mine = s.file == chosen || s.file == hovered || (chosen >= 0 && town.houses[chosen].kind == HEADER && reads(&town.houses[s.file], chosen));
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

static void numbers_told(FILE *to) {
  const place *is = &places[chosen];
  const part_ *p = &parts[is->part];
  fprintf(to, "%s after %.2f s\n", *p->trouble ? p->trouble : "taken in", p->shader ? shader_took : p->took);
  for (int i = page.top; i < row_count && (i - page.top) * page.row < page.high; ++i) for (int k = 0; k < rows[i].count; ++k) {
    size_t from;
    int length;
    if (looks[rows[i].from + (size_t)k - is->from] != NUMBER || !number_at(p->text, rows[i].from + (size_t)k, &from, &length)) continue;
    fprintf(to, "number %d %d %.*s\n", page.x + (int)(((float)(rows[i].indent + k) + (float)length / 2) * letter), page.y + (i - page.top) * page.row + page.row / 2, length, p->text + from), k += length;
  }
}

/* Where a hand does most, at the foot of each house's code. */
static const struct { const char *file, *what; } best[] = {{"height/height", "Height"}, {"rain/rain", "Rain"}, {"fireworks/festival", "Fireworks"}, {"hour/hour", "Time of day"},
  {"sea/waves", "Waves"}, {"streets/cars", "Traffic"}, {"houses/windows", "Windows"}, {"sound/bells", "Sound"}, {"yours/yours", "Your own"}};
static int panel_top; /* what lies above it is the city's */
static int draw_best(int left, int wide, int bottom, bool measures) {
  int x = left + px(10), y = 0, line = button_high() + px(6);
  for (int pass = measures ? 0 : 1, high = 0; pass < 2; ++pass, high = y + line, x = left + px(10), y = 0) {
    if (pass && measures) return high;
    for (size_t i = 0; i < sizeof(best) / sizeof(*best); ++i) {
      const int own = wide_of(best[i].what) + px(22), file = file_at(best[i].file);
      if (file < 0) continue;
      if (x + own > left + wide) x = left + px(10), y += line;
      if (pass) button(x, bottom + y, best[i].what, FIRST_PLACE + (int)i, file == chosen);
      x += own;
    }
  }
  return 0;
}

/* What a house of this city says: its function, and how it stands. */
static void draw_inside(double now, int y) {
  const place *is = &places[chosen];
  const part_ *p = &parts[is->part];
  const house *h = &town.houses[chosen];
  const int width = whitney_width(window), height = whitney_height(window), wide = narrow() ? width : (int)fmaxf((float)width * 0.44f, (float)px(520)), left = width - wide;
  const int foot = draw_best(left, wide, 0, true) + px(6), bar = button_high() + px(12), most = narrow() ? height * 58 / 100 : height - y + row / 2;
  const int needs = bar + row + (row_count + 1) * page.row + px(10) + foot, high = needs > most || !page.row ? most : needs, top = narrow() ? height - high : y - row / 2;
  char told[400];
  panel_top = narrow() ? top : height, take_room(left, top, wide, high);
  veil(left, top, wide, bar + row, 0xf0262626);
  int x = left + px(10);
  x = button(x, top + px(6), "Close", OUT, false);
  if (strcmp(p->text, p->first)) x = button(x, top + px(6), "As it came", AS_IT_CAME, false);
  put(x + px(6), top + bar / 2, h->name, ACCENT);
  const bool works_ = p->shader ? shader_asked || next_card.in >= 0 : p->asked || p->compiler;
  const double took = p->shader ? shader_took : p->took, since = p->shader ? shader_began : p->began;
  if (*p->trouble) snprintf(told, sizeof(told), "%s", p->trouble);
  else if (pull.held && pull.moved && pull.live) snprintf(told, sizeof(told), "The city follows your hand");
  else if (works_ && p->shader) snprintf(told, sizeof(told), "The card takes it in: %.1f s", now - since);
  else if (works_) snprintf(told, sizeof(told), "clang compiles %s.c: %.1f s", p->name, now - since);
  else if (took > 0) snprintf(told, sizeof(told), p->shader ? "%s.wgsl, in the card after %.1f s" : "%s.c, compiled here in %.1f s", p->name, took);
  else snprintf(told, sizeof(told), "%s.%s, line %d: pull a yellow number", p->name, p->shader ? "wgsl" : "c", is->line);
  const int room = (wide - px(20)) / cell;
  if ((int)strlen(told) > room) told[room > 0 ? room : 0] = 0;
  put(left + px(10), top + bar + row / 2, told, *p->trouble ? ALERT : SOFT);
  draw_code(left, top + bar + row, wide, high - bar - row - foot);
  veil(left, top + high - foot, wide, foot, 0xf0262626), take_room(left, top + high - foot, wide, foot), draw_best(left, wide, top + high - foot + px(6), false);
}

static void draw_words(double now) {
  const int width = whitney_width(window), height = whitney_height(window), left = px(12);
  char told[600], much[40];
  taken_count = button_count = 0;
  draw_lanes(now);
  /* Above: what is built, how far it is. */
  line_x = left, line_y = px(10);
  for (int i = 0; i < project_count; ++i) in_line(projects[i].name, FIRST_PROJECT + i, i == project);
  line_x += px(8);
  if (town.self && narrow() && chosen >= 0) ;
  else if (town.self) in_line("Build it all again", AGAIN, false);
  else in_line(town.building ? "Stop" : "Build all again", AGAIN, false);
  if (!town.building && town.builds) in_line("Replay", REPLAY, false);
  if (!town.self && !town.building && town.builds && !town.status && *projects[project].run) in_line("Run it", RUN, false);
  int x, y = line_y + button_high() + row / 2 + px(4);
  time_told(much, sizeof(much), (town.building ? town_time(now) : town.ended) - town.began);
  if (card_failed) snprintf(told, sizeof(told), "The city needs a graphics card: this browser gives none (WebGPU)");
  else if (town.self) snprintf(told, sizeof(told), "This city is drawn by its own houses: %d functions", town.count - 1);
  else if (!town.builds) snprintf(told, sizeof(told), "%s: %d files", projects[project].name, town.count);
  else if (town.building && !town.done && !busy()) snprintf(told, sizeof(told), "%s: make reads its makefile, for %ld compilers", projects[project].name, compilers());
  else if (again.text && again.speed < 1.5) snprintf(told, sizeof(told), "Again: %d of %d compiled, %s", town.done, town.planned, much);
  else if (again.text) snprintf(told, sizeof(told), "Again, %.0f times as fast: %d of %d compiled, %s", again.speed, town.done, town.planned, much);
  else if (town.building) snprintf(told, sizeof(told), "%d of %d compiled, %d compiler%s at work, %s", town.done, town.planned > town.done ? town.planned : town.done, busy(), busy() == 1 ? "" : "s", much);
  else if (town.status) snprintf(told, sizeof(told), town.status == 143 ? "Stopped after %s" : "The build has failed after %s", much);
  else snprintf(told, sizeof(told), town.done == 1 ? "%s stands: %d file compiled in %s" : "%s stands: %d files compiled in %s", projects[project].name, town.done, much);
  veil(left - px(4), y - row / 2, wide_of(told) + px(8), row, VEIL), take_room(left - px(4), y - row / 2, wide_of(told) + px(8), row);
  put(left, y, told, town.status && !town.building ? ALERT : TEXT);
  y += row + px(4);

  if (chosen >= 0 && part_of(chosen) >= 0) draw_inside(now, y);
  else if (chosen >= 0) {
    house *h = &town.houses[chosen];
    const int wide = narrow() ? width - 2 * left : 50 * cell, columns = (wide - px(20)) / cell;
    int lines_ = h->kind == HEADER && h->readers ? 4 : 3, dearest = 0;
    read_ *sorted = NULL;
    if (h->kind == SOURCE && h->read_count) {
      sorted = malloc(sizeof(read_) * (size_t)h->read_count), memcpy(sorted, h->reads, sizeof(read_) * (size_t)h->read_count);
      qsort(sorted, (size_t)h->read_count, sizeof(read_), by_seconds), dearest = h->read_count < 5 ? h->read_count : 5;
    }
    if (!narrow()) { /* As many as there is room for above the lanes. */
      const int fits = (lanes_top - y - row - button_high() - px(12)) / row - lines_;
      dearest = fits < 0 ? 0 : fits < dearest ? fits : dearest;
    }
    lines_ += dearest;
    trouble *t = NULL;
    for (int i = 0; i < town.trouble_count && !t; ++i) if (town.troubles[i].file == chosen) t = &town.troubles[i];
    if (t) lines_ += 2;
    const int high = lines_ * row + button_high() + px(32), top = narrow() ? lanes_top - high - px(14) : y;
    veil(left, top, wide, high, 0xe0202020), take_room(left, top, wide, high);
    int at = top + row / 2 + px(8);
    put(left + px(10), at, h->path, ACCENT), at += row / 2 + px(6);
    x = left + px(10); /* Buttons keep their place whatever is told below them. */
    if (h->kind != PROGRAM) {
      x = button(x, at, "Touch it", TOUCH, false);
      x = button(x, at, broken.file == chosen ? "Mend it" : "Break it", BREAK, broken.file == chosen);
      x = button(x, at, "Open it", OPEN, false);
    } else if (!town.building && town.builds && !town.status && h == tower()) x = button(x, at, "Run it", RUN, true);
    button(x, at, "Close", OUT, false);
    at += button_high() + row / 2 + px(10);
    time_told(much, sizeof(much), h->seconds);
    if (h->kind == HEADER && h->readers) {
      snprintf(told, sizeof(told), "%8d    compiles read it", h->readers), put(left + px(10), at, told, TEXT), at += row;
      snprintf(told, sizeof(told), "%8.2f s  in all", h->seconds), put(left + px(10), at, told, TEXT), at += row;
      snprintf(told, sizeof(told), "%8.2f s  each; a change here starts them again", h->seconds / (float)h->readers), put(left + px(10), at, told, SOFT), at += row;
    } else if (h->kind == HEADER) put(left + px(10), at, "No compile reads it", TEXT), at += row;
    else if (h->kind == SOURCE) {
      const job *j = NULL;
      for (int i = 0; i < JOBS && h->state == BUILDS; ++i) if (town.jobs[i].id && town.jobs[i].file == chosen) j = &town.jobs[i];
      if (j) snprintf(told, sizeof(told), "%8.2f s  in the compiler so far", town_time(now) - j->began);
      else if (h->state == WAITS && busy()) snprintf(told, sizeof(told), "Waits: %d compiler%s for %d files", busy(), busy() == 1 ? "" : "s", town.planned - town.done);
      else if (h->seconds > 0) snprintf(told, sizeof(told), "%8.2f s  in the compiler", h->seconds);
      else snprintf(told, sizeof(told), "No compiler took it");
      put(left + px(10), at, told, TEXT), at += row;
      if (j && j->count) snprintf(told, sizeof(told), "%8d    headers read, the last: %s", j->count, town.houses[j->reads[j->count - 1].file].name), put(left + px(10), at, told, SOFT);
      else if (h->read_count) snprintf(told, sizeof(told), "%8d    headers read, the longest:", h->read_count), put(left + px(10), at, told, SOFT);
      at += row;
      for (int i = 0; i < dearest; ++i, at += row) {
        const char *path = town.houses[sorted[i].file].path;
        const int over_ = (int)strlen(path) - (columns - 13);
        snprintf(told, sizeof(told), "%8.2f s  %s%s", sorted[i].seconds, over_ > 0 ? ".." : "", path + (over_ > 0 ? over_ + 2 : 0)), put(left + px(10), at, told, TEXT);
      }
    } else {
      snprintf(told, sizeof(told), "%.1f MB, put together in %s", (double)h->size / 1e6, much), put(left + px(10), at, told, TEXT), at += 2 * row;
    }
    free(sorted);
    if (t) {
      snprintf(told, sizeof(told), "Line %d: %.*s", t->line, columns, t->said);
      if ((int)strlen(told) > columns) told[columns] = 0;
      put(left + px(10), at, told, ALERT), at += row;
    }
  } else if (dearest_header() >= 0 && !town.building && town.builds && !town.status && !*sought && crowned > 0 && now - crowned > 7) {
    const house *h = &town.houses[dearest_header()]; /* what this build has taught */
    time_told(much, sizeof(much), h->seconds);
    x = button(left - px(4), y - row / 2, h->name, DEAREST, false);
    char whole_[160], brief[80];
    snprintf(whole_, sizeof(whole_), "was read %d times, %s in all: no other file costs this build more reading", h->readers, much);
    snprintf(brief, sizeof(brief), "read %d times, %s", h->readers, much);
    snprintf(told, sizeof(told), "%s", fitting(width - x - px(12), (const char *const[]){whole_, brief, NULL}));
    veil(x, y - row / 2, wide_of(told) + px(8), row, VEIL), put(x + px(4), y, told, SOFT), take_room(x, y - row / 2, wide_of(told), row);
  } else {
    static const char *const by_self[] = {"Go into a house, pull a number or change its code: the compiler in this tab builds it into the running city", "Go into a house and change its code: it is compiled here", "Touch a house and change its code", NULL};
    static const char *const by_mouse[] = {"Each house is a file, as high as the compilers spend time on it. Click one, or type a name. Ctrl+V: your own C or C++",
        "A house is a file: click one, or type a name. Ctrl+V: your own C or C++", "A house is a file: click one, or type a name", NULL};
    static const char *const by_finger[] = {"A house is a file: touch one. Paste your own C or C++", "A house is a file: touch one", NULL};
    const int found = found_file();
    if (found >= 0) snprintf(told, sizeof(told), "Find: %s_  %s, Enter goes there", sought, town.houses[found].name);
    else snprintf(told, sizeof(told), *sought ? "Find: %s_  no such file" : "%s", *sought ? sought : fitting(width - 2 * left, town.self ? by_self : held() ? by_finger : by_mouse));
    const char *hint = told;
    veil(left - px(4), y - row / 2, wide_of(hint) + px(8), row, VEIL), put(left, y, hint, *sought ? ACCENT : SOFT), take_room(left, y - row / 2, wide_of(hint), row);
  }
  /* In the city: what burns, who builds, the program, the houses that cost most, the districts. */
  for (int i = 0; i < town.trouble_count; ++i) {
    snprintf(told, sizeof(told), "%s:%d  %.70s", town.houses[town.troubles[i].file].name, town.troubles[i].line, town.troubles[i].said);
    if (narrow() && strlen(told) > 34) told[34] = 0;
    sign(plus(top_of(&town.houses[town.troubles[i].file]), vec3(0, 22, 0), 1), told, ALERT, 30);
  }
  if (hovered >= 0) sign(top_of(&town.houses[hovered]), town.houses[hovered].path, ACCENT, 16);
  if (chosen >= 0) sign(top_of(&town.houses[chosen]), town.houses[chosen].name, ACCENT, 16);
  const bool runs_ = !town.building && town.builds && !town.status && *projects[project].run;
  for (int i = 0; i < town.count; ++i) {
    const house *h = &town.houses[i];
    if (h->kind != PROGRAM || strstr(h->path, ".a")) continue;
    if (sign(top_of(h), h->path, ACCENT, 20) && runs_ && h == tower() && room_for(sign_x + px(4), sign_y - px(3), 6 * cell + px(16), button_high())) button(sign_x + px(4), sign_y - px(3), "Run it", RUN, true);
  }
  for (int i = 0; i < JOBS; ++i) if (town.jobs[i].id && town.jobs[i].file != chosen) sign(plus(top_of(&town.houses[town.jobs[i].file]), vec3(0, 14, 0), 1), town.houses[town.jobs[i].file].name, TEXT, 14);
  if (chosen < 0 && now - began_at > 3) {
    int high[4] = {-1, -1, -1, -1};
    for (int i = 0; i < town.count; ++i) {
      if (town.houses[i].kind == PROGRAM || town.houses[i].state == BUILDS) continue;
      for (int k = 0; k < 4; ++k) if (high[k] < 0 || town.houses[i].shown > town.houses[high[k]].shown) { memmove(high + k + 1, high + k, sizeof(int) * (size_t)(3 - k)), high[k] = i; break; }
    }
    for (int k = 0; k < 4; ++k) if (high[k] >= 0 && town.houses[high[k]].shown > 20) {
      time_told(much, sizeof(much), town.houses[high[k]].seconds);
      snprintf(told, sizeof(told), town.self ? "%s" : "%s %s", town.houses[high[k]].name, much), sign(top_of(&town.houses[high[k]]), told, TEXT, 14);
    }
  }
  for (int i = 0; i < town.folder_count; ++i) if (town.folders[i].count > 4 && *town.folders[i].name) sign(vec3(town.folders[i].x, 24, town.folders[i].z), town.folders[i].name, SOFT, 8);
  (void)height;
}

static void measure(void) {
  font = px(held() ? 14 : 17), row = px(held() ? 23 : 27);
  letter = (float)whitney_text(window, 0, -px(200), "0000000000000000000000000000000000000000", TEXT, font) / 40, cell = (int)ceilf(letter);
}

static void draw(double now) {
  const int width = whitney_width(window), height = whitney_height(window);
  whitney_fill(window, 0, 0, width, height, GROUND);
  if (picture >= 0) whitney_blit(window, 0, 0, width, height, picture, 0);
  draw_words(now);
  whitney_present(window, 0, 0, width, height);
}

/* ---- the hand ---- */

static struct { bool down, moved; float x, y, from_x, from_y, yaw, pitch, away, apart; vec at; int fingers; float at_x[2], at_y[2]; double last; uint32_t first; } hand; /* first: the contact that is down */

/* The whole city beside a house's code, or over it, however high it grows. */
static bool framed;
static void frames_city(void) {
  const float width = (float)whitney_width(window), height = (float)whitney_height(window), high = fminf(tallest * 1.2f, town.side * 3.4f);
  const float across = town.side * (narrow() ? 1.2f : 1.45f), up = across * sinf(eye.to_pitch) + high * 0.5f * cosf(eye.to_pitch);
  eye.to_away = lens() * fmaxf(across / ((1 - fabsf(eye.to_beside)) * width / height), up / (1 - fabsf(eye.to_over))), eye.to_at = vec3(0, high * 0.5f, 0);
}

static void fly_to(int file) {
  if (town.self) { cursor = -1, scrolled = 0, followed = -1, framed = true, eye.touched = clock_now(), eye.to_pitch = narrow() ? 0.5f : 0.34f, eye.aside = vec3(0, 0, 0); return; }
  followed = file;
  const house *h = &town.houses[file];
  eye.to_at = vec3(h->x, narrow() ? 0 : h->shown * 0.45f, h->z), eye.to_away = narrow() ? fmaxf(210, h->shown * 3.6f) : fmaxf(130, h->shown * 2.2f), eye.aside = vec3(0, 0, 0), eye.touched = clock_now();
}

/* Upright, what is told of a house covers the lower half: one touched there moves up, out from under it. */
static void clear_of_panel(int file, float x, float y) {
  const float height = (float)whitney_height(window);
  const vec d = way_through(x, height * 0.4f);
  if (!narrow() || y < height * 0.48f || d.y > -0.1f) return;
  const house *h = &town.houses[file];
  const vec there = plus(eye_at, d, -eye_at.y / d.y);
  eye.aside = plus(eye.aside, vec3(h->x - there.x, 0, h->z - there.z), 1), followed = -1;
}

/* A city that stands and is left alone for a while is seen whole again. */
static void draw_back(double now) {
  if (town.self ? chosen >= 0 : town.building || !town.builds || town.status || eye.touched == 0 || now - fmax(eye.rested, crowned) < 15) return;
  const float turns = 6.2831853f * roundf((eye.yaw + 0.32f) / 6.2831853f);
  eye.yaw -= turns, eye.to_yaw = eye.yaw, eye.touched = 0, eye.drawn_back = now, eye.aside = vec3(0, 0, 0), followed = -1;
}
/* A hand or a key; a press, the wheel or a key holds an eye that draws back where it is. */
static void wakes(bool holds) {
  eye.rested = clock_now();
  if (!holds || eye.touched != 0 || eye.rested - eye.drawn_back > 6) return;
  eye.to_yaw = eye.yaw, eye.to_pitch = eye.pitch, eye.to_away = eye.away, eye.to_at = eye.at, eye.touched = eye.rested;
}

static void does(int what) {
  if (what >= FIRST_PLACE) { chosen = file_at(best[what - FIRST_PLACE].file); if (chosen >= 0) fly_to(chosen); return; }
  if (what >= FIRST_PROJECT) return open_project(what - FIRST_PROJECT);
  switch (what) {
    case AS_IT_CAME: remembers(part_of(chosen)), puts_back(part_of(chosen), parts[part_of(chosen)].first); break;
    case AGAIN:
      if (town.self) return self_builds();
      if (again.text) return replay_to(1e300);
      if (town.building) return stop_build();
      for (int i = 0; i < town.count; ++i) if (town.houses[i].kind == SOURCE && town.houses[i].read_count + (town.houses[i].seconds > 0)) touch_it(i);
      break;
    case REPLAY: replay(); break;
    case TOUCH: touch_it(chosen); break;
    case BREAK: broken.file == chosen ? mend_it() : break_it(chosen); break;
    case DEAREST: chosen = dearest_header(), fly_to(chosen); break;
    case RUN: in_terminal(projects[project].run); break;
    case OPEN: {
      char command[1200];
      snprintf(command, sizeof(command), "EXINIT=%d vi %s", line_of(chosen), town.houses[chosen].path), in_terminal(command);
      break;
    }
    case OUT: cursor = -1, chosen = followed = -1, eye.touched = 0, eye.to_yaw = -0.35f, eye.to_pitch = narrow() ? 0.75f : 0.42f; break;
    default: break;
  }
  looked = 0;
}

static bool page_held, page_moved, page_over;
static float page_x, page_y;
static int page_from;
static bool in_page(float x, float y) { return chosen >= 0 && part_of(chosen) >= 0 && x >= (float)page.x - px(12) && x < (float)(page.x + page.wide + px(12)) && y >= (float)page.y - px(6) - 2 * row; }

static void pointer(const whitney_record *r) {
  const float x = (float)r->x, y = (float)r->y;
  page_over = in_page(x, y);
  const bool primary = r->flags & DOLLY_ARETHA_PRIMARY;
  const int finger = hand.down && r->a != hand.first && !primary ? 1 : 0;
  if (r->action == DOLLY_ARETHA_PRESS) {
    ++presses.count, presses.x = r->x, presses.y = r->y;
    for (int i = 0; i < button_count && !finger; ++i) if (r->x >= buttons[i].x && r->x < buttons[i].x + buttons[i].wide && r->y >= buttons[i].y && r->y < buttons[i].y + buttons[i].high) return does(buttons[i].what);
    page_held = !finger && in_page(x, y);
    if (page_held) {
      size_t from;
      int length;
      page_x = x, page_y = y, page_from = scrolled, page_moved = false;
      if (number_under(x, y, &from, &length)) remembers(part_of(chosen)), cursor = -1, pull_begins(part_of(chosen), from, length, x);
      hand.first = r->a;
      return;
    }
    if (finger) hand.fingers = 2, hand.apart = 0;
    else hand.first = r->a, hand.fingers = 1, hand.down = true, hand.moved = false, hand.from_x = x, hand.from_y = y, hand.yaw = eye.to_yaw, hand.pitch = eye.to_pitch;
    hand.at_x[finger] = x, hand.at_y[finger] = y;
    return;
  }
  if (page_held && r->action == DOLLY_ARETHA_MOVE) {
    if (pull.held) pull_moves(x);
    else if (page_moved || fabsf(y - page_y) > 8 * scale) page_moved = true, scrolled = page_from + (int)((page_y - y) / (float)page.row);
    return;
  }
  if (page_held && r->action == DOLLY_ARETHA_RELEASE) {
    page_held = false;
    if (pull.held) { pull_ends(); return; }
    const long at_ = byte_at(x, y);
    if (page_moved || at_ < 0) return;
    const place *is = &places[chosen];
    size_t from = (size_t)at_;
    if (from < is->to && looks[from - is->from] == NAME) { /* a call leads to the house it calls */
      const char *text = parts[is->part].text;
      while (from > is->from && word_(text[from - 1])) --from;
      const int to = function_named(is->part, text + from, (int)strspn(text + from, "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_0123456789"));
      if (to >= 0) { chosen = to, fly_to(to); return; }
    }
    cursor = at_, typed = clock_now();
    return;
  }
  if (r->action == DOLLY_ARETHA_MOVE) {
    hand.at_x[finger] = x, hand.at_y[finger] = y, hand.x = x, hand.y = y;
    if (!hand.down) { hovered = y < (float)lanes_top && !in_page(x, y) ? house_at(x, y) : -1; return; }
    if (hand.fingers == 2) {
      const float apart = hypotf(hand.at_x[0] - hand.at_x[1], hand.at_y[0] - hand.at_y[1]);
      if (hand.apart == 0) hand.apart = apart, hand.away = eye.to_away;
      eye.to_away = held_in(60, hand.away * hand.apart / fmaxf(apart, 1), over.half * 5), followed = -1, framed = false, hand.moved = true, eye.touched = clock_now();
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
    if (y >= (float)lanes_top) {
      const double end = town.building ? town_time(clock_now()) : town.ended, at = town.began + (end - town.began) * x / whitney_width(window);
      int lanes = 1;
      for (int i = 0; i < town.span_count; ++i) if (town.spans[i].lane >= lanes) lanes = town.spans[i].lane + 1;
      const int lane = ((int)y - lanes_top) / px(lanes > 8 ? 8 : 11);
      for (int i = 0; i < town.span_count; ++i) if (town.spans[i].lane == lane && town.spans[i].began <= at && town.spans[i].ended >= at) chosen = town.spans[i].file;
      return;
    }
    const int file = house_at(x, y);
    const double now = clock_now();
    if (town.self && file >= 0 && file != chosen && part_of(file) >= 0) fly_to(file);
    else if (town.self && file < 0) eye.touched = now; 
    else if (file >= 0 && file == chosen && now - hand.last < 0.5) fly_to(file);
    else if (file >= 0) clear_of_panel(file, x, y);
    chosen = file, hand.last = now, hovered = -1;
  }
}

/* What is on the clipboard, as a project of one file. */
static void paste(void) {
  static char text[262145];
  const long length = whitney_clip_read(text, sizeof(text) - 1);
  if (length <= 0 || project_count == 0) return;
  text[length] = 0;
  static const char *const plus[] = {"<iostream>", "std::", "class ", "template", "namespace ", "#include <string>", "#include <vector>"};
  bool cpp = false;
  for (size_t i = 0; i < sizeof(plus) / sizeof(*plus); ++i) cpp |= strstr(text, plus[i]) != NULL;
  const char *home = getenv("HOME") ? getenv("HOME") : "/tmp";
  char folder[500], path[600];
  int which = 0;
  while (which < project_count && strcmp(projects[which].name, "Pasted")) ++which;
  if (which == PROJECTS) return;
  if (which == project_count) ++project_count;
  __typeof__(projects[0]) *p = &projects[which];
  memset(p, 0, sizeof(*p));
  snprintf(folder, sizeof(folder), "%s/pasted-%.0f", home, clock_now()), mkdir(folder, 0755);
  strcpy(p->name, "Pasted"), strcpy(p->folder, folder), strcpy(p->run, "./program");
  snprintf(path, sizeof(path), "%s/%s", folder, cpp ? "pasted.cpp" : "pasted.c");
  FILE *open = fopen(path, "w");
  if (open) fwrite(text, 1, (size_t)length, open), fclose(open);
  snprintf(path, sizeof(path), "%s/Makefile", folder);
  if ((open = fopen(path, "w"))) fprintf(open, "program: pasted.o\n\t%s $^ -lm -o $@\npasted.o: pasted.%s\n\t%s -O2 -c $< -o $@\n", cpp ? "c++" : "cc", cpp ? "cpp" : "c", cpp ? "c++ -std=c++20" : "cc"), fclose(open);
  open_project(which);
}

static void key(const whitney_record *r) {
  if (r->type == DOLLY_ARETHA_KEY && r->action == DOLLY_ARETHA_RELEASE) return;
  const char *text = (const char *)r->data;
  if (r->type == DOLLY_ARETHA_KEY && code_key(text, (size_t)r->key_length, r->modifiers)) return;
  const size_t length = strlen(sought);
  static double pasted;
  const bool pastes = r->type == DOLLY_ARETHA_TEXT ? r->text_length > 12 : r->key_length == 1 && (text[0] | 32) == 'v' && (r->modifiers & (DOLLY_ARETHA_CONTROL | DOLLY_ARETHA_META));
  if (pastes && clock_now() - pasted > 1.5) pasted = clock_now(), paste();
  if (r->type == DOLLY_ARETHA_TEXT) return;
  if (r->key_length == 1 && !(r->modifiers & (DOLLY_ARETHA_CONTROL | DOLLY_ARETHA_META))) {
    if (length < sizeof(sought) - 1) sought[length] = text[0], sought[length + 1] = 0;
    hovered = found_file();
  }
  if (r->key_length == 9 && !memcmp(text, "Backspace", 9) && length) sought[length - 1] = 0, hovered = found_file();
  if (r->key_length == 5 && !memcmp(text, "Enter", 5) && found_file() >= 0) chosen = found_file(), fly_to(chosen), hovered = -1, *sought = 0;
  if (r->key_length == 6 && !memcmp(text, "Escape", 6)) cursor >= 0 ? (void)(cursor = -1) : does(OUT);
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
    if ((part = strsep(&at, "\t"))) snprintf(p->run, sizeof(p->run), "%s", part);
    project_count += *p->folder != 0;
  }
  if (open) fclose(open);
  return project_count > 0;
}

/* A folder at home with a makefile is a project too, whoever put it there. */
static void look_for_projects(void) {
  const char *home = getenv("HOME");
  DIR *all = home ? opendir(home) : NULL;
  char path[600];
  for (struct dirent *each; all && project_count < PROJECTS && (each = readdir(all));) {
    const char *name = each->d_name;
    if (*name == '.' || !strncmp(name, "pasted-", 7) || strlen(name) > 24 || name[strspn(name, "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")]) continue;
    snprintf(path, sizeof(path), "%s/%s", home, name);
    int which = 0;
    while (which < project_count && strcmp(projects[which].folder, path)) ++which;
    if (which < project_count) continue;
    strcat(path, "/Makefile");
    if (access(path, R_OK)) continue;
    __typeof__(projects[0]) *p = &projects[project_count++];
    memset(p, 0, sizeof(*p)), strcpy(p->name, name), snprintf(p->folder, sizeof(p->folder), "%s/%s", home, name);
  }
  if (all) closedir(all);
}

/* A source file that was not there when the town was laid out; each is told once. */
static bool file_added(void) {
  static char last[256];
  DIR *all = opendir(town.root);
  bool any = false;
  for (struct dirent *each; all && !any && (each = readdir(all));) {
    any = each->d_name[0] != '.' && kind_of(each->d_name) >= 0 && file_at(each->d_name) < 0 && strcmp(last, each->d_name);
    if (any) snprintf(last, sizeof(last), "%s", each->d_name);
  }
  if (all) closedir(all);
  return any;
}

typedef float (*hour_)(void);
int main(int count, char **arguments) {
  if (count == 3 && !strcmp(arguments[1], "-card")) return card(arguments[2]);
  if (count == 3 && !strcmp(arguments[1], "-compile")) return compiles_all(arguments[2]);
  own_name = arguments[0];
  if (count == 2) return mkdir(WORK, 0755), watches(arguments[1]);
  if (count != 3 || strcmp(arguments[1], "-city") || !read_projects(arguments[2])) return fputs("usage: rise PROJECTS\n", stderr), 2;
  mkdir(WORK, 0755);
  signal(SIGPIPE, SIG_IGN);
  window = whitney_open("rise", 1200, 800);
  if (!window) return fputs("rise: no window\n", stderr), 1;
  whitney_command(window, "fill 1");
  happened = happens;
  open_project(0);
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
  measure(), draw(clock_now()); /* words at once, while the card reads its shaders */
  bool waiting = false;
  float fine = 1;
  for (double last = clock_now(), slow = last, said = 0;;) {
    struct pollfd ready = {whitney_fd(window), POLLIN, 0};
    poll(&ready, 1, 30);
    whitney_record records[32];
    for (int got; (got = whitney_read_contacts(window, records, 32)) > 0;) for (int i = 0; i < got; ++i) {
      const whitney_record *r = &records[i];
      if (r->type == DOLLY_ARETHA_FRAME) waiting = false;
      else if (r->type == DOLLY_ARETHA_CLOSE) return 0;
      else if (r->type == DOLLY_ARETHA_RESIZE && r->x > 0 && r->y > 0) {
        if (r->a) scale = (float)r->a / 1000;
        whitney_resize(window, r->x, r->y), waiting = false;
      } else if (r->type == DOLLY_ARETHA_POINTER) wakes(r->action == DOLLY_ARETHA_PRESS), pointer(r);
      else if (r->type == DOLLY_ARETHA_DROPPED) hand.down = false;
      else if (r->type == DOLLY_ARETHA_KEY || r->type == DOLLY_ARETHA_TEXT) wakes(true), key(r);
      else if (r->type == DOLLY_ARETHA_SCROLL && r->y && page_over && row_count * page.row > page.high) scrolled += (int)(r->y > 0 ? 1 : -1) * (r->action == 1 ? 3 : 1);
      else if (r->type == DOLLY_ARETHA_SCROLL && r->y) wakes(true), eye.to_away = held_in(60, eye.to_away * powf(1.0014f, (float)r->y / 1000 * (r->action == 1 ? 40 : 1)), over.half * 5), followed = -1, framed = false, eye.touched = clock_now();
    }
    const double now = clock_now();
    self_works(now);
    if (again.text) replay_to(town_time(now));
    else take_record();
    if (was_building && !town.building && !town.status && town.done) crowned = now;
    else if (town.building) crowned = 0;
    was_building = town.building;
    draw_back(now);
    if (plan_asked > 0 && take_plan()) plan_asked = 0;
    int status;
    if (builder && waitpid(builder, &status, WNOHANG) == builder) builder = 0, looked = 0;
    if (town.building && !again.text && !builder && now - town.heard > 1.5 && !busy()) town.building = false, town.ended = town.heard;
    if (replays && !again.text && !town.building && town.builds && !builder) replays = false, replay();
    if (town.self && now - looked > 0.6) looked = now, self_changed();
    if (!town.self && !builder && !town.building && now - looked > 0.6) {
      looked = now;
      if (file_added()) open_project(project);
      else if (files_changed() || build_asked) start_build();
    }
    pictures.shown = !waiting; /* Told whether it draws or not: a picture that stands still is seen there. */
    if (now - said > 1.5) said = now, say_state();
    if (!waiting) {
      const float passed = held_in(0, (float)(now - last), 0.1f);
      last = now;
      measure();
      const float flight = now - began_at < 9 && eye.touched == 0 ? 0.55f : now - eye.drawn_back < 6 && eye.touched == 0 ? 0.9f : 5, by = 1 - expf(-passed * flight);
      if (now - eye.touched > 25 && !(town.self && chosen >= 0)) eye.to_yaw = mixed(eye.to_yaw, -0.32f + 0.30f * sinf((float)(now - began_at) * 0.05f), 1 - expf(-passed * 0.4f));
      eye.yaw = mixed(eye.yaw, eye.to_yaw, by), eye.pitch = mixed(eye.pitch, eye.to_pitch, by), eye.away = mixed(eye.away, eye.to_away, by), eye.beside = mixed(eye.beside, eye.to_beside, by), eye.over = mixed(eye.over, eye.to_over, by);
      eye.to_beside = eye.to_over = 0;
      if (town.self && chosen >= 0 && narrow()) eye.to_over = held_in(0, 1 - (float)(panel_top - 2 * button_high()) / (float)whitney_height(window), 0.6f);
      else if (town.self && chosen >= 0) eye.to_beside = -0.44f;
      if (chosen < 0) eye.aside = vec3(0, 0, 0);
      eye.at = plus(eye.at, plus(plus(eye.to_at, eye.aside, 1), eye.at, -1), by);
      look_over();
      if (eye.touched == 0) eye.to_at = vec3(front.x * (narrow() ? 0.2f : 1), fmaxf(front.half * 0.06f, tallest * (tallest > town.side ? 0.55f : 0.3f)), front.z), eye.to_away = front.half * (narrow() ? 2.7f : eye.drawn_back > 0 ? 2.2f : 1.75f);
      if (crowned > 0 && now - crowned < 7 && eye.touched == 0 && tower()) { /* The eye goes to what has been made. */
        const house *made_ = tower();
        eye.to_at = vec3(made_->x, made_->shown * 0.95f, made_->z), eye.to_away = fmaxf(made_->shown * 2.6f, 190), eye.to_pitch = 0.16f, eye.aside = vec3(0, 0, 0);
      } else if (eye.touched == 0) eye.to_pitch = narrow() ? 0.75f : 0.42f;
      if (town.self && chosen >= 0 && framed) frames_city();
      if (followed >= 0) { /* It grows while one looks. */
        const float high = town.houses[followed].shown;
        eye.to_at.y = narrow() ? 0 : high * 0.45f, eye.to_away = fmaxf(eye.to_away, high * 1.9f);
      }
      /* Night while it is built, dawn as its end comes near; a short build is an evening. */
      const float far = town.planned ? held_in(0, (float)town.done / (float)town.planned * 2 - 1, 1) : 0;
      const float dawn = town.builds && !town.building && (!town.status || town.status == 143) ? (crowned > 0 && now - crowned < 5 ? 0.72f : 0) : !town.building ? 1 : town.builds > 1 && town.planned && town.planned < town.count / 8 ? 0.5f : 1 - 0.5f * far;
      night += held_in(-passed * 0.16f, dawn - night, passed * 0.2f);
      if (town.self && !invited && now - began_at > 3.5) { /* The first thing one sees from inside: a number to pull. */
        invited = true;
        int first = file_at("height/height");
        for (int i = 0; i < town.count; ++i) if (town.houses[i].state == FAILED) first = i; /* or what brought it down */
        if (chosen < 0 && eye.touched == 0 && first >= 0) chosen = first, fly_to(chosen);
      }
      CITYS(hour_, "hour", hour);
      if (town.self && hour) night = held_in(0, hour(), 1);
      sounds();
      see();
      /* Fewer pixels where the card takes longer than a frame has. */
      if (now - slow > 1.5) {
        slow = now, look_for_projects();
        if (card_ms > 13 && fine > 0.45f) fine *= 0.8f;
        else if (card_ms < 6 && fine < 1) fine = fminf(1, fine * 1.25f);
      }
      const int width = whitney_width(window), height = whitney_height(window);
      if (width != picture_width || height != picture_height) {
        if (picture < 0) picture = whitney_image(window, width, height);
        else whitney_image_resize(window, picture, width, height);
        picture_width = width, picture_height = height;
      }
      const double begun = clock_now();
      make_scene(now, passed);
      if (the_card.in >= 0) tell_card(width, height, fine, now);
      const double told = clock_now();
      draw(now);
      waiting = true, ++pictures.count, pictures.last = now;
      if (getenv("RISE_SAYS")) {
        static double all, scene, words, since;
        static int frames;
        all += card_ms, scene += told - begun, words += clock_now() - told, ++frames;
        if (now - since > 5) fprintf(stderr, "rise: %.1f frames a second; each %.1f ms by the card's clock, %.1f to ask it, %.1f for the window's words\n", frames / (now - since), all / frames, scene * 1000 / frames, words * 1000 / frames), since = now, all = scene = words = frames = 0;
      }
    }
  }
}
