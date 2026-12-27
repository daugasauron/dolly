/* gravity.c: the files, the bricks they make, the engine that moves those, the cannon, and how the city heals. The city is the source of
   Box3D; the engine is that source compiled, and city.c. */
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

enum { FILES = 160 };

enum { PLAIN, COMMENT, KEYWORD, NUMBER, STRING, DIRECTIVE, TYPE, CALL };

struct file {
  char path[320], name[64], **lines;
  int count, bricks, brick, base;          /* How many bricks, the first of them, how wide its tower is. */
  float x, z;
};

static struct file files[FILES];
static int file_count;
static struct { int file, first; } bricks[MOST];
static int brick_count;
static uint32_t *text, *far_text;
static int fresh_from = 1 << 30, fresh_to;

static struct body first[MOST], now_bodies[MOST];
static struct body before[MOST];          /* As they were in the last picture. */
int awake;
static float heat[MOST];

int state = STANDS;
static char root[256], build[256];
static pid_t engine;
static int engine_in = -1, engine_out = -1;
static int front;                          /* The file the eye comes from. */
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
static void kinds_of(const char *line, uint8_t *kinds, int most, int *comment) {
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

static uint32_t mean(const float *sum, float count) {
  uint32_t out = 0;
  for (int c = 0; c < 3; c++) {
    float v = sqrtf(sum[c] / count) * 255 + 0.5f;
    out |= (uint32_t)(v > 255 ? 255 : v) << (8 * c);
  }
  return out;
}

/* What is written on a file's bricks, and what they are from afar. */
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
      const int size = (int)strlen(letters);
      for (int cell = 0; cell < 10; cell++) {
        float sum[3] = {0};
        for (int x = cell * 10; x < cell * 10 + 10; x++) {
          uint32_t c = x < size ? (uint32_t)letters[x] & 127 : 0;
          if (c < 32) c = x < size ? ' ' : 0;
          out[(row * WIDE + x) / 2] |= (c | (uint32_t)kinds[x] << 7) << (x & 1 ? 16 : 0);
          if (c > 32) for (int k = 0; k < 3; k++) sum[k] += inks[kinds[x]][k] * 0.20f;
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

/* The large ones in the middle, each file at the free place nearest to it; the one the eye comes from is in front. */
static void lay_out(void) {
  int order[FILES];
  for (int i = 0; i < file_count; i++) {
    struct file *f = &files[i];
    f->brick = brick_count;
    for (int b = 0; b < f->bricks && brick_count < MOST / 4 * 3; b++) bricks[brick_count].file = i, bricks[brick_count++].first = b * LINES;
    f->bricks = brick_count - f->brick;
    f->base = f->bricks <= 12 ? 2 : (f->bricks <= 60 ? 3 : 4);
    order[i] = i;
  }
  qsort(order, (size_t)file_count, sizeof *order, by_size);
  for (int n = 0; n < file_count; n++) {
    struct file *f = &files[order[n]];
    float best = 1e9f;
    if (order[n] == front) f->x = 0, f->z = 26;
    else for (float z = -34; z <= 34; z += 0.5f) for (float x = -34; x <= 34; x += 0.5f) {
      const float far = x * x + z * z * 1.25f;
      if (far >= best || (z > 21.5f && fabsf(x) < 5)) continue;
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

static int file_named(const char *name) {
  for (int i = 0; i < file_count; i++) if (!strcmp(files[i].name, name)) return i;
  return -1;
}

static int brick_of_line(int which, int line) {
  const int b = line / LINES;
  return files[which].brick + (b < files[which].bricks ? b : files[which].bricks - 1);
}

/* ---- the engine ---- */

/* The world's places: the bricks', then those of the lines that broken bricks fell apart into, the balls', and the ball a hand still holds. */
enum { BALLS = 24, PARTS = 8, SIGNS = 30 };
static int lines_at, balls_at, held_at;
static struct { int brick, slot, row, from; } lines[MOST];   /* ROW of its brick, FROM its first letter. */
static int next_line, next_ball;
static unsigned char broken[MOST];

static const float SIGN = 0.09f, THICK = 0.105f, BREAKS = 8, THROWN = 55, FLIES = 1.0f;

/* Orders wait here for the engine: it may itself wait for its last frame to be read. */
static struct order orders[2 * MOST];
static size_t told, to_tell;
static int ordered;

static void order(int at, const struct body *body) {
  if (to_tell + sizeof *orders > sizeof orders) memmove(orders, (char *)orders + told, to_tell -= told), told = 0;
  if (to_tell + sizeof *orders > sizeof orders) return;
  const struct order one = {at, *body};
  memcpy((char *)orders + to_tell, &one, sizeof one);
  to_tell += sizeof one, ordered++;
}

static void tell_engine(void) {
  while (told < to_tell) {
    const ssize_t n = write(engine_in, (char *)orders + told, to_tell - told);
    if (n <= 0) return;
    told += (size_t)n;
  }
  told = to_tell = 0;
}

static int start_engine(void) {
  char path[300], program[300], list[300];
  int in[2], out[2];
  snprintf(path, sizeof path, "%s/bodies", build);
  snprintf(program, sizeof program, "%s/engine", build);
  snprintf(list, sizeof list, "%s/ran", build);
  FILE *file = fopen(path, "wb");
  if (!file) return 0;
  fwrite(first, sizeof *first, (size_t)brick_count, file);
  if (fclose(file) || pipe2(in, O_CLOEXEC) || pipe2(out, O_CLOEXEC)) return 0;
  char *argv[] = {program, path, list, NULL};
  posix_spawn_file_actions_t acts;
  posix_spawn_file_actions_init(&acts);
  posix_spawn_file_actions_adddup2(&acts, in[0], 0);
  posix_spawn_file_actions_adddup2(&acts, out[1], 1);
  const int failed_to = posix_spawn(&engine, program, &acts, NULL, argv, environ);
  posix_spawn_file_actions_destroy(&acts);
  close(in[0]), close(out[1]);
  engine_in = in[1], engine_out = out[0];
  fcntl(engine_in, F_SETFL, O_NONBLOCK);
  return !failed_to;
}

static struct { struct frame head; struct body bodies[MOST]; unsigned char ran[FUNCTIONS]; } inbox, latest;
static struct { int file, from, to; float lit; } functions[FUNCTIONS];  /* The engine's: how lately each ran. */
static int function_count;

/* The engine's functions: it wrote their list before its first frame. */
static void meet_functions(void) {
  char path[300], name[64];
  int from, to;
  snprintf(path, sizeof path, "%s/ran", build);
  FILE *in = fopen(path, "r");
  while (in && function_count < FUNCTIONS && fscanf(in, "%63s %d %d", name, &from, &to) == 3) {
    functions[function_count].file = file_named(name), functions[function_count].from = from - 1, functions[function_count].to = to - 1;
    function_count++;
  }
  if (in) fclose(in);
}

static size_t frame_size(void) {
  return sizeof inbox.head + (size_t)inbox.head.count * sizeof(struct body) + (size_t)inbox.head.functions;
}
static size_t inbox_size;

/* What the engine wrote, its last whole frame into LATEST: 1 with one, 0 without, -1 at its end. */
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

static uint32_t bits(float v) { uint32_t out; memcpy(&out, &v, 4); return out; }
static float chance(void) { static uint32_t n = 1; n ^= n << 13, n ^= n >> 17, n ^= n << 5; return (float)n / 2147483648.0f - 1; }

/* V of a thing turned by Q. */
static void turned(const float *q, const float *v, float *out) {
  const float x = 2 * (q[1] * v[2] - q[2] * v[1]), y = 2 * (q[2] * v[0] - q[0] * v[2]), z = 2 * (q[0] * v[1] - q[1] * v[0]);
  out[0] = v[0] + q[3] * x + q[1] * z - q[2] * y, out[1] = v[1] + q[3] * y + q[2] * x - q[0] * z, out[2] = v[2] + q[3] * z + q[0] * y - q[1] * x;
}

/* ---- what is struck ---- */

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
    to[4] = bits(clouds[i].size > 0 && age < 6 && state != HEALS ? 1.15f * fminf(1, age * 9) * expf(-age * 0.75f) * (1 - age / 6) : 0);
  }
}

/* Where the line in SLOT lies in its brick: half of them before, half behind. */
static void in_brick(const struct body *brick, int slot, float *at) {
  float out[3];
  turned(brick->turn, (float[]){0, HALF[1] * (1 - ((float)(slot % (PARTS / 2)) + 0.5f) / (PARTS / 4)), slot < PARTS / 2 ? 0.3f : -0.3f}, out);
  for (int k = 0; k < 3; k++) at[k] = brick->at[k] + out[k];
}

static double shot_at = -1;               /* The last shot since the city stood whole, below 0 none. */

/* A brick falls apart into lines of what is written on it. */
static void break_up(int brick, const struct body *b) {
  const struct file *f = &files[bricks[brick].file];
  int rows[LINES], count = 0;
  for (int row = 0; row < LINES && bricks[brick].first + row < f->count; row++) {
    const char *line = f->lines[bricks[brick].first + row];
    if (strspn(line, " ") < WIDE - 20 && strlen(line + strspn(line, " ")) > 2) rows[count++] = row;
  }
  for (int i = 0; i < count && i < PARTS; i++) {
    const int row = rows[count > PARTS ? i * count / PARTS : i], at = lines_at + next_line;
    const char *line = f->lines[bricks[brick].first + row];
    const int from = (int)strspn(line, " "), size = (int)strlen(line) - from;
    struct body one = *b;
    lines[next_line].brick = brick, lines[next_line].slot = i, lines[next_line].row = row, lines[next_line].from = from;
    next_line = (next_line + 1) % (balls_at - lines_at);
    one.half[0] = SIGN * 0.5f * (float)(size < SIGNS ? size : SIGNS), one.half[1] = one.half[2] = THICK;
    in_brick(b, i, one.at);
    for (int k = 0; k < 3; k++) one.speed[k] = b->speed[k] * 0.7f + (one.at[k] - b->at[k]) * 5 + chance() * 1.5f, one.spin[k] = b->spin[k] + chance() * 5;
    order(at, &one);
  }
  order(brick, &(struct body){0});
  broken[brick] = 1;
}

/* Where a ball strikes, the bricks about it break: the more, the larger it is. */
static void strikes(void) {
  for (int i = balls_at; i < latest.head.count && i < held_at; i++) {
    const struct body *was = &now_bodies[i], *is = &latest.bodies[i];
    const float *a = was->speed, *b = is->speed, x = a[0] - b[0], y = a[1] - b[1], z = a[2] - b[2];
    if (!is->half[0] || was->half[0] != is->half[0] || x * x + y * y + z * z < 100) continue;
    const float reach = 1.1f + 1.7f * is->half[0];
    for (int k = 0; k < lines_at; k++) {
      struct body brick = latest.bodies[k];
      float out[3], n = 0;
      for (int j = 0; j < 3; j++) out[j] = brick.at[j] - is->at[j], n += out[j] * out[j];
      if (broken[k] || n > reach * reach) continue;
      for (int j = 0; j < 3; j++) brick.speed[j] += a[j] * 0.12f + out[j] / sqrtf(n) * 5;
      break_up(k, &brick);
    }
  }
}

/* What was struck hard enough breaks; the five loudest blows are heard one by one, the others together. */
static void knock(void) {
  static struct { int i; float jump; } loud[5];
  float all = 0;
  int breaks = 0;
  memset(loud, 0, sizeof loud);
  for (int i = 0; i < balls_at && i < latest.head.count; i++) {
    if (!latest.bodies[i].half[0] || now_bodies[i].half[0] != latest.bodies[i].half[0]) continue;
    const float *a = now_bodies[i].speed, *b = latest.bodies[i].speed;
    const float x = b[0] - a[0], y = b[1] - a[1], z = b[2] - a[2], jump = sqrtf(x * x + y * y + z * z) - 1.3f;
    if (!(jump > 0) || jump > 400) continue;
    const float heard = i < lines_at ? jump : jump * 0.25f;
    all += heard;
    int least = 0;
    for (int k = 1; k < 5; k++) if (loud[k].jump < loud[least].jump) least = k;
    if (heard > loud[least].jump) loud[least].i = i, loud[least].jump = heard;
    if (i < lines_at && !broken[i] && jump > BREAKS && breaks++ < 10) break_up(i, &latest.bodies[i]);
  }
  for (int k = 0; k < 5; k++) if (loud[k].jump > 0) {
    const struct body *b = &latest.bodies[loud[k].i];
    float pan, far;
    ui_hears(b->at, &pan, &far);
    sound_knock(loud[k].i < lines_at ? b->half[1] : 0.2f, loud[k].jump, pan, far);
    if (loud[k].jump > 3.5f) dust(b->at, loud[k].jump);
  }
  sound_rubble(all / 260);
}

static int falling;                        /* How many are seen to move. */

static void take(void) {
  knock();
  strikes();
  falling = 0;
  for (int i = 0; i < latest.head.count; i++) {
    struct body *b = &latest.bodies[i];
    int whole = 1;                         /* A number that is none: such a body is nowhere. */
    for (int k = 0; k < 3; k++) whole &= isfinite(b->at[k]) && fabsf(b->at[k]) < 1e5f;
    for (int k = 0; k < 4; k++) whole &= isfinite(b->turn[k]) != 0;
    now_bodies[i] = whole ? *b : (struct body){0};
    falling += b->speed[0] * b->speed[0] + b->speed[1] * b->speed[1] + b->speed[2] * b->speed[2] > 0.3f;
  }
  awake = latest.head.awake;
  const unsigned char *ran = (const unsigned char *)&latest.bodies[latest.head.count];
  for (int i = 0; i < function_count && i < latest.head.functions; i++) functions[i].lit = ran[i] ? 1 : functions[i].lit * 0.93f;
}

/* ---- the cannon ---- */

static struct { float from[3], way[3], radius; } waiting[4];   /* Shots while it heals. */
static int waiting_count;

/* A ball a hand holds before the eye; none with a radius of 0. */
void gravity_hold(const float *at, float radius) {
  now_bodies[held_at] = (struct body){.half = {radius}, .at = {at[0], at[1], at[2]}, .turn = {0, 0, 0, 1}};
}

/* A ball from FROM to the place the eye sees along WAY: thrown so much higher as it falls until there. */
void gravity_shoot(const float *from, const float *way, float radius) {
  if (state == HEALS) {
    if (waiting_count == 4) return;
    memcpy(waiting[waiting_count].from, from, sizeof waiting->from), memcpy(waiting[waiting_count].way, way, sizeof waiting->way);
    waiting[waiting_count++].radius = radius;
    return;
  }
  const float far = fminf(gravity_meets(from, way), way[1] < -0.02f ? -from[1] / way[1] : 150);
  struct body ball = {.half = {radius}, .at = {from[0], from[1], from[2]}, .turn = {0, 0, 0, 1}, .speed = {way[0] * THROWN, way[1] * THROWN + 5 * far / THROWN, way[2] * THROWN}};
  order(balls_at + next_ball, &ball);
  now_bodies[balls_at + next_ball] = (struct body){0};
  next_ball = (next_ball + 1) % BALLS;
  shot_at = ui_now;
  sound_shot(radius);
}

/* ---- the city heals ---- */

static struct body were[MOST];
static float heals_at, heals_until;
static int heard_by;                      /* The engine has the whole city again once it heard so many orders. */
static double typed_from[MOST];

static int is_away(int i) {
  const float *a = now_bodies[i].at, *b = first[i].at, *p = now_bodies[i].turn, *q = first[i].turn;
  return broken[i] || fabsf(a[0] - b[0]) + fabsf(a[1] - b[1]) + fabsf(a[2] - b[2]) > 0.03f || fabsf(p[0] * q[0] + p[1] * q[1] + p[2] * q[2] + p[3] * q[3]) < 0.9999f;
}

/* From the ground up, and not all of a row at once. */
static float begins(int brick) { return first[brick].at[1] * 0.045f + (float)(brick * 7919 % 97) * 0.004f; }

/* The engine is told at once how all stands; meanwhile the pieces are seen to fly there. */
static void heal(void) {
  memcpy(were, now_bodies, sizeof were);
  for (int i = 0; i < MOST; i++) memset(now_bodies[i].speed, 0, sizeof now_bodies[i].speed);   /* Or what was still falling would break at home. */
  heals_at = heals_until = 0;
  for (int i = lines_at; i < held_at; i++) order(i, &(struct body){0});   /* Those too that were ordered and not seen yet. */
  for (int i = 0; i < brick_count; i++) if (is_away(i)) order(i, &(struct body){0});
  for (int i = 0; i < brick_count; i++) if (is_away(i)) order(i, &first[i]), heals_until = fmaxf(heals_until, begins(i) + FLIES);
    else were[i].half[0] = 0;
  heard_by = ordered, state = HEALS, awake = 0;
}

static void fly(int i, const struct body *home, float begin) {
  const struct body *from = &were[i];
  float s = fmaxf(0, fminf(1, (heals_at - begin) / FLIES)), far = 0, along = 0;
  s = s * s * (3 - 2 * s);
  for (int k = 0; k < 3; k++) far += (home->at[k] - from->at[k]) * (home->at[k] - from->at[k]);
  for (int k = 0; k < 4; k++) along += from->turn[k] * home->turn[k];
  for (int k = 0; k < 3; k++) now_bodies[i].at[k] = from->at[k] + (home->at[k] - from->at[k]) * s;
  now_bodies[i].at[1] += sinf(s * 3.1415927f) * fminf(3, sqrtf(far) * 0.2f);
  float size = 0;
  for (int k = 0; k < 4; k++) now_bodies[i].turn[k] = from->turn[k] * (along < 0 ? s - 1 : 1 - s) + home->turn[k] * s, size += now_bodies[i].turn[k] * now_bodies[i].turn[k];
  for (int k = 0; k < 4; k++) now_bodies[i].turn[k] /= sqrtf(size);
}

static void healing(float dt) {
  heals_at += waiting_count ? dt * 7 : dt;
  for (int i = 0; i < brick_count; i++) {
    if (broken[i]) {                       /* It grows about its lines as they arrive, and is empty yet. */
      const float grown = fmaxf(0, fminf(1, (heals_at - begins(i) - FLIES) * 8 + 1));
      if (grown > 0 && !now_bodies[i].half[0]) typed_from[i] = ui_now, heat[i] = 1;
      now_bodies[i] = first[i];
      for (int k = 0; k < 3; k++) now_bodies[i].half[k] *= grown;
    } else if (were[i].half[0]) fly(i, &first[i], begins(i));
  }
  for (int i = lines_at; i < balls_at; i++) if (were[i].half[0]) {
    const int brick = lines[i - lines_at].brick;
    struct body home = first[brick];
    in_brick(&first[brick], lines[i - lines_at].slot, home.at);
    fly(i, &home, begins(brick));
    if (heals_at > begins(brick) + FLIES) now_bodies[i] = (struct body){0};
  }
  for (int i = balls_at; i < held_at; i++) now_bodies[i].half[0] = were[i].half[0] * fmaxf(0, 1 - heals_at * 3);
  if (heals_at < heals_until || latest.head.heard < heard_by) return;
  memset(broken, 0, sizeof broken);
  state = STANDS, shot_at = -1;
  for (int i = 0; i < waiting_count; i++) gravity_shoot(waiting[i].from, waiting[i].way, waiting[i].radius);
  waiting_count = 0;
}

void gravity_tick(double now, double dt) {
  static double still;
  ui_now = now;
  memcpy(before, now_bodies, sizeof before);
  if (engine_out < 0) return;
  tell_engine();
  const int heard = hear(engine_out);
  if (heard < 0) {
    close(engine_out), close(engine_in), engine_out = -1;
    waitpid(engine, NULL, 0);
    sound_rubble(0);
    state = FAILED, awake = 0;
    return;
  }
  if (heard && !function_count) meet_functions();
  if (state == HEALS) { healing((float)dt); return; }
  if (heard) take();
  /* Few of them move, or it has taken long: enough was seen of it. */
  still = shot_at >= 0 && falling < 20 ? still + dt : 0;
  if (shot_at >= 0 && now - shot_at > 4 && (still > 1.5 || now - shot_at > 11)) still = 0, sound_rubble(0), heal();
}

/* ---- for the picture ---- */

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
  int there = 0;
  static struct { uint32_t rows[2]; float lit; } lit[MOST];
  memset(lit, 0, sizeof lit);
  for (int i = 0; i < function_count; i++) if (functions[i].lit > 0.04f && functions[i].file >= 0) {
    for (int l = functions[i].from; l <= functions[i].to; l++) {
      const int brick = brick_of_line(functions[i].file, l), row = l % LINES;
      lit[brick].rows[row / ROWS] |= 1u << (row % ROWS);
      if (functions[i].lit > lit[brick].lit) lit[brick].lit = functions[i].lit;
    }
  }
  for (int i = 0; i <= held_at; i++) {
    const struct body *b = &now_bodies[i], *was = before[i].half[0] ? &before[i] : b;
    if (!b->half[0]) continue;
    const float *q = b->turn, *h = b->half;
    float reach[3];
    const float x = q[0], y = q[1], z = q[2], w = q[3];
    const float m[3][3] = {{1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)},
      {2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)}, {2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)}};
    for (int k = 0; k < 3; k++) reach[k] = !h[1] ? h[0] : fabsf(m[k][0]) * h[0] + fabsf(m[k][1]) * h[1] + fabsf(m[k][2]) * h[2];
    for (int k = 0; k < 3; k++) low[i][k] = b->at[k] - reach[k] - 0.002f, high[i][k] = b->at[k] + reach[k] + 0.002f;
    uint32_t *to = items + (size_t)i * ITEM;
    for (int k = 0; k < 3; k++) to[k] = bits(b->at[k]), to[7 + k] = bits(h[k]), to[10 + k] = bits(was->at[k]);
    for (int k = 0; k < 4; k++) to[3 + k] = bits(q[k]), to[13 + k] = bits(was->turn[k]);
    heat[i] *= 0.96f;
    to[17] = bits(heat[i]);
    const int is_line = i >= lines_at && i < balls_at, brick = is_line ? lines[i - lines_at].brick : i;
    const double signs = (ui_now - typed_from[brick]) * 2000;
    to[18] = i < balls_at ? (uint32_t)(bricks[brick].file + 1) : 0;
    to[19] = !is_line && signs < ROWS * WIDE ? (uint32_t)signs + 1 : 0;
    to[20] = lit[i].rows[0], to[21] = lit[i].rows[1], to[22] = bits(lit[i].lit);
    to[23] = is_line ? 1u << 31 | (uint32_t)brick << 16 | (uint32_t)lines[i - lines_at].row << 8 | (uint32_t)lines[i - lines_at].from : 0;
    order[there++] = i;
  }
  nodes_out = nodes;
  node_at = 0;
  if (there) grow(order, 0, there, 1);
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
  add_file("city.c", "city.c");
  add_file("city.h", "city.h");
  front = file_count - 2;
  if (front < 0 || !files[0].count) return 0;
  lay_out();
  text = calloc((size_t)brick_count * TEXT_WORDS, 4);
  far_text = calloc((size_t)brick_count * FAR_WORDS, 4);
  if (!text || !far_text) return 0;
  for (int i = 0; i < file_count; i++) lay_text(i);
  memcpy(now_bodies, first, sizeof first);
  lines_at = brick_count, held_at = MOST - 1, balls_at = held_at - BALLS;
  for (int i = 0; i < brick_count; i++) typed_from[i] = -9;
  if (!start_engine()) state = FAILED;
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

/* ---- for the eye ---- */

/* The middle of the brick the eye comes from: it looks toward +z. */
void gravity_place(float *at) { memcpy(at, first[files[front].brick].at, sizeof first->at); }

/* The first body along D from O, up to the balls, or -1; FAR how far it is, SIDE and ROW the line that is met on a brick's front (0) or back (1). */
static int first_along(const float *o, const float *d, float *far_off, int *side, int *row) {
  int found = -1;
  *far_off = 1e9f;
  for (int i = 0; i < balls_at; i++) {
    const struct body *b = &now_bodies[i];
    if (!b->half[0]) continue;
    const float x = -b->turn[0], y = -b->turn[1], z = -b->turn[2], w = b->turn[3];
    float p[3], v[3];
    const float from[2][3] = {{o[0] - b->at[0], o[1] - b->at[1], o[2] - b->at[2]}, {d[0], d[1], d[2]}};
    for (int k = 0; k < 2; k++) {
      const float *a = from[k];
      const float tx = 2 * (y * a[2] - z * a[1]), ty = 2 * (z * a[0] - x * a[2]), tz = 2 * (x * a[1] - y * a[0]);
      float *to = k ? v : p;
      to[0] = a[0] + w * tx + y * tz - z * ty, to[1] = a[1] + w * ty + z * tx - x * tz, to[2] = a[2] + w * tz + x * ty - y * tx;
    }
    float near = 0, far = *far_off;
    int axis = 0;
    for (int k = 0; k < 3; k++) {
      const float inverse = 1 / (fabsf(v[k]) > 1e-7f ? v[k] : 1e-7f), a = (-b->half[k] - p[k]) * inverse, c = (b->half[k] - p[k]) * inverse;
      if (fminf(a, c) > near) near = fminf(a, c), axis = k;
      far = fminf(far, fmaxf(a, c));
    }
    if (near >= far || near <= 0) continue;
    *far_off = near, found = i;
    *side = axis == 2 && v[2] > 0;
    *row = axis == 1 ? 0 : (int)fmaxf(0, fminf(ROWS - 1, (1 - (p[1] + v[1] * near) / b->half[1]) * 0.5f * ROWS));
  }
  return found;
}

float gravity_meets(const float *o, const float *d) {
  float far;
  int side, row;
  first_along(o, d, &far, &side, &row);
  return far;
}

/* Whose line is seen along D from O: a brick's, or one that lies in the street. Returns the file, or -1. */
int gravity_line_at(const float *o, const float *d, int *line) {
  float far;
  int side, row;
  const int i = first_along(o, d, &far, &side, &row), is_line = i >= lines_at;
  if (i < 0) return -1;
  const int brick = is_line ? lines[i - lines_at].brick : i, which = bricks[brick].file;
  *line = bricks[brick].first + (is_line ? lines[i - lines_at].row : side * ROWS + row);
  if (*line >= files[which].count) *line = files[which].count - 1;
  return which;
}

const char *gravity_name(int which, int *count) { return *count = files[which].count, files[which].name; }

/* A line of a file and the kinds of its letters. COMMENT goes from each line to the next. */
const char *gravity_line(int which, int line, uint8_t *kinds, int most, int *comment) {
  kinds_of(files[which].lines[line], kinds, most, comment);
  return files[which].lines[line];
}

/* The middle of the city as it stands. */
void city_middle(float *at) {
  at[0] = at[1] = at[2] = 0;
  for (int i = 0; i < brick_count; i++) for (int k = 0; k < 3; k++) at[k] += first[i].at[k] / (float)brick_count;
}

/* Something is seen to happen. */
int gravity_moves(void) { return awake > 0 || state == HEALS || now_bodies[held_at].half[0] > 0; }

int gravity_bodies(void) { return held_at + 1; }
