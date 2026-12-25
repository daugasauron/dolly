/* The town whose houses are the functions that draw it. Its files are the project's (city/): each .c is compiled in this tab
 * into a library of its own and loaded into the running program, the .wgsl files together are the card's program. What stands
 * goes on until the next is ready, so nothing stops; what does not compile burns, and the city keeps the last that did. */
#include <dlfcn.h>
#include <sys/types.h>

#define CAME "/usr/share/rise/city" /* as it came, compiled */
enum { PARTS_ = 48, CODE_ROOM = 1 << 16 };
typedef struct {
  char name[60];
  bool shader;
  char *text, *first;         /* now, and as it came */
  size_t length;
  struct timespec changed;
  void *library;              /* what runs of it, from which file and since when; it has stood for some seconds */
  char runs[300];
  double since;
  bool stood;
  pid_t compiler;
  int says, version;
  char said[6000];
  size_t said_count;
  double asked, began, took;  /* asked: when it is to be compiled next, 0 for not */
  bool with_knob;             /* the one at work reads the number from the hand */
  int failed_line;
  char trouble[200];
} part_;
static part_ parts[PARTS_];
static int part_count;
/* A house of this town: a function, from its comment to its last brace. */
typedef struct { int part; size_t from, body, to; int line, lines, calls[40], call_count; } place;
static place places[FILES];

typedef struct { float red, green, blue; } ink;
typedef struct { vec foot; float half, deep, tall, number; } building;
__attribute__((visibility("default"))) struct { float time, night, side, storm; } city;
__attribute__((visibility("default"))) float knob;

static int part_of(int file) { return town.self && town.houses[file].kind != PROGRAM ? places[file].part : -1; }

/* ---- what the running functions tell: rise compiles them with COUNTED (city.h) behind each first brace ---- */

static struct { float count; int by; } called[FILES];
static int within[64], within_count;
#define GIVEN __attribute__((visibility("default")))
GIVEN int *enters(int *own, const char *name) {
  for (int i = 0; !*own && i < town.count; ++i) if (part_of(i) >= 0 && !parts[part_of(i)].shader && !strcmp(town.houses[i].name, name)) *own = i + 1;
  const int house = *own - 1;
  if (house >= 0) ++called[house].count, called[house].by = within_count > 0 && within_count <= 64 ? within[within_count - 1] : -1;
  if (within_count < 64) within[within_count] = house;
  ++within_count;
  return own;
}
GIVEN void leaves(int **own) { (void)own, --within_count; }

/* ---- a file's functions ---- */

static bool word_(char c) { return isalnum((unsigned char)c) || c == '_'; }
/* The end of a comment or string that begins at `at`, or `at`. */
static size_t past(const char *text, size_t at) {
  if (text[at] == '/' && text[at + 1] == '/') return at + strcspn(text + at, "\n");
  if (text[at] == '/' && text[at + 1] == '*') { const char *end = strstr(text + at + 2, "*/"); return end ? (size_t)(end - text) + 2 : strlen(text); }
  return at;
}
/* The next function's name, body and end from `at`; false behind the last. */
static bool next_function(const char *text, bool shader, size_t at, char *name, size_t room, size_t *begins, size_t *body, size_t *to) {
  const size_t first = at ? at + strcspn(text + at, "\n") + 1 : 0; /* the line after the last one */
  for (; text[at]; ++at) {
    const size_t on = past(text, at);
    if (on != at) { at = on - 1; continue; }
    if (text[at] != '{') continue;
    int deep = 0;
    size_t end = at;
    for (; text[end]; ++end) {
      const size_t over_ = past(text, end);
      if (over_ != end) { end = over_ - 1; continue; }
      deep += (text[end] == '{') - (text[end] == '}');
      if (!deep) break;
    }
    size_t line = at;
    while (line && text[line - 1] != '\n') --line;
    const char *sign = shader ? strstr(text + line, "fn ") : strchr(text + line, '(');
    if (sign && sign < text + at && (shader || (isalpha((unsigned char)text[line]) && !strstr(text + line, "struct ")) || (!shader && sign < text + at && text[line] != ' ' && strncmp(text + line, "typedef", 7)))) {
      const char *from = sign + 3;
      if (!shader) for (from = sign; from > text + line && word_(from[-1]);) --from;
      size_t length = 0;
      while (word_(from[length])) ++length;
      snprintf(name, room, "%.*s", (int)length, from);
      while (line > 1 && line > first && text[line - 2] != '\n') for (--line; line && text[line - 1] != '\n';) --line; /* with what is told above it */
      return *begins = line, *body = at, *to = text[end] ? end + 1 : end, true;
    }
    at = text[end] ? end : end - 1;
  }
  return false;
}

/* Where each function stands in its file now. */
static void find_functions(int part, bool adds) {
  part_ *p = &parts[part];
  char name[80], path[200];
  size_t at = 0, begins, body, to;
  while (next_function(p->text, p->shader, at, name, sizeof(name), &begins, &body, &to)) {
    snprintf(path, sizeof(path), "%s/%s", p->name, name);
    const int file = adds ? add_file(path, p->shader ? HEADER : SOURCE) : file_at(path);
    if (file >= 0) {
      place *is = &places[file];
      is->part = part, is->from = begins, is->body = body, is->to = to, is->lines = 1, is->line = 1;
      for (size_t i = 0; i < to; ++i) if (p->text[i] == '\n') ++*(i < begins ? &is->line : &is->lines);
      town.houses[file].size = (long long)(to - begins) * 14;
    }
    at = to;
  }
}

/* Who calls whom, by the names in their bodies: the houses' links. */
static void find_calls(void) {
  for (int i = 0; i < town.count; ++i) forget_reads(&town.houses[i]), town.houses[i].readers = 0;
  for (int i = 0; i < town.count; ++i) {
    if (part_of(i) < 0) continue;
    const place *is = &places[i];
    const part_ *p = &parts[is->part];
    house *h = &town.houses[i];
    h->reads = malloc(sizeof(read_) * 64);
    for (int k = 0; k < town.count && h->read_count < 64; ++k) {
      if (k == i || part_of(k) < 0 || parts[places[k].part].shader != p->shader) continue;
      const char *name = town.houses[k].name;
      const size_t length = strlen(name);
      for (const char *at = p->text + is->body; (at = strstr(at, name)) && at < p->text + is->to; at += length)
        if (!word_(at[-1]) && at[length] == '(') { h->reads[h->read_count++].file = k, ++town.houses[k].readers; break; }
    }
  }
}

/* ---- compiled here, and taken in ---- */

typedef float (*height_)(float);
typedef void (*each_)(void);
static void *finds(const char *file, const char *name) {
  for (int i = 0; i < part_count; ++i) if (parts[i].library && !strcmp(parts[i].name, file)) return dlsym(parts[i].library, name);
  return NULL;
}
static bool draws_itself(int file) {
  if (part_of(file) < 0 || parts[part_of(file)].shader || !parts[part_of(file)].library) return false;
  const place *is = &places[file];
  char begins[100];
  const int length = snprintf(begins, sizeof(begins), "void %.80s(void)", town.houses[file].name);
  return memmem(parts[is->part].text + is->from, is->to - is->from, begins, (size_t)length);
}
#define CITYS(type, file, name) type name = (type)finds(file, #name)

static void takes_in(part_ *p, const char *path) {
  void *library = dlopen(path, RTLD_NOW | RTLD_LOCAL);
  if (library) {
    p->library = library, p->since = clock_now(), *p->trouble = 0, snprintf(p->runs, sizeof(p->runs), "%s", path);
    FILE *open = fopen(WORK "/taken", "w"); /* If the city falls now, it was this one (watches). */
    if (open) fputs(p->name, open), fclose(open);
  }
  else snprintf(p->trouble, sizeof(p->trouble), "%s", dlerror());
}

static struct { int part; size_t at; int length, decimals; double from, value; float x; bool held, moved, live; } pull = {-1};

/* A C file as it is compiled: its calls counted, and `knob` where the hand is. */
static void write_c(const char *path, const char *text, size_t length, bool with_knob) {
  FILE *open = fopen(path, "w");
  char name[80];
  size_t at = 0, begins, body, to;
  if (!open) return;
  for (size_t done = 0; done < length;) {
    const bool more = next_function(text, false, at, name, sizeof(name), &begins, &body, &to);
    const size_t end = more ? body + 1 : length;
    if (with_knob && pull.at >= done && pull.at < end) fprintf(open, "%.*sknob", (int)(pull.at - done), text + done), done = pull.at + (size_t)pull.length;
    fwrite(text + done, 1, end - done, open), done = end, at = to;
    if (more) fputs(" COUNTED", open);
  }
  fclose(open);
}
static pid_t cc(const char *from, const char *to, const char *folder, int says) {
  char include[600];
  pid_t child;
  snprintf(include, sizeof(include), "-I%s", folder);
  posix_spawn_file_actions_t actions;
  posix_spawn_file_actions_init(&actions);
  if (says != 2) posix_spawn_file_actions_adddup2(&actions, says, 2);
  const int failed = posix_spawnp(&child, "cc", &actions, NULL, (char *[]){"cc", "-shared", "-O1", include, (char *)from, "-o", (char *)to, NULL}, environ);
  return posix_spawn_file_actions_destroy(&actions), failed ? 0 : child;
}

static card_ next_card = {.in = -1, .out = -1};
static bool next_with_knob;
static double shader_asked, shader_began, shader_took;
static int shader_house = -1; /* where the hand was when the shader was asked for */

static void compiles(part_ *p) {
  char from[300], to[300];
  p->with_knob = pull.held && pull.part == p - parts;
  snprintf(from, sizeof(from), WORK "/%s-%d-%d.c", p->name, getpid(), ++p->version), snprintf(to, sizeof(to), WORK "/%s-%d-%d.so", p->name, getpid(), p->version);
  write_c(from, p->text, p->length, p->with_knob);
  int said[2];
  if (pipe2(said, O_CLOEXEC | O_NONBLOCK) < 0) return;
  p->said_count = 0, p->began = clock_now(), p->asked = 0;
  p->compiler = cc(from, to, town.root, said[1]), close(said[1]), p->says = said[0];
}

static void self_rebuilds(void);
static void state_of(int part, int state) {
  int line = 0; /* An error is the last house's that begins at or above it, or the whole file's. */
  for (int i = 0; i < town.count; ++i) if (part_of(i) == part && places[i].line <= parts[part].failed_line && places[i].line > line) line = places[i].line;
  for (int i = 0; i < town.count; ++i) if (part_of(i) == part) {
    house *h = &town.houses[i];
    if (h->state == FAILED && state == STANDS) crowned = clock_now(), crowned_house = i;
    if (state != FAILED || i == chosen || !line || places[i].line == line) h->state = state, h->told = clock_now();
  }
}

/* A compiler that has ended. */
static void compiled(part_ *p, int status) {
  char path[300];
  const int part = (int)(p - parts);
  close(p->says), p->compiler = 0, p->took = clock_now() - p->began, p->said[p->said_count] = 0;
  if (!status) {
    snprintf(path, sizeof(path), WORK "/%s-%d-%d.so", p->name, getpid(), p->version);
    p->stood = false, p->failed_line = 0, takes_in(p, path);
    if (p->with_knob) pull.live = pull.held;
    else state_of(part, *p->trouble ? FAILED : STANDS), self_rebuilds();
    return;
  }
  if (p->with_knob) return; /* A number that must be a constant: it is compiled when the hand lets go. */
  const char *error = strstr(p->said, "error: ");
  snprintf(p->trouble, sizeof(p->trouble), "%.*s", (int)strcspn(error ? error + 7 : p->said, "\n"), error ? error + 7 : p->said);
  const char *row = error;
  for (int colons = 0; row && row > p->said && row[-1] != '\n' && colons < 9; --row) {}
  if (row && (row = strchr(row, ':'))) p->failed_line = atoi(row + 1);
  state_of(part, FAILED);
}

static bool shader_starts(void) {
  char path[300];
  static int version;
  if (next_card.in >= 0) close(next_card.in), close(next_card.out), next_card.in = -1;
  snprintf(path, sizeof(path), WORK "/city-%d.wgsl", ++version);
  FILE *open = fopen(path, "w");
  if (!open) return false;
  next_with_knob = pull.held && parts[pull.part].shader;
  for (int first = 1; first >= 0; --first) for (int i = 0; i < part_count; ++i) { /* base.wgsl first */
    const part_ *p = &parts[i];
    if (!p->shader || (!strcmp(p->name, "base")) != first) continue;
    if (next_with_knob && pull.part == i) fprintf(open, "%.*s%s%s\n", (int)pull.at, p->text, strcmp(p->name, "lens") ? "frame.chosen.w" : "after.w", p->text + pull.at + pull.length);
    else fprintf(open, "%s\n", p->text);
  }
  fclose(open), shader_asked = 0, shader_began = clock_now(), shader_house = chosen;
  return card_starts(&next_card, path);
}

/* An edit: `length` bytes at `at` become `with`. */
static void changes(int part, size_t at, size_t length, const char *with) {
  part_ *p = &parts[part];
  const size_t more = strlen(with);
  if (p->length + more - length + 1 >= CODE_ROOM) return;
  memmove(p->text + at + more, p->text + at + length, p->length - at - length + 1), memcpy(p->text + at, with, more);
  p->length += more - length;
  for (int i = 0; i < town.count; ++i) {
    if (part_of(i) != part) continue;
    place *is = &places[i];
    if (is->from > at) is->from += more - length, is->body += more - length;
    else if (is->body > at) is->body += more - length;
    if (is->to > at) is->to += more - length;
  }
}

static void asks(int part, double after) {
  char path[600];
  part_ *p = &parts[part];
  const double when = clock_now() + after;
  if (p->shader) shader_asked = when;
  else p->asked = when;
  if (pull.held) return;
  /* The project's file is what was written: vi, git and whoever else see it. */
  snprintf(path, sizeof(path), "%s/%s.%s", town.root, p->name, p->shader ? "wgsl" : "c");
  FILE *open = fopen(path, "w");
  if (open) fwrite(p->text, 1, p->length, open), fclose(open);
  struct stat is;
  if (!stat(path, &is)) p->changed = is.st_mtim;
}

/* Each turn of the loop: what has ended is taken in, what was asked for begins. */
static void self_works(double now) {
  for (int i = 0; i < part_count; ++i) {
    part_ *p = &parts[i];
    if (p->library && !p->stood && now - p->since > 3) {
      char path[200];
      snprintf(path, sizeof(path), WORK "/%s.stands", p->name), p->stood = true;
      FILE *open = fopen(path, "w");
      if (open) fputs(p->runs, open), fclose(open);
    }
    if (p->compiler) {
      const ssize_t got = read(p->says, p->said + p->said_count, sizeof(p->said) - 1 - p->said_count);
      if (got > 0) p->said_count += (size_t)got;
      int status;
      if (waitpid(p->compiler, &status, WNOHANG) == p->compiler) compiled(p, status);
    } else if (p->asked && p->asked <= now) {
      compiles(p);
      if (!p->with_knob) state_of(i, BUILDS);
    }
  }
  if (next_card.in >= 0) {
    struct pollfd ready = {next_card.in, POLLIN, 0};
    int failed = 0;
    if (poll(&ready, 1, 0) > 0) {
      if (!all_of(next_card.in, &failed, sizeof(failed), true)) failed = EIO;
      shader_took = now - shader_began;
      if (!failed) close(the_card.in), close(the_card.out), the_card = next_card;
      else close(next_card.in), close(next_card.out);
      next_card.in = -1;
      if (!failed && next_with_knob) pull.live = pull.held;
      if (!next_with_knob && shader_house >= 0 && part_of(shader_house) >= 0) {
        part_ *p = &parts[part_of(shader_house)];
        snprintf(p->trouble, sizeof(p->trouble), "%s", failed ? "The card does not take this" : ""), p->failed_line = 0;
        for (int i = 0; i < town.count; ++i) if (town.houses[i].state == FAILED && !failed && part_of(i) >= 0 && parts[part_of(i)].shader) state_of(part_of(i), STANDS);
        town.houses[shader_house].state = failed ? FAILED : STANDS;
      }
    }
  } else if (shader_asked && shader_asked <= now) {
    shader_starts();
    if (!next_with_knob && shader_house >= 0) town.houses[shader_house].state = BUILDS, town.houses[shader_house].told = now;
  }
}

/* ---- the hand on a number ---- */

/* The number that holds byte `at` of a part's text, if there is one: where it begins and how long it is. */
static bool number_at(const char *text, size_t at, size_t *from, int *length) {
  size_t a = at;
  while (a && (isdigit((unsigned char)text[a - 1]) || text[a - 1] == '.')) --a;
  if (!isdigit((unsigned char)text[a]) || (a && word_(text[a - 1]))) return false;
  size_t b = a;
  while (isdigit((unsigned char)text[b]) || text[b] == '.') ++b;
  if (at > b || text[b] == 'u' || text[b] == 'x') return false;
  if (text[b] == 'f') ++b;
  return *from = a, *length = (int)(b - a), true;
}

static void pull_begins(int part, size_t at, int length, float x) {
  const char *text = parts[part].text + at, *dot = memchr(text, '.', (size_t)length);
  pull.part = part, pull.at = at, pull.length = length, pull.x = x, pull.held = true, pull.moved = pull.live = false;
  pull.decimals = dot ? (int)strspn(dot + 1, "0123456789") : 0, pull.from = pull.value = atof(text), knob = (float)pull.value;
  asks(part, 0);
}
static void pull_moves(float x) {
  const float by = (x - pull.x) / scale;
  if (!pull.moved && fabsf(by) < 3) return;
  pull.moved = pulled = true;
  /* A small number moves by its own size, one that stands for a count by whole ones. */
  const double much = pull.decimals ? by * fmax(fabs(pull.from), 0.05) / 90 : pull.from ? by * fmax(fabs(pull.from) / 70, 0.08) : by * pow(fabs(by), 0.6) * 0.05;
  pull.value = fmax(0, pull.from + much), knob = (float)pull.value;
  char now[40];
  const int decimals = pull.decimals ? pull.decimals < 2 && pull.from < 10 ? 2 : pull.decimals : 0;
  const bool f = parts[pull.part].text[pull.at + (size_t)pull.length - 1] == 'f';
  snprintf(now, sizeof(now), "%.*f%s", decimals, pull.value, f ? "f" : "");
  if (!decimals) knob = roundf(knob);
  changes(pull.part, pull.at, (size_t)pull.length, now), pull.length = (int)strlen(now);
}
static void pull_ends(void) {
  pull.held = false, asks(pull.part, 0); /* the number stands in the code now */
}

/* ---- the town ---- */

static int by_name(const void *a, const void *b) { return strcmp(((const part_ *)a)->name, ((const part_ *)b)->name); }

static void self_opens(void) {
  char path[700];
  DIR *all = opendir(town.root);
  for (int i = 0; i < part_count; ++i) free(parts[i].text), free(parts[i].first);
  memset(parts, 0, sizeof(parts)), part_count = 0;
  for (struct dirent *each; all && part_count < PARTS_ && (each = readdir(all));) {
    const char *dot = strrchr(each->d_name, '.');
    if (!dot || (strcmp(dot, ".c") && strcmp(dot, ".wgsl"))) continue;
    snprintf(path, sizeof(path), "%s/%s", town.root, each->d_name);
    part_ *p = &parts[part_count];
    struct stat is;
    char *text = whole(path, &p->length);
    if (!text || p->length + 1 >= CODE_ROOM || stat(path, &is)) { free(text); continue; }
    p->text = malloc(CODE_ROOM), memcpy(p->text, text, p->length + 1), free(text);
    p->shader = dot[1] == 'w', p->changed = is.st_mtim, snprintf(p->name, sizeof(p->name), "%.*s", (int)(dot - each->d_name), each->d_name), ++part_count;
    snprintf(path, sizeof(path), CAME "/%s", each->d_name);
    size_t length;
    p->first = whole(path, &length);
    if (!p->first) p->first = strdup(p->text);
  }
  if (all) closedir(all);
  qsort(parts, (size_t)part_count, sizeof(*parts), by_name);
  for (int i = 0; i < part_count; ++i) find_functions(i, true);
  for (int i = 0; i < town.count; ++i) town.houses[i].state = STANDS;
  town.houses[add_program("rise")].state = STANDS;
  find_calls();
  shader_asked = 1;
  for (int i = 0; i < part_count; ++i) {
    if (parts[i].shader) continue;
    part_ *p = &parts[i];
    const char *fell = getenv("RISE_FELL");
    const bool this_ = fell && !strcmp(fell, p->name);
    size_t length;
    char *stands = NULL;
    snprintf(path, sizeof(path), WORK "/%s.stands", p->name);
    if (this_) stands = whole(path, &length);
    snprintf(path, sizeof(path), "%s/%s.so", CAME, p->name);
    if (this_ || !strcmp(p->text, p->first)) takes_in(p, stands ? stands : path);
    else p->asked = 1;
    if (this_) snprintf(p->trouble, sizeof(p->trouble), "This brought the whole city down. It stands as it was before."), state_of(i, FAILED);
    free(stands);
  }
}

/* The houses are the functions that the files hold now: a new one's house grows, one that is gone leaves its lot. */
static void self_rebuilds(void) {
  static bool there[FILES];
  int functions = 0, houses = 0;
  memset(there, 0, sizeof(there));
  for (int i = 0; i < part_count; ++i) find_functions(i, false);
  for (int i = 0; i < part_count; ++i) {
    char name[80], path[200];
    size_t at = 0, begins, body, to;
    for (; next_function(parts[i].text, parts[i].shader, at, name, sizeof(name), &begins, &body, &to); at = to) {
      snprintf(path, sizeof(path), "%s/%s", parts[i].name, name);
      const int file = file_at(path);
      if (file < 0) functions = -1;
      else there[file] = true;
    }
  }
  for (int i = 0; i < town.count; ++i) houses += part_of(i) >= 0 && !there[i];
  if (!functions && !houses) return;
  const int was = town.count, was_chosen = chosen;
  house *old = malloc(sizeof(house) * (size_t)was);
  memcpy(old, town.houses, sizeof(house) * (size_t)was);
  for (int i = 0; i < was; ++i) free(old[i].reads), places[i].part = -1;
  for (int i = 0; i < town.folder_count; ++i) free(town.folders[i].name);
  memset(town.table, 0, sizeof(town.table)), memset(arcs, 0, sizeof(arcs)), town.count = town.programs = town.folder_count = 0;
  hovered = followed = chosen = -1;
  for (int i = 0; i < part_count; ++i) find_functions(i, true);
  add_program("rise");
  for (int i = 0; i < town.count; ++i) {
    house *h = &town.houses[i];
    int k = 0;
    while (k < was && strcmp(old[k].path, h->path)) ++k;
    if (k < was) {
      h->state = old[k].state, h->shown = old[k].shown, h->told = old[k].told, h->heat = old[k].heat;
      if (k == was_chosen && chosen < 0) chosen = i;
    } else h->state = STANDS, h->told = crowned = clock_now(), crowned_house = i;
    if (cursor >= 0 && part_of(i) >= 0 && was_chosen >= 0 && !strncmp(old[was_chosen].path, h->path, (size_t)(old[was_chosen].name - old[was_chosen].path)) && cursor > (long)places[i].from && cursor <= (long)places[i].to) chosen = i;
  }
  for (int i = 0; i < was; ++i) free(old[i].path);
  free(old), find_calls(), lay_out();
}

/* What somebody else wrote into the files: vi, a script, an assistant. */
static void self_changed(void) {
  char path[700];
  for (int i = 0; i < part_count; ++i) {
    part_ *p = &parts[i];
    struct stat is;
    snprintf(path, sizeof(path), "%s/%s.%s", town.root, p->name, p->shader ? "wgsl" : "c");
    if (stat(path, &is) || (is.st_mtim.tv_sec == p->changed.tv_sec && is.st_mtim.tv_nsec == p->changed.tv_nsec)) continue;
    size_t length;
    char *text = whole(path, &length);
    p->changed = is.st_mtim;
    if (text && length + 1 < CODE_ROOM && strcmp(text, p->text)) {
      memcpy(p->text, text, length + 1), p->length = length, find_functions(i, false);
      if (p->shader) shader_asked = 1;
      else p->asked = 1;
    }
    free(text);
  }
}

/* `rise -compile FOLDER`: each of its C files made a library beside it, for the image. */
static int compiles_all(const char *folder) {
  char from[700], to[700], text[700];
  DIR *all = opendir(folder);
  int failed = !all;
  for (struct dirent *each; all && (each = readdir(all));) {
    const char *dot = strrchr(each->d_name, '.');
    size_t length;
    if (!dot || strcmp(dot, ".c")) continue;
    snprintf(from, sizeof(from), "%s/%s", folder, each->d_name), snprintf(to, sizeof(to), "%s/%.*s.so", folder, (int)(dot - each->d_name), each->d_name), snprintf(text, sizeof(text), "/tmp/%s", each->d_name);
    char *code = whole(from, &length);
    if (!code) return 1;
    write_c(text, code, length, false), free(code);
    int status = 1;
    const pid_t child = cc(text, to, folder, 2);
    if (!child || waitpid(child, &status, 0) < 0 || status) failed = 1;
    unlink(text);
  }
  if (all) closedir(all);
  return failed;
}

/* Everything is compiled once more, while what stands goes on. */
static void self_builds(void) {
  for (int i = 0; i < part_count; ++i) if (!parts[i].shader) parts[i].asked = clock_now();
  shader_asked = clock_now();
}

/* What a visitor writes may end the city's process or never return: then it is opened again with the last that stood. */
static int watches(const char *list) {
  for (;;) {
    pid_t child;
    int status = 0;
    const double began = clock_now();
    if (posix_spawnp(&child, own_name, NULL, NULL, (char *[]){(char *)own_name, "-city", (char *)list, NULL}, environ)) return perror("rise"), 1;
    unlink(WORK "/state"), unlink(WORK "/taken");
    while (waitpid(child, &status, WNOHANG) == 0) {
      struct stat state, taken;
      poll(NULL, 0, 400);
      if (!stat(WORK "/state", &state) && !stat(WORK "/taken", &taken) && clock_now() - (double)state.st_mtim.tv_sec > 9 && state.st_mtim.tv_sec - taken.st_mtim.tv_sec < 20) kill(child, SIGKILL);
    }
    if (WIFEXITED(status) && !WEXITSTATUS(status)) return 0;
    size_t length;
    char *name = whole(WORK "/taken", &length);
    if (!name || clock_now() - began < 2) return fputs("rise: the city has fallen\n", stderr), 1;
    setenv("RISE_FELL", name, 1), free(name);
  }
}
