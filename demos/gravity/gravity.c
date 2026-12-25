/* gravity.c: the files and what is changed in them, the bricks they make, the engine that moves those and the compiler that makes the
   engine. The city is the source of Box3D; the engine is that source compiled, and city.c. */
#include "gravity.h"

#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <math.h>
#include <poll.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

#include "ui.h"

enum { FILES = 160, PAST = 1500, LOG = 12 };

struct past { float at[3]; int16_t turn[4]; };

struct file files[FILES];
int file_count;
static struct { int file, first; } bricks[MOST];
static int brick_count;
static uint32_t *text, *far_text;
static int fresh_from = 1 << 30, fresh_to;

static struct body first[MOST], now_bodies[MOST];
static struct { float at[3], turn[4]; } before[MOST];
int body_count, awake;
float step_ms;
static float heat[MOST];
int focus_brick = -1;
int focus_line;                            /* The line open in the editor, from 0. */

static struct past *past;
static int past_count, past_at, odd;       /* A ring; PAST_AT is its next place. */
static float rewind_at;

int state = STANDS;
char log_lines[LOG][160];
int log_count;
char root[256], build[256];
static pid_t engine, next_engine, compiler;
static int engine_in = -1, engine_out = -1, next_in = -1, next_out = -1, compiler_out = -1;
static int run_heard;
static int run;                            /* Which build of the engine moves the city. */
double compiled_in, compile_began;
int compiled_files;
int tests_passed, tests_failed, tests_run;  /* Of the engine that was built last; TESTS_RUN while they do. */
int error_file = -1, error_line;           /* Where the compiler stopped, and its words. */
char error_words[160];
char tests_red[200], crash[160] = "The engine crashed.";
static int first_test, last_test, built;
float wave = -1;                           /* Seconds since the new engine took over. */
extern char **environ;

/* ---- the files ---- */

static char *copy_line(const char *from, size_t size) {
  char *out = malloc(size + 1);
  memcpy(out, from, size);
  out[size] = 0;
  return out;
}

static int read_file(struct file *f) {
  FILE *in = fopen(f->path, "rb");
  if (!in) return 0;
  char *line = NULL;
  size_t room = 0;
  ssize_t size;
  int most = 0;
  while ((size = getline(&line, &room, in)) >= 0) {
    while (size && (line[size - 1] == '\n' || line[size - 1] == '\r')) size--;
    char wide[1024];
    int n = 0;
    for (ssize_t i = 0; i < size && n < 1000; i++) {
      if (line[i] == '\t') do wide[n++] = ' '; while (n % 4);
      else wide[n++] = line[i];
    }
    if (f->count == most) f->lines = realloc(f->lines, (size_t)(most = most ? most * 2 : 256) * sizeof *f->lines);
    f->lines[f->count++] = copy_line(wide, (size_t)n);
  }
  free(line);
  fclose(in);
  return f->count;
}

static int write_file(const struct file *f) {
  FILE *out = fopen(f->path, "wb");
  if (!out) return 0;
  for (int i = 0; i < f->count; i++) fprintf(out, "%s\n", f->lines[i]);
  return fclose(out) == 0;
}

static int word_is(const char *word, int size, const char *list) {
  for (const char *at = list; *at; ) {
    const char *end = strchr(at, ' ');
    int length = end ? (int)(end - at) : (int)strlen(at);
    if (length == size && !memcmp(at, word, (size_t)size)) return 1;
    at += length + (end != NULL);
  }
  return 0;
}

/* The kind of each letter of a line into KINDS; COMMENT is whether a comment goes on from the line before. */
void kinds_of(const char *line, uint8_t *kinds, int most, int *comment) {
  int n = (int)strlen(line), i = 0;
  while (i < n && line[i] == ' ') i++;
  int directive = !*comment && line[i] == '#';
  for (i = 0; i < n; ) {
    int kind = PLAIN, j = i + 1;
    if (*comment || (line[i] == '/' && (line[i + 1] == '/' || line[i + 1] == '*'))) {
      kind = COMMENT;
      if (!*comment && line[i + 1] == '/') j = n;
      else {
        const char *end = strstr(line + i + (*comment ? 0 : 2), "*/");
        *comment = !end;
        j = end ? (int)(end - line) + 2 : n;
      }
    } else if (directive) kind = DIRECTIVE;
    else if (line[i] == '"' || line[i] == '\'') {
      kind = STRING;
      while (j < n && line[j] != line[i]) j += line[j] == '\\' ? 2 : 1;
      j++;
    } else if (isdigit((unsigned char)line[i])) {
      kind = NUMBER;
      while (j < n && (isalnum((unsigned char)line[j]) || line[j] == '.')) j++;
    } else if (isalpha((unsigned char)line[i]) || line[i] == '_') {
      while (j < n && (isalnum((unsigned char)line[j]) || line[j] == '_')) j++;
      if (word_is(line + i, j - i, "if else for while do return break continue switch case default static const struct enum union typedef sizeof extern inline goto NULL true false")) kind = KEYWORD;
      else if (word_is(line + i, j - i, "void int float bool char double uint8_t uint16_t uint32_t uint64_t int32_t int16_t int8_t int64_t size_t") || (line[i] == 'b' && line[i + 1] == '3' && isupper((unsigned char)line[i + 2]) && line[j] != '(')) kind = TYPE;
      else if (line[j] == '(') kind = CALL;
    }
    for (; i < j && i < n; i++) if (i < most) kinds[i] = (uint8_t)kind;
  }
}

static int line_changed(const struct file *f, int line) {
  return f->first_lines && (line >= f->first_count || strcmp(f->lines[line], f->first_lines[line]));
}

static uint32_t mean(const float *sum, float count) {
  uint32_t out = 0;
  for (int c = 0; c < 3; c++) {
    float v = sqrtf(sum[c] / count) * 255 + 0.5f;
    out |= (uint32_t)(v > 255 ? 255 : v) << (8 * c);
  }
  return out;
}

/* A file's bricks written anew, and what they are from afar. */
static void lay_text(int which) {
  struct file *f = &files[which];
  int comment = 0;
  for (int b = 0; b < f->bricks; b++) {
    uint32_t *out = text + (size_t)(f->brick + b) * TEXT_WORDS, *away = far_text + (size_t)(f->brick + b) * FAR_WORDS;
    memset(out, 0, TEXT_WORDS * 4);
    float side[2][3] = {{0}}, block[30][3] = {{0}};
    for (int row = 0; row < LINES; row++) {
      const int line = b * LINES + row;
      uint8_t kinds[WIDE] = {0};
      const char *letters = line < f->count ? f->lines[line] : "";
      if (line < f->count) kinds_of(letters, kinds, WIDE, &comment);
      const int size = (int)strlen(letters), changed = line < f->count && line_changed(f, line);
      for (int cell = 0; cell < 10; cell++) {
        float sum[3] = {0};
        for (int x = cell * 10; x < cell * 10 + 10; x++) {
          uint32_t c = x < size ? (uint32_t)letters[x] & 127 : 0;
          if (c < 32) c = x < size ? ' ' : 0;
          out[(row * WIDE + x) / 2] |= (c | (uint32_t)kinds[x] << 7 | (uint32_t)changed << 10) << (x & 1 ? 16 : 0);
          if (c > 32) for (int k = 0; k < 3; k++) sum[k] += (changed ? changed_ink[k] : inks[kinds[x]][k]) * 0.20f;
        }
        away[row * 10 + cell] = mean(sum, 10);
        for (int k = 0; k < 3; k++) {
          side[row / ROWS][k] += sum[k];
          block[row / 8 * 5 + cell / 2][k] += sum[k];
        }
      }
    }
    for (int i = 0; i < 30; i++) away[480 + i] = mean(block[i], 160);
    away[510] = mean(side[0], WIDE * ROWS);
    away[511] = mean(side[1], WIDE * ROWS);
    char name[40] = {0};
    snprintf(name, 17, "%s", f->name);
    snprintf(name + 16, 17, "%d-%d", b * LINES + 1, b * LINES + LINES);
    memcpy(away + 512, name, 32);
  }
  if (f->brick < fresh_from) fresh_from = f->brick;
  if (f->brick + f->bricks > fresh_to) fresh_to = f->brick + f->bricks;
}

static int add_file(const char *path, const char *name) {
  if (file_count == FILES) return 0;
  struct file *f = &files[file_count];
  *f = (struct file){0};
  snprintf(f->path, sizeof f->path, "%s/%s", root, path);
  snprintf(f->name, sizeof f->name, "%s", name);
  if (!read_file(f)) return 0;
  f->bricks = (f->count + LINES - 1) / LINES;
  file_count++;
  return 1;
}

static int by_name(const void *a, const void *b) { return strcmp(*(char *const *)a, *(char *const *)b); }

static void add_folder(const char *folder) {
  char path[600], *names[FILES];
  int count = 0;
  snprintf(path, sizeof path, "%s/%s", root, folder);
  DIR *in = opendir(path);
  if (!in) return;
  for (struct dirent *e; (e = readdir(in)); ) {
    const size_t n = strlen(e->d_name);
    if (n > 2 && e->d_name[n - 2] == '.' && strchr("ch", e->d_name[n - 1]) && count < FILES) names[count++] = strdup(e->d_name);
  }
  closedir(in);
  qsort(names, (size_t)count, sizeof *names, by_name);
  for (int i = 0; i < count; i++) {
    snprintf(path, sizeof path, "%s/%s", folder, names[i]);
    add_file(path, names[i]);
    free(names[i]);
  }
}

/* ---- the bricks ---- */

static const float HALF[3] = {1.0f, 0.564f, 0.5f};

static void put(int i, float x, float y, float z, int turned) {
  struct body *b = &first[i];
  *b = (struct body){.half = {HALF[0] - 0.006f, HALF[1], HALF[2] - 0.006f}, .at = {x, y, z}, .turn = {0, 0, 0, 1}};
  if (turned) b->turn[1] = turned > 0 ? 0.70710678f : -0.70710678f, b->turn[3] = 0.70710678f;
}

/* A file as a tower about X, Z: BASE bricks' depths wide, each layer's joints over the middles of the one under it. */
static void tower(const struct file *f, float cx, float cz) {
  for (int i = 0, layer = 0; i < f->bricks; layer++) {
    const float y = HALF[1] * (float)(2 * layer + 1);
    float at[6][3];                        /* X, z and the turn of each, for an even layer; an odd one is that turned a quarter. */
    int n = 0;
#define AT(X, Z, T) at[n][0] = X, at[n][1] = Z, at[n++][2] = T
    if (f->base == 2) { AT(0, 0.5f, 0); AT(0, -0.5f, 2); }
    else if (f->base == 3) { AT(-0.5f, 1, 0); AT(1, 0.5f, 1); AT(0.5f, -1, 2); AT(-1, -0.5f, 3); }
    else { AT(-1, 1.5f, 0); AT(1, 1.5f, 0); AT(1.5f, 0, 1); AT(1, -1.5f, 2); AT(-1, -1.5f, 2); AT(-1.5f, 0, 3); }
#undef AT
    for (int j = 0; j < n && i < f->bricks; j++, i++) {
      float x = at[j][0], z = at[j][1];
      int turn = (int)at[j][2];
      if (layer & 1) {                     /* A mirror for the ring of three, else a quarter turn. */
        const float t = x;
        if (f->base == 3) x = z, z = t, turn = (5 - turn) % 4;
        else x = z, z = -t, turn = (turn + 1) % 4;
      }
      /* Its front looks outward: turned by so many quarters. */
      put(f->brick + i, cx + x, y, cz + z, 0);
      const float a = (float)turn * 0.78539816f;
      first[f->brick + i].turn[1] = sinf(a), first[f->brick + i].turn[3] = cosf(a);
    }
  }
}

static int by_size(const void *a, const void *b) {
  const struct file *f = &files[*(const int *)a], *g = &files[*(const int *)b];
  return g->bricks != f->bricks ? g->bricks - f->bricks : *(const int *)a - *(const int *)b;
}

/* The large ones in the middle, each file at the free place nearest to it; the two that are changed first stand in front. */
static void lay_out(void) {
  int order[FILES];
  for (int i = 0; i < file_count; i++) {
    struct file *f = &files[i];
    f->brick = brick_count;
    for (int b = 0; b < f->bricks && brick_count < MOST - 256; b++) bricks[brick_count].file = i, bricks[brick_count++].first = b * LINES;
    f->bricks = brick_count - f->brick;
    f->base = f->bricks <= 12 ? 2 : (f->bricks <= 60 ? 3 : 4);
    order[i] = i;
  }
  qsort(order, (size_t)file_count, sizeof *order, by_size);
  for (int n = 0; n < file_count; n++) {
    struct file *f = &files[order[n]];
    float best = 1e9f;
    if (!strcmp(f->name, "city.c")) f->x = -3.4f, f->z = 26;
    else if (!strcmp(f->name, "types.c")) f->x = 3.4f, f->z = 26;
    else for (float z = -34; z <= 34; z += 0.5f) for (float x = -58; x <= 34; x += 0.5f) {
      /* The tests stand by themselves, to the left. */
      const int test = order[n] >= first_test && order[n] < last_test;
      if (test ? x > -27 : x < -24) continue;
      const float dx = test ? x + 36 : x, dz = test ? z - 10 : z, far = dx * dx + dz * dz * 1.25f;
      if (far >= best || (z > 21.5f && fabsf(x) < 7.5f)) continue;
      int fits = 1;
      for (int m = 0; m < n && fits; m++) {
        const struct file *g = &files[order[m]];
        const float apart = (float)(f->base + g->base) * 0.5f + 1.7f;
        fits = fabsf(g->x - x) >= apart || fabsf(g->z - z) >= apart;
      }
      if (fits) best = far, f->x = x, f->z = z;
    }
    tower(f, f->x, f->z);
  }
}

/* ---- the engine ---- */

static pid_t start(char *const argv[], int *in, int *out, int errors) {
  int down[2], up[2];
  pid_t pid = -1;
  if (pipe2(down, O_CLOEXEC) || pipe2(up, O_CLOEXEC)) return -1;
  posix_spawn_file_actions_t acts;
  posix_spawn_file_actions_init(&acts);
  posix_spawn_file_actions_adddup2(&acts, down[0], 0);
  posix_spawn_file_actions_adddup2(&acts, up[1], 1);
  if (errors) posix_spawn_file_actions_adddup2(&acts, up[1], 2);
  if (posix_spawnp(&pid, argv[0], &acts, NULL, argv, environ)) pid = -1;
  posix_spawn_file_actions_destroy(&acts);
  close(down[0]);
  close(up[1]);
  if (pid < 0) { close(down[1]); close(up[0]); return -1; }
  if (in) *in = down[1]; else close(down[1]);
  *out = up[0];
  return pid;
}

void say(const char *line) {
  if (log_count == LOG) memmove(log_lines[0], log_lines[1], sizeof log_lines[0] * (LOG - 1)), log_count--;
  snprintf(log_lines[log_count++], sizeof log_lines[0], "%s", line);
}

/* The newest engine that was built, begun with the bodies as they are; it takes over once it tells of them. */
static int start_engine(const struct body *from, int count) {
  char path[300], program[300];
  snprintf(path, sizeof path, "%s/bodies", build);
  snprintf(program, sizeof program, "%s/engine", build);
  FILE *out = fopen(path, "wb");
  if (!out) return 0;
  fwrite(from, sizeof *from, (size_t)count, out);
  if (fclose(out)) return 0;
  char list[300];
  snprintf(list, sizeof list, "%s/ran", build);
  char *argv[] = {program, path, list, NULL};
  next_engine = start(argv, &next_in, &next_out, 0);
  return next_engine > 0;
}

static void stop(pid_t *pid, int *in, int *out) {
  if (*in >= 0) close(*in);
  if (*out >= 0) close(*out);
  *in = *out = -1;
  if (*pid > 0) { kill(*pid, SIGKILL); waitpid(*pid, NULL, 0); }
  *pid = -1;
}

static pid_t witness = -1;
static int witness_out = -1;
static long witness_from, witness_every;
static char witnessed[80], witness_part[80];

static struct { struct frame head; struct body bodies[MOST]; unsigned char ran[FUNCTIONS]; } inbox, latest;
static struct { int file, from, to; float lit; } functions[FUNCTIONS];  /* The engine's: how lately each ran. */
static int function_count;

/* The functions of the engine that has just begun: it wrote their list before its first frame. */
static void meet_functions(void) {
  char path[300], name[64];
  int from, to;
  snprintf(path, sizeof path, "%s/ran", build);
  FILE *in = fopen(path, "r");
  function_count = 0;
  while (in && function_count < FUNCTIONS && fscanf(in, "%63s %d %d", name, &from, &to) == 3) {
    int file = -1;
    for (int i = 0; i < file_count && file < 0; i++) if (!strcmp(files[i].name, name)) file = i;
    functions[function_count].file = file, functions[function_count].from = from - 1, functions[function_count].to = to - 1;
    functions[function_count++].lit = 0;
  }
  if (in) fclose(in);
}

static size_t frame_size(void) {
  return sizeof inbox.head + (size_t)inbox.head.count * sizeof(struct body) + (size_t)inbox.head.functions;
}
static size_t inbox_size;

/* What an engine wrote, its last whole frame into LATEST: 1 with one, 0 without, -1 at its end. */
static int hear(int fd) {
  int whole = 0;
  struct pollfd ready = {.fd = fd, .events = POLLIN};
  /* A frame is more than a pipe holds: the rest of one that was begun is waited for. */
  while (poll(&ready, 1, inbox_size ? 8 : 0) > 0) {
    const size_t want = inbox_size < sizeof inbox.head ? sizeof inbox.head : frame_size();
    const ssize_t got = read(fd, (char *)&inbox + inbox_size, want - inbox_size);
    if (got <= 0) return whole ? whole : -1;
    inbox_size += (size_t)got;
    if (inbox_size == sizeof inbox.head && (inbox.head.magic != MAGIC || inbox.head.count < 0 || inbox.head.count > MOST || inbox.head.functions < 0 || inbox.head.functions > FUNCTIONS)) return -1;
    if (inbox_size >= sizeof inbox.head && inbox_size == frame_size()) {
      memcpy(&latest, &inbox, inbox_size);
      inbox_size = 0;
      whole = 1;
    }
  }
  return whole;
}

static void remember(void) {
  if (awake == 0 || (odd = !odd)) return;
  struct past *to = past + (size_t)past_at * MOST;
  for (int i = 0; i < MOST; i++) {
    const struct body *b = &now_bodies[i];
    memcpy(to[i].at, i < body_count ? b->at : (float[]){0, -99, 0}, sizeof to[i].at);
    for (int k = 0; k < 4; k++) to[i].turn[k] = (int16_t)(b->turn[k] * 32767);
  }
  past_at = (past_at + 1) % PAST;
  if (past_count < PAST) past_count++;
}

static uint32_t bits(float v) { uint32_t out; memcpy(&out, &v, 4); return out; }

/* Dust where stone struck stone hard: it spreads, thins and sinks. */
enum { CLOUDS = 12 };
static struct { float at[3], size; double born; } clouds[CLOUDS];

static void dust(const float *at, float jump) {
  static int next;
  for (int i = 0; i < CLOUDS; i++) {        /* One cloud where several are struck together. */
    const float x = at[0] - clouds[i].at[0], y = at[1] - clouds[i].at[1], z = at[2] - clouds[i].at[2];
    if (ui_now - clouds[i].born < 0.7 && x * x + y * y + z * z < 9) return;
  }
  memcpy(clouds[next].at, at, sizeof clouds[next].at);
  clouds[next].size = fminf(1, jump / 14), clouds[next].born = ui_now;
  next = (next + 1) % CLOUDS;
}

void gravity_dust(uint32_t *to) {
  for (int i = 0; i < CLOUDS; i++, to += 5) {
    const float age = (float)(ui_now - clouds[i].born), wide = clouds[i].size * (0.7f + 3.4f * (1 - expf(-age * 1.3f)));
    for (int k = 0; k < 3; k++) to[k] = bits(clouds[i].at[k] + (k == 1 ? wide * 0.25f - age * 0.12f : 0));
    to[3] = bits(wide > 0.05f ? wide : 0.05f);
    to[4] = bits(clouds[i].size > 0 && age < 6 && state != REWINDS ? 1.15f * fminf(1, age * 9) * expf(-age * 0.75f) * (1 - age / 6) : 0);
  }
}

/* An engine that fell is compiled so that it says where it is (EVERY 0), and run thrice from where it stood: ever more often, ever nearer to the fall (ran.h). */
static void ask_witness(long from, long every) {
  char path[300], program[300], a[24], b[24];
  witness_from = from, witness_every = every;
  snprintf(a, sizeof a, "%ld", from), snprintf(b, sizeof b, "%ld", every);
  snprintf(path, sizeof path, "%s/bodies", build);
  snprintf(program, sizeof program, "%s/witness", build);
  char *runs[] = {program, path, "/dev/null", a, b, NULL};
  char *makes[] = {"make", "--no-print-directory", "-s", "-j4", "-C", build, "-f", "engine.mk", "witness", NULL};
  stop(&witness, &(int){-1}, &witness_out);
  witnessed[0] = witness_part[0] = 0;
  witness = start(every ? runs : makes, NULL, &witness_out, 0);
}

static void hear_witness(void) {
  static char said[65536];
  struct pollfd ready = {.fd = witness_out, .events = POLLIN};
  for (int i = 0; i < 24 && witness_out >= 0 && poll(&ready, 1, 0) > 0; i++) {
    const ssize_t got = read(witness_out, said, sizeof said);
    if (got > 0) {                         /* The last whole line of it, and what was begun after. */
      ssize_t end = got, from;
      while (end > 0 && said[end - 1] != '\n') end--;
      if (end > 0) {
        for (from = end - 1; from > 0 && said[from - 1] != '\n'; from--) {}
        snprintf(witnessed, sizeof witnessed, "%s%.*s", from ? "" : witness_part, (int)(end - 1 - from), said + from);
        witness_part[0] = 0;
      }
      const size_t size = strlen(witness_part);
      snprintf(witness_part + size, sizeof witness_part - size, "%.*s", (int)(got - end), said + end);
      continue;
    }
    int status = 0, line = 0;
    long at_event = 0;
    char name[64];
    waitpid(witness, &status, 0);
    witness = -1;
    stop(&witness, &(int){-1}, &witness_out);
    if (state == CRASHED && !witness_every) { if (WIFEXITED(status) && !WEXITSTATUS(status)) ask_witness(0, 65536); return; }
    if (state != CRASHED || (WIFEXITED(status) && !WEXITSTATUS(status))) return;
    const int known = sscanf(witnessed, "%ld %63s %d", &at_event, name, &line) == 3;
    if (witness_every > 1) { ask_witness(known ? at_event : witness_from, witness_every / 256); return; }
    if (!known) return;
    const int file = file_named(name);
    if (file < 0 || line < 1 || line > files[file].count) return;
    const char *text = files[file].lines[line - 1], *to = strchr(text, '('), *at = to;
    while (at && at > text && (isalnum((unsigned char)at[-1]) || at[-1] == '_')) at--;
    snprintf(crash, sizeof crash, "The engine crashed in %.*s (%s, line %d).", at ? (int)(to - at) : 0, at ? at : "", name, line);
    say(crash);
  }
}

/* The bricks whose speed jumped, more than they fall in a moment: the five loudest are heard one by one, the others together. */
static void knock(void) {
  static struct { int i; float jump; } loud[5];
  float all = 0;
  memset(loud, 0, sizeof loud);
  for (int i = 0; i < body_count && i < latest.head.count; i++) {
    const float *a = now_bodies[i].speed, *b = latest.bodies[i].speed;
    const float x = b[0] - a[0], y = b[1] - a[1], z = b[2] - a[2], jump = sqrtf(x * x + y * y + z * z) - 1.3f;
    if (!(jump > 0) || jump > 400) continue;
    all += jump;
    int least = 0;
    for (int k = 1; k < 5; k++) if (loud[k].jump < loud[least].jump) least = k;
    if (jump > loud[least].jump) loud[least].i = i, loud[least].jump = jump;
  }
  for (int k = 0; k < 5; k++) if (loud[k].jump > 0) {
    const struct body *b = &latest.bodies[loud[k].i];
    float pan, far;
    ui_hears(b->at, &pan, &far);
    sound_knock(b->half[1] > 0 ? b->half[1] : b->half[0] * 1.6f, loud[k].jump, pan, far);
    if (loud[k].jump > 3.5f) dust(b->at, loud[k].jump);
  }
  sound_rubble(all / 260);
}

static void take(void) {
  if (run_heard == run) knock();          /* A new engine's first frame is no blow. */
  run_heard = run;
  for (int i = 0; i < latest.head.count; i++) {
    struct body *b = &latest.bodies[i];
    int whole = 1;                         /* A number that is none: such a brick is nowhere. */
    for (int k = 0; k < 3; k++) whole &= isfinite(b->at[k]) && fabsf(b->at[k]) < 1e5f;
    for (int k = 0; k < 4; k++) whole &= isfinite(b->turn[k]) != 0;
    if (!whole) *b = (struct body){.half = {b->half[0], b->half[1], b->half[2]}, .at = {0, -999, 0}, .turn = {0, 0, 0, 1}};
    now_bodies[i] = *b;
  }
  for (int i = body_count; i < latest.head.count; i++) {
    memcpy(before[i].at, now_bodies[i].at, sizeof before[i].at);
    memcpy(before[i].turn, now_bodies[i].turn, sizeof before[i].turn);
  }
  if (latest.head.count > body_count) body_count = latest.head.count;
  awake = latest.head.awake;
  step_ms = latest.head.step;
  const unsigned char *ran = (const unsigned char *)&latest.bodies[latest.head.count];
  for (int i = 0; i < function_count && i < latest.head.functions; i++) functions[i].lit = ran[i] ? 1 : functions[i].lit * 0.93f;
  remember();
}

void throw_ball(const float *at, const float *speed, float radius) {
  if (engine_in < 0 || state == REWINDS || state == CRASHED) return;
  struct body ball = {.half = {radius, 0, 0}, .at = {at[0], at[1], at[2]}, .turn = {0, 0, 0, 1}, .speed = {speed[0], speed[1], speed[2]}};
  if (write(engine_in, &ball, sizeof ball) != sizeof ball) return;
}

/* ---- the compiler ---- */

static pid_t warmer = -1;
static int warmer_out = -1;
static void warm_compiler(void) {
  char *argv[] = {"make", "--no-print-directory", "-s", "-C", build, "-f", "engine.mk", "warm", NULL};
  warmer = start(argv, NULL, &warmer_out, 1);
}
static void hear_warmer(void) {
  char said[256];
  struct pollfd ready = {.fd = warmer_out, .events = POLLIN};
  if (warmer <= 0 || poll(&ready, 1, 0) <= 0 || read(warmer_out, said, sizeof said) > 0) return;
  waitpid(warmer, NULL, 0);
  close(warmer_out);
  warmer = -1, warmer_out = -1;
}

/* The file under the compiler, or none. */
const char *compiled_now(int *lines) {
  const struct file *last = NULL;
  for (int i = 0; i < file_count; i++) if (files[i].works > 0 && (!last || files[i].works >= last->works)) last = &files[i];
  if (last) *lines = last->count;
  return last ? last->name : NULL;
}

void compile(void) {
  for (int i = 0; i < file_count; i++) if (files[i].unsaved) write_file(&files[i]), files[i].unsaved = 0;
  if (compiler > 0) { int none = -1; stop(&compiler, &none, &compiler_out); }
  char script[300];
  snprintf(script, sizeof script, "%s/engine.sh", build);
  char *argv[] = {"sh", script, NULL};
  log_count = 0;
  error_file = -1;
  compiled_files = built = tests_passed = tests_failed = tests_run = 0;
  tests_red[0] = 0;
  for (int i = first_test; i < last_test; i++) files[i].tone = 0;
  compiler = start(argv, NULL, &compiler_out, 1);
  if (compiler < 0) { say("The compiler did not start."); state = FAILED; return; }
  if (state != REWINDS) state = COMPILES;
  compile_began = ui_now;
  for (int i = 0; i < file_count; i++) files[i].works = 0;
}

/* `BodyQueryTest runs`, passed or failed: said of test_body_query.c. */
static void hear_test(const char *said) {
  char name[64] = "test";
  size_t n = 4;
  const char *end = strstr(said, "Test ");
  if (!end) return;
  for (const char *at = said; at < end && n < 60; at++) {
    if (isupper((unsigned char)*at)) name[n++] = '_';
    name[n++] = (char)tolower((unsigned char)*at);
  }
  name[n] = 0;
  int which = -1;
  for (int i = first_test; i < last_test; i++) if (!strncmp(files[i].name, name, n) && (which < 0 || files[i].name[n] == '.')) which = i;
  if (which < 0) return;
  const char *how = end + 5;
  files[which].works = *how == 'r' ? (float)ui_now : 0;
  tests_run = 1;
  if (*how == 'r') return;
  files[which].tone = *how == 'p' ? 2 : 3;
  if (*how == 'p') tests_passed++, sound_said(SOUND_PASSED);
  else {
    tests_failed++, sound_said(SOUND_FAILED);
    const size_t size = strlen(tests_red);
    snprintf(tests_red + size, sizeof tests_red - size, "%s%s", size ? ", " : "", name + 5);
  }
}

static void hear_compiler(void) {
  static char line[400];
  static int size;
  struct pollfd ready = {.fd = compiler_out, .events = POLLIN};
  while (compiler_out >= 0 && poll(&ready, 1, 0) > 0) {
    char bytes[512];
    const ssize_t got = read(compiler_out, bytes, sizeof bytes);
    if (got <= 0) {
      int status = 0;
      waitpid(compiler, &status, 0);
      close(compiler_out);
      compiler = -1;
      compiler_out = -1;
      for (int i = 0; i < file_count; i++) files[i].works = 0;
      tests_run = 0;
      if (!built && state != REWINDS) state = FAILED;
      return;
    }
    for (ssize_t i = 0; i < got; i++) {
      if (bytes[i] != '\n') { if (size < 399) line[size++] = bytes[i]; continue; }
      line[size] = 0;
      size = 0;
      if (!strncmp(line, "cc ", 3)) {
        const char *name = strrchr(line, '/');
        name = name ? name + 1 : line + 3;
        for (int k = 0; k < file_count; k++) if (!strcmp(files[k].name, name)) files[k].works = (float)ui_now;
        compiled_files++;
      }
      if (!strncmp(line, "make", 4)) continue;
      if (!strcmp(line, "built")) {
        built = 1;
        for (int i = 0; i < file_count; i++) files[i].works = 0;
        compiled_in = ui_now - compile_began;
        stop(&next_engine, &next_in, &next_out);
        if (state != REWINDS && !start_engine(now_bodies, body_count)) state = CRASHED;
        continue;
      }
      /* `types.c:16:28: error: words`: the first one stands at its line too. */
      const char *mark = strstr(line, ": error: ");
      if (mark && error_file < 0) {
        const char *colon = strchr(line, ':'), *slash = colon;
        while (slash > line && slash[-1] != '/') slash--;
        char name[64];
        snprintf(name, sizeof name, "%.*s", (int)(colon - slash), slash);
        error_file = file_named(name), error_line = atoi(colon + 1) - 1;
        snprintf(error_words, sizeof error_words, "%s", mark + 9);
      }
      if (!strncmp(line, "test ", 5)) { hear_test(line + 5); continue; }
      const char *short_line = strstr(line, root);
      say(short_line == line ? line + strlen(root) + 1 : line);
    }
  }
}

/* The city goes back the way it came, then stands again as at first. */
void rewind_city(void) {
  if (state == REWINDS) return;
  stop(&engine, &engine_in, &engine_out);
  stop(&next_engine, &next_in, &next_out);
  inbox_size = 0;
  state = REWINDS;
  sound_rubble(0.3f);
  rewind_at = (float)past_count;
  focus_brick = -1;
}

static void rewinding(double dt) {
  const float whole = (float)past_count / 3.2f;
  rewind_at -= (float)dt * (whole > 60 ? whole : 60);
  if (rewind_at <= 0 || !past_count) {
    sound_rubble(0);
    past_count = past_at = 0;
    memcpy(now_bodies, first, sizeof first);
    body_count = brick_count;
    awake = 0;
    state = compiler > 0 && !built ? COMPILES : STANDS;
    if (state == STANDS && !start_engine(first, brick_count)) state = CRASHED;
    return;
  }
  const struct past *from = past + (size_t)((past_at - past_count + (int)rewind_at + 2 * PAST) % PAST) * MOST;
  for (int i = 0; i < body_count; i++) {
    memcpy(now_bodies[i].at, from[i].at, sizeof from[i].at);
    for (int k = 0; k < 4; k++) now_bodies[i].turn[k] = (float)from[i].turn[k] / 32767;
  }
}

int gravity_tick(double now, double dt) {
  ui_now = now;
  for (int i = 0; i < body_count; i++) {
    memcpy(before[i].at, now_bodies[i].at, sizeof before[i].at);
    memcpy(before[i].turn, now_bodies[i].turn, sizeof before[i].turn);
  }
  hear_compiler();
  static double open_for;
  if (warmer_out < 0 && open_for >= 0 && (open_for += dt) > 1.5) open_for = -1, warm_compiler();
  hear_warmer();
  if (wave >= 0 && (wave += (float)dt) > 4) wave = -1;
  if (state == REWINDS) { rewinding(dt); return 1; }
  if (next_engine > 0) {
    struct pollfd ready = {.fd = next_out, .events = POLLIN};
    if (poll(&ready, 1, 0) > 0) {
      stop(&engine, &engine_in, &engine_out);
      engine = next_engine, engine_in = next_in, engine_out = next_out;
      next_engine = -1, next_in = next_out = -1;
      inbox_size = 0;
      meet_functions();
      if (run++) wave = 0, sound_said(SOUND_TAKES_OVER);
      state = compiler > 0 && !built ? COMPILES : STANDS;
    }
  }
  hear_witness();
  if (engine_out < 0) return 0;
  const int heard = hear(engine_out);
  if (heard < 0) {
    int status = 0;
    waitpid(engine, &status, 0);
    engine = -1;
    stop(&engine, &engine_in, &engine_out);
    char line[160];
    /* Dolly ends a process that traps with 126 or 134. */
    if (WIFSIGNALED(status)) snprintf(line, sizeof line, "The engine crashed: %s.", strsignal(WTERMSIG(status)));
    else snprintf(line, sizeof line, WEXITSTATUS(status) >= 126 ? "The engine crashed." : "The engine ended with %d.", WEXITSTATUS(status));
    snprintf(crash, sizeof crash, "%s", line);
    say(line);
    ask_witness(0, 0);
    sound_said(SOUND_ENDS), sound_rubble(0);
    state = CRASHED;
    awake = 0;
    return 1;
  }
  if (heard) take();
  return heard && awake;
}

/* ---- for the picture ---- */

int brick_of_line(int which, int line);
static uint32_t *nodes_out;
static int node_at;                       /* The last one's number. */
static float low[MOST][3], high[MOST][3];


/* Node AT for the bodies ORDER[FROM..TO), those under it at twice its place and the one after: so a ray finds its way back by itself. */
static void grow(int *order, int from, int to, int at) {
  uint32_t *n = nodes_out + (size_t)at * NODE;
  float lo[3] = {1e30f, 1e30f, 1e30f}, hi[3] = {-1e30f, -1e30f, -1e30f}, mlo[3] = {1e30f, 1e30f, 1e30f}, mhi[3] = {-1e30f, -1e30f, -1e30f};
  for (int i = from; i < to; i++) for (int k = 0; k < 3; k++) {
    const float a = low[order[i]][k], b = high[order[i]][k], m = a + b;
    if (a < lo[k]) lo[k] = a;
    if (b > hi[k]) hi[k] = b;
    if (m < mlo[k]) mlo[k] = m;
    if (m > mhi[k]) mhi[k] = m;
  }
  for (int k = 0; k < 3; k++) n[k] = bits(lo[k]), n[4 + k] = bits(hi[k]);
  n[3] = n[7] = 0;
  if (at > node_at) node_at = at;
  if (to - from == 1) n[7] = (uint32_t)order[from] + 1;
  else {
    int k = mhi[0] - mlo[0] > mhi[1] - mlo[1] ? 0 : 1;
    if (mhi[2] - mlo[2] > mhi[k] - mlo[k]) k = 2;
    /* The half of them on either side, by quickselect. */
    const int middle = (from + to) / 2;
    for (int l = from, r = to - 1; l < r; ) {
      const int p = order[(l + r) / 2];
      const float pivot = low[p][k] + high[p][k];
      int i = l, j = r;
      while (i <= j) {
        while (low[order[i]][k] + high[order[i]][k] < pivot) i++;
        while (low[order[j]][k] + high[order[j]][k] > pivot) j--;
        if (i <= j) { const int t = order[i]; order[i++] = order[j]; order[j--] = t; }
      }
      if (middle <= j) r = j; else if (middle >= i) l = i; else break;
    }
    grow(order, from, middle, at * 2);
    grow(order, middle, to, at * 2 + 1);
  }
}

int gravity_tree(uint32_t *nodes) {
  uint32_t *const items = nodes + MOST * 2 * NODE; /* As stone.mojo has them. */
  int order[MOST];
  static struct { uint32_t rows[2]; float lit; } lit[MOST];
  memset(lit, 0, sizeof lit);
  for (int i = 0; i < function_count && engine > 0; i++) if (functions[i].lit > 0.04f && functions[i].file >= 0) {
    for (int l = functions[i].from; l <= functions[i].to; l++) {
      const int brick = brick_of_line(functions[i].file, l), row = l % LINES;
      lit[brick].rows[row / ROWS] |= 1u << (row % ROWS);
      if (functions[i].lit > lit[brick].lit) lit[brick].lit = functions[i].lit;
    }
  }
  for (int i = 0; i < body_count; i++) {
    const struct body *b = &now_bodies[i];
    const float *q = b->turn, *h = b->half;
    float reach[3] = {h[0], h[0], h[0]};
    if (h[1] > 0) {
      const float x = q[0], y = q[1], z = q[2], w = q[3];
      const float m[3][3] = {{1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)},
        {2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)}, {2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)}};
      for (int k = 0; k < 3; k++) reach[k] = fabsf(m[k][0]) * h[0] + fabsf(m[k][1]) * h[1] + fabsf(m[k][2]) * h[2];
    }
    for (int k = 0; k < 3; k++) low[i][k] = b->at[k] - reach[k] - 0.002f, high[i][k] = b->at[k] + reach[k] + 0.002f;
    uint32_t *to = items + (size_t)i * ITEM;
    for (int k = 0; k < 3; k++) to[k] = bits(b->at[k]), to[7 + k] = bits(h[k]), to[10 + k] = bits(before[i].at[k]);
    for (int k = 0; k < 4; k++) to[3 + k] = bits(q[k]), to[13 + k] = bits(before[i].turn[k]);
    float glow = 0;
    if (i < brick_count) {
      const struct file *f = &files[bricks[i].file];
      if (f->works > 0) {   /* The compiler's eye goes down the file, brick by brick, over and over. */
        const int all = (f->count + LINES - 1) / LINES;
        const float at = fmodf((float)(ui_now - f->works) * 1.1f, 1) * (float)(all + 4) - 2, off = (float)(bricks[i].first / LINES) - at;
        glow = 0.35f + 1.5f * expf(-off * off * 0.7f);
      }
    }
    heat[i] += (glow - heat[i]) * (glow > heat[i] ? 0.35f : 0.04f);
    to[17] = bits(heat[i]);
    to[18] = i < brick_count ? (uint32_t)files[bricks[i].file].tone | (uint32_t)(bricks[i].file + 1) << 8 : 1;
    to[19] = (uint32_t)(i == focus_brick);
    to[20] = lit[i].rows[0], to[21] = lit[i].rows[1], to[22] = bits(lit[i].lit);
    order[i] = i;
  }
  nodes_out = nodes;
  node_at = 0;
  if (body_count) grow(order, 0, body_count, 1);
  return node_at + 1;
}

/* ---- the start ---- */

int gravity_open(const char *from, const char *into) {
  signal(SIGPIPE, SIG_IGN);
  snprintf(root, sizeof root, "%s", from);
  snprintf(build, sizeof build, "%s", into);
  char player[300];
  snprintf(player, sizeof player, "%s/sound", build);
  sound_open(player);
  add_folder("src");
  add_folder("include/box3d");
  first_test = file_count;
  add_folder("test");
  last_test = file_count;
  add_file("city.c", "city.c");
  add_file("city.h", "city.h");
  if (file_count < 4) return 0;
  lay_out();
  text = calloc((size_t)brick_count * TEXT_WORDS, 4);
  far_text = calloc((size_t)brick_count * FAR_WORDS, 4);
  past = malloc((size_t)PAST * MOST * sizeof *past);
  if (!text || !far_text || !past) return 0;
  for (int i = 0; i < file_count; i++) lay_text(i);
  memcpy(now_bodies, first, sizeof first);
  body_count = brick_count;
  for (int i = 0; i < brick_count; i++) memcpy(before[i].at, first[i].at, sizeof before[i].at), memcpy(before[i].turn, first[i].turn, sizeof before[i].turn);
  if (!start_engine(first, brick_count)) state = CRASHED;
  return brick_count;
}

int gravity_bricks(void) { return brick_count; }
const uint32_t *gravity_text(void) { return text; }
const uint32_t *gravity_far(void) { return far_text; }

int gravity_fresh(int *from, int *count) {
  *from = fresh_from, *count = fresh_to - fresh_from;
  fresh_from = 1 << 30, fresh_to = 0;
  return *count > 0;
}

/* ---- what is changed ---- */

/* Before the first change to a file its lines are kept. */
static void keep_first(struct file *f) {
  if (f->first_lines) return;
  f->first_count = f->count;
  f->first_lines = malloc((size_t)f->count * sizeof *f->first_lines);
  for (int i = 0; i < f->count; i++) f->first_lines[i] = strdup(f->lines[i]);
}

void set_line(int which, int line, const char *letters) {
  struct file *f = &files[which];
  keep_first(f);
  free(f->lines[line]);
  f->lines[line] = strdup(letters);
  f->unsaved = 1;
  lay_text(which);
}

void insert_line(int which, int line, const char *letters) {
  struct file *f = &files[which];
  keep_first(f);
  f->lines = realloc(f->lines, (size_t)(f->count + 1) * sizeof *f->lines);
  memmove(f->lines + line + 1, f->lines + line, (size_t)(f->count - line) * sizeof *f->lines);
  f->lines[line] = strdup(letters);
  f->count++;
  f->unsaved = 1;
  lay_text(which);
}

void remove_line(int which, int line) {
  struct file *f = &files[which];
  if (f->count < 2) return;
  keep_first(f);
  free(f->lines[line]);
  memmove(f->lines + line, f->lines + line + 1, (size_t)(f->count - line - 1) * sizeof *f->lines);
  f->count--;
  f->unsaved = 1;
  lay_text(which);
}

/* Every file as it was; 1 where one had been changed. */
int restore_all(void) {
  int changed = 0;
  for (int i = 0; i < file_count; i++) {
    struct file *f = &files[i];
    if (!f->first_lines) continue;
    for (int l = 0; l < f->count; l++) free(f->lines[l]);
    free(f->lines);
    f->lines = f->first_lines, f->count = f->first_count;
    f->first_lines = NULL;
    f->unsaved = 1;
    changed = 1;
    lay_text(i);
  }
  return changed;
}

/* A line of FILE that holds LETTERS, -1 without. */
int find_line(int which, const char *letters) {
  for (int i = 0; i < files[which].count; i++) if (strstr(files[which].lines[i], letters)) return i;
  return -1;
}

int file_named(const char *name) {
  for (int i = 0; i < file_count; i++) if (!strcmp(files[i].name, name)) return i;
  return -1;
}

int file_of_brick(int brick) { return brick >= 0 && brick < brick_count ? bricks[brick].file : -1; }

int brick_of_line(int which, int line) {
  const int b = line / LINES;
  return files[which].brick + (b < files[which].bricks ? b : files[which].bricks - 1);
}

/* Where a brick's side is and which way it looks: SIDE 0 its front, 1 its back. */
void brick_place(int brick, int side, float *at, float *out) {
  const struct body *b = &now_bodies[brick];
  const float x = b->turn[0], y = b->turn[1], z = b->turn[2], w = b->turn[3], s = side ? -1.0f : 1.0f;
  out[0] = 2 * (x * z + y * w) * s, out[1] = 2 * (y * z - x * w) * s, out[2] = (1 - 2 * (x * x + y * y)) * s;
  for (int k = 0; k < 3; k++) at[k] = b->at[k] + out[k] * b->half[2];
}

/* The brick a ray meets first, -1 none; SIDE 0 its front, 1 its back, 2 another; ROW the line there. */
int gravity_pick(const float *o, const float *d, int *side, int *row) {
  float best = 1e9f;
  int found = -1;
  for (int i = 0; i < brick_count; i++) {
    const struct body *b = &now_bodies[i];
    const float x = -b->turn[0], y = -b->turn[1], z = -b->turn[2], w = b->turn[3];
    float p[3], v[3];
    const float from[2][3] = {{o[0] - b->at[0], o[1] - b->at[1], o[2] - b->at[2]}, {d[0], d[1], d[2]}};
    for (int k = 0; k < 2; k++) {
      const float *a = from[k];
      const float tx = 2 * (y * a[2] - z * a[1]), ty = 2 * (z * a[0] - x * a[2]), tz = 2 * (x * a[1] - y * a[0]);
      float *to = k ? v : p;
      to[0] = a[0] + w * tx + y * tz - z * ty, to[1] = a[1] + w * ty + z * tx - x * tz, to[2] = a[2] + w * tz + x * ty - y * tx;
    }
    float near = 0, far = best;
    int axis = 0;
    for (int k = 0; k < 3; k++) {
      const float inverse = 1 / (fabsf(v[k]) > 1e-7f ? v[k] : 1e-7f);
      float a = (-b->half[k] - p[k]) * inverse, c = (b->half[k] - p[k]) * inverse;
      if (a > c) { const float t = a; a = c; c = t; }
      if (a > near) near = a, axis = k;
      if (c < far) far = c;
    }
    if (near >= far || near <= 0) continue;
    best = near, found = i;
    *side = axis != 2 ? 2 : (v[2] < 0 ? 0 : 1);
    *row = (int)((1 - (p[1] + v[1] * near) / b->half[1]) * 0.5f * ROWS);
    if (*row < 0) *row = 0;
    if (*row >= ROWS) *row = ROWS - 1;
  }
  return found;
}

/* Where the bricks are: their middle, and how far they lie from it. */
float city_middle(float *at) {
  float far = 0;
  int count = 0;
  at[0] = at[1] = at[2] = 0;
  for (int i = 0; i < brick_count; i++) if (now_bodies[i].at[1] > -50) {
    for (int k = 0; k < 3; k++) at[k] += now_bodies[i].at[k];
    count++;
  }
  if (!count) return 0;
  for (int k = 0; k < 3; k++) at[k] /= (float)count;
  for (int i = 0; i < brick_count; i++) if (now_bodies[i].at[1] > -50) far += hypotf(now_bodies[i].at[0] - at[0], hypotf(now_bodies[i].at[1] - at[1], now_bodies[i].at[2] - at[2]));
  return far / (float)count;
}

int gravity_bodies(void) { return body_count; }
