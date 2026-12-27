/* The town: a project's files with their lots and streets, and what `seen` tells of its builds. */
#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <math.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

enum { FILES = 6000, DEEP = 256, JOBS = 64, ROADS = 4096, TROUBLES = 16 };
enum { SOURCE, HEADER, PROGRAM };
enum { LOT, WAITS, BUILDS, STANDS, FAILED, GARDEN };
typedef struct { int file; float seconds; } read_; /* a header, and how long it and all it opens took */
typedef struct {
  char *path;               /* from the project's folder */
  const char *name;
  int kind, state, folder;
  long long size;
  struct timespec changed;
  float x, z, half, deep;   /* its lot */
  float seconds, shown;     /* what it costs; the height drawn, on its way there */
  double told;              /* when something last happened here */
  float heat;
  read_ *reads;             /* a source's: what its last compile read */
  int read_count, readers;  /* a header's: how many compiles read it */
} house;
typedef struct { float a[4], b[4]; } road; /* as the shader has them */
typedef struct { char *name; float x, z, wide; int count; } folder_;
typedef struct { int id, file, lane, depth, count; double began, last; int open[DEEP]; double since[DEEP]; read_ reads[2048]; } job;
typedef struct { int lane, file, failed; double began, ended; } span;
typedef struct { int file, line; char said[300]; } trouble;

static struct {
  char root[1000], command[600];
  house houses[FILES];
  int count, programs;
  road roads[ROADS];
  int road_count;
  folder_ folders[600];
  int folder_count;
  float side, plaza;        /* half the island's side, half the middle's */
  int outside, inner_roads; /* files from elsewhere, on an island of their own that grows */
  float land[2][4];         /* the islands: middle, half sides */
  int table[4 * FILES];
  job jobs[JOBS];
  span *spans;
  int span_count, span_room;
  trouble troubles[TROUBLES];
  int trouble_count;
  int record;               /* of the build that runs, 0 for none */
  char held[1 << 16];
  size_t held_count;
  bool building;
  double began, ended, heard; /* the last act's time */
  int status, planned, done;
} town;

static double clock_now(void) {
  struct timespec time;
  clock_gettime(CLOCK_REALTIME, &time);
  return (double)time.tv_sec + (double)time.tv_nsec / 1e9;
}

static int kind_of(const char *path) {
  static const char *const ends[] = {".c", ".cc", ".cpp", ".cxx", ".S", ".h", ".hh", ".hpp", ".hxx", ".inc", ".def"};
  const char *dot = strrchr(path, '.');
  for (int i = 0; dot && i < 11; ++i) if (!strcmp(dot, ends[i])) return i < 5 ? SOURCE : HEADER;
  return -1;
}

static int *slot_of(const char *path) {
  uint32_t hash = 2166136261u;
  for (const char *c = path; *c; ++c) hash = (hash ^ (uint8_t)*c) * 16777619u;
  int at = (int)(hash % (4 * FILES));
  while (town.table[at] && strcmp(town.houses[town.table[at] - 1].path, path)) at = (at + 1) % (4 * FILES);
  return &town.table[at];
}

static int file_at(const char *path) { return *slot_of(path) - 1; }

static int add_file(const char *path, int kind) {
  int *slot = slot_of(path);
  if (*slot || town.count == FILES) return *slot - 1;
  house *h = &town.houses[town.count];
  *h = (house){.path = strdup(path), .kind = kind};
  h->name = strrchr(h->path, '/') ? strrchr(h->path, '/') + 1 : h->path;
  return *slot = ++town.count, town.count - 1;
}

static void walk(const char *folder) {
  char path[2200];
  snprintf(path, sizeof(path), "%s/%s", town.root, folder);
  DIR *open = opendir(path);
  for (struct dirent *one; open && (one = readdir(open));) {
    if (one->d_name[0] == '.') continue;
    char name[1100];
    struct stat is;
    snprintf(name, sizeof(name), "%s%s%s", folder, *folder ? "/" : "", one->d_name);
    snprintf(path, sizeof(path), "%s/%s", town.root, name);
    if (lstat(path, &is)) continue;
    if (S_ISDIR(is.st_mode)) walk(name);
    const int kind = kind_of(name);
    if (!S_ISREG(is.st_mode) || kind < 0) continue;
    const int file = add_file(name, kind);
    if (file >= 0) town.houses[file].size = is.st_size, town.houses[file].changed = is.st_mtim;
  }
  if (open) closedir(open);
}

/* ---- lots and streets: the files in the order of their names, halved again and again, a street between two halves ---- */

static int order[FILES];
static float weight_of(const house *h) { return 170 + 4.2f * sqrtf((float)h->size); }

static int in_order(const void *a, const void *b) {
  const house *one = &town.houses[*(const int *)a], *two = &town.houses[*(const int *)b];
  if (one->folder != two->folder) return one->folder - two->folder;
  return strcmp(one->name, two->name);
}

static void add_road(float x0, float z0, float x1, float z1, float wide, int lanes) {
  if (town.road_count == ROADS) return;
  const float lift = lanes > 2 ? 0.06f : lanes > 1 ? 0.03f : 0;
  town.roads[town.road_count++] = (road){{x0, z0, x1, z1}, {wide / 2, lanes, 1, lift}};
}

static void split(int low, int high, float x0, float z0, float x1, float z1) {
  const int count = high - low;
  if (count == 1) {
    house *h = &town.houses[order[low]];
    h->x = (x0 + x1) / 2, h->z = (z0 + z1) / 2, h->half = fmaxf((x1 - x0) / 2 - 0.7f, 1), h->deep = fmaxf((z1 - z0) / 2 - 0.7f, 1);
    return;
  }
  if (count < 1) return;
  float all = 0, first = 0;
  for (int i = low; i < high; ++i) all += weight_of(&town.houses[order[i]]);
  int middle = low;
  while (middle < high - 1 && (middle == low || first + weight_of(&town.houses[order[middle]]) / 2 < all / 2)) first += weight_of(&town.houses[order[middle++]]);
  const float gap = count > 110 ? 15 : count > 26 ? 9 : count > 7 ? 5.5f : 0;
  const int lanes = count > 110 ? 4 : count > 26 ? 2 : 1;
  const float part = first / all;
  if (x1 - x0 > z1 - z0) {
    const float at = x0 + (x1 - x0 - gap) * part;
    if (gap > 0) add_road(at + gap / 2, z0, at + gap / 2, z1, gap - 1, lanes);
    split(low, middle, x0, z0, at, z1), split(middle, high, at + gap, z0, x1, z1);
  } else {
    const float at = z0 + (z1 - z0 - gap) * part;
    if (gap > 0) add_road(x0, at + gap / 2, x1, at + gap / 2, gap - 1, lanes);
    split(low, middle, x0, z0, x1, at), split(middle, high, x0, at + gap, x1, z1);
  }
}

static void place_programs(void) {
  int n = 0, across = 1;
  while (across * across < town.programs) ++across;
  const float each = 2 * town.plaza / across;
  for (int i = 0; i < town.count; ++i) {
    house *h = &town.houses[i];
    if (h->kind != PROGRAM) continue;
    const int down = (town.programs + across - 1) / across;
    h->x = -town.plaza + each * (n % across + 0.5f), h->z = (n / across - (down - 1) / 2.f) * each, h->half = h->deep = each / 2 - 2, ++n;
  }
}

static void lay_out(void) {
  float all = 0;
  int count = 0;
  town.folder_count = town.road_count = 0;
  for (int i = 0; i < town.count; ++i) {
    house *h = &town.houses[i];
    if (h->kind == PROGRAM) continue;
    char name[1100];
    snprintf(name, sizeof(name), "%.*s", h->name > h->path ? (int)(h->name - h->path - 1) : 0, h->path);
    int f = 0;
    while (f < town.folder_count && strcmp(town.folders[f].name, name)) ++f;
    if (f == 600) f = 0;
    if (f == town.folder_count) town.folders[town.folder_count++] = (folder_){.name = strdup(name)};
    h->folder = f, all += weight_of(h), order[count++] = i;
  }
  qsort(order, (size_t)count, sizeof(int), in_order);
  town.side = fmaxf(sqrtf(all * 1.32f) / 2 + 30, 110);
  town.plaza = fmaxf(fminf(town.side * 0.11f, 46), 20);
  /* Four quarters about the middle, like a windmill's sails, an avenue between each two. */
  const float s = town.side - 20, p = town.plaza + 9, avenue = 9;
  const float quarters[4][4] = {{-s, -s, p, -p}, {p, -s, s, p}, {-p, p, s, s}, {-s, -p, -p, s}};
  float part = 0;
  for (int q = 0, low = 0; q < 4; ++q) {
    int high = low;
    while (high < count && (q == 3 || part + weight_of(&town.houses[order[high]]) / 2 < all / 4 * (float)(q + 1))) part += weight_of(&town.houses[order[high++]]);
    const float *r = quarters[q];
    split(low, high, r[0] + (q > 0 && q < 3 ? avenue : 0) * (q == 1), r[1] + (q > 1 ? avenue : 0) * (q == 2), r[2] - avenue * (q == 3), r[3] - (q == 0 ? avenue : 0));
    low = high;
  }
  add_road(-s, -p - avenue / 2, p + 0, -p - avenue / 2, 13, 4), add_road(p + avenue / 2, -s, p + avenue / 2, p, 13, 4);
  add_road(-p, p + avenue / 2, s, p + avenue / 2, 13, 4), add_road(-p - avenue / 2, -p, -p - avenue / 2, s, 13, 4);
  const float quay = town.side - 11;
  add_road(-quay, -quay, quay, -quay, 12, 2), add_road(quay, -quay, quay, quay, 12, 2), add_road(quay, quay, -quay, quay, 12, 2), add_road(-quay, quay, -quay, -quay, 12, 2);
  town.inner_roads = town.road_count;
  memcpy(town.land[0], (float[]){0, 0, town.side, town.side}, 16);
  place_programs();
  /* A folder's sign stands in the middle of its lots. */
  for (int i = 0; i < count; ++i) {
    const house *h = &town.houses[order[i]];
    folder_ *f = &town.folders[h->folder];
    f->x += h->x, f->z += h->z, ++f->count;
  }
  for (int i = 0; i < town.folder_count; ++i) town.folders[i].x /= town.folders[i].count, town.folders[i].z /= town.folders[i].count;
}

static int add_program(const char *path) {
  const int was = file_at(path), file = was < 0 ? add_file(path, PROGRAM) : was;
  if (was < 0) ++town.programs, place_programs();
  return file;
}

/* What is not the project's (the system's headers) stands on a second island, eight lots to a block, in the order it was
 * first read: the island grows, but no house moves. */
enum { LOT_WIDE = 17, BLOCK_WIDE = 4 * LOT_WIDE + 9, BLOCK_DEEP = 2 * LOT_WIDE + 9 };
/* Blocks are added at the right and at the far side in turn, which keeps the island square: its extent, and where its last block is. */
static void extent(int blocks, int *across, int *deep, int *c, int *d) {
  *across = *deep = *c = *d = 0;
  for (int b = 0; b < blocks;) {
    const bool wider = *across * BLOCK_WIDE <= *deep * BLOCK_DEEP;
    const int more = wider ? (*deep ? *deep : 1) : *across, last = blocks - 1 - b;
    if (last < more) *c = wider ? *across : last, *d = wider ? last : *deep;
    if (wider) ++*across, *deep = *deep ? *deep : 1;
    else ++*deep;
    b += more;
  }
}

static void lay_outside(void) {
  int across, deep, c, d;
  extent((town.outside + 7) / 8, &across, &deep, &c, &d);
  const float left = town.side + 70, wide = (float)(across * BLOCK_WIDE) + 9, high = (float)(deep * BLOCK_DEEP) + 9, near = town.side * 0.5f - high - 12;
  town.road_count = town.inner_roads;
  if (!town.outside) return;
  memcpy(town.land[1], (float[]){left + wide / 2 + 6, near + high / 2 + 6, wide / 2 + 10, high / 2 + 10}, 16);
  for (int c = 0; c <= across; ++c) add_road(left + 10 + (float)(c * BLOCK_WIDE), near + 6, left + 10 + (float)(c * BLOCK_WIDE), near + 6 + high, 8, 2);
  for (int d = 0; d <= deep; ++d) add_road(left + 6, near + 10 + (float)(d * BLOCK_DEEP), left + 6 + wide, near + 10 + (float)(d * BLOCK_DEEP), 8, 2);
  add_road(town.side - 14, near + high + 1 - BLOCK_DEEP, left + 12, near + high + 1 - BLOCK_DEEP, 11, 2);
}

/* The next lot there. */
static int add_outside(const char *path) {
  const int file = add_file(path, HEADER), n = town.outside;
  if (file < 0) return file;
  int across, deep, c, d;
  extent(n / 8 + 1, &across, &deep, &c, &d);
  house *h = &town.houses[file];
  h->folder = -1, ++town.outside;
  h->x = town.side + 70 + 10 + 4.5f + (float)(c * BLOCK_WIDE) + (n % 4 + 0.5f) * LOT_WIDE, h->z = town.side * 0.5f - 11 - 4.5f - (float)(d * BLOCK_DEEP) - (n / 4 % 2 + 0.5f) * LOT_WIDE;
  h->half = h->deep = LOT_WIDE / 2.f - 0.8f;
  if (n % 8 == 0) lay_outside();
  return file;
}

/* ---- the record ---- */

static float height_of(const house *h) {
  if (h->seconds <= 0) return 0;
  return 5 + 25 * powf(h->seconds, 0.55f);
}

static job *job_of(int id) {
  for (int i = 0; i < JOBS; ++i) if (town.jobs[i].id == id) return &town.jobs[i];
  return NULL;
}

static const char *inside(const char *path) {
  const size_t length = strlen(town.root);
  return !strncmp(path, town.root, length) && path[length] == '/' ? path + length + 1 : NULL;
}

static void forget_reads(house *h) {
  for (int i = 0; i < h->read_count; ++i) {
    house *header = &town.houses[h->reads[i].file];
    header->seconds = fmaxf(header->seconds - h->reads[i].seconds, 0), --header->readers;
  }
  free(h->reads), h->reads = NULL, h->read_count = 0;
}

static void closes(job *j, int depth, double when) {
  while (j->depth >= depth) {
    const read_ one = {j->open[j->depth], (float)(when - j->since[j->depth])};
    bool again = one.file < 0 || j->count == 2048;
    for (int i = 0; i < j->count && !again; ++i) again = j->reads[i].file == one.file;
    if (!again) j->reads[j->count++] = one, town.houses[one.file].seconds += one.seconds, ++town.houses[one.file].readers;
    --j->depth;
  }
}

/* What the loop shows of an act: a header read, a house begun or done. */
static void (*happened)(char what, int from, int to, int lane);

/* A build begins; the fires are out until a compiler finds them again. */
static void begins(double when) {
  town.building = true, town.began = town.heard = when, town.done = town.status = town.trouble_count = town.span_count = 0;
  memset(town.jobs, 0, sizeof(town.jobs));
  for (int i = 0; i < town.count; ++i) if (town.houses[i].state == FAILED) town.houses[i].state = town.houses[i].kind == HEADER ? STANDS : WAITS;
}

/* It has ended: what no compiler came to stands as it did. */
static void ends_with(int status, double when) {
  town.building = false, town.ended = when, town.status = status;
  for (int i = 0; i < town.count; ++i) {
    house *h = &town.houses[i];
    if (h->state == WAITS || h->state == BUILDS) h->state = h->seconds > 0 ? STANDS : LOT;
    if (h->state == LOT && !status && h->kind != PROGRAM) h->state = GARDEN;
  }
}

/* Every house comes down, and is up again when a compiler has been at it. */
static void falls(void) {
  town.planned = 0;
  for (int i = 0; i < town.count; ++i) {
    house *h = &town.houses[i];
    if (h->kind == SOURCE && h->state != LOT && h->state != GARDEN) h->state = WAITS, ++town.planned;
    else if (h->state != GARDEN) h->state = LOT;
    forget_reads(h);
  }
  for (int i = 0; i < town.count; ++i) town.houses[i].seconds = 0;
}

static void take_line(char *line) {
  int at = 0, id = 0;
  double when = 0;
  const char what = line[0];
  if (sscanf(line + 1, " %lf%n", &when, &at) != 1) return;
  char *rest = line + 1 + at + (line[1 + at] == ' ');
  town.heard = when;
  if (what == 'R') { begins(when); return; }
  if (what == 'Q') { ends_with(atoi(rest), when); return; }
  id = (int)strtol(rest, &rest, 10);
  while (*rest == ' ') ++rest;
  job *j = job_of(id);
  if (what == 'B' || what == 'L') {
    const char *path = inside(rest);
    if (!j) j = job_of(0);
    if (!j || !path) return;
    int file = file_at(path), lane = 0;
    if (what == 'L') file = add_program(path);
    if (file < 0) return;
    for (bool taken = true; taken; lane += taken) {
      taken = false;
      for (int i = 0; i < JOBS; ++i) taken |= town.jobs[i].id && town.jobs[i].lane == lane;
    }
    j->id = id, j->file = file, j->lane = lane, j->depth = j->count = 0, j->began = j->last = when;
    forget_reads(&town.houses[file]);
    town.houses[file].state = BUILDS, town.houses[file].told = when;
    if (happened) happened(what, -1, file, j->lane);
    return;
  }
  if (what == 'X') {
    const int row = (int)strtol(rest, &rest, 10);
    char *tab = strchr(rest, '\t');
    if (!tab || town.trouble_count == TROUBLES) return;
    *tab = 0;
    const char *path = inside(rest + (*rest == ' '));
    int file = path ? file_at(path) : -1;
    if (file < 0) file = j ? j->file : -1;
    if (file < 0) return;
    for (int i = 0; i < town.trouble_count; ++i) if (town.troubles[i].file == file && town.troubles[i].line == row) return;
    trouble *t = &town.troubles[town.trouble_count++];
    t->file = file, t->line = row, snprintf(t->said, sizeof(t->said), "%s", tab + 1);
    town.houses[file].state = FAILED;
    return;
  }
  if (!j) return;
  if (what == 'H') {
    const int depth = (int)strtol(rest, &rest, 10);
    const char *path = inside(rest + (*rest == ' '));
    if (depth < 1 || depth >= DEEP) return;
    closes(j, depth, when);
    if (!path) path = rest + (*rest == ' ');
    int file = file_at(path);
    if (file < 0 && *path == '/') file = add_outside(path);
    /* Between, a level may be missing where Clang names a file once only. */
    while (j->depth < depth - 1) j->open[++j->depth] = -1, j->since[j->depth] = when;
    ++j->depth, j->open[j->depth] = file, j->since[j->depth] = when, j->last = when;
    if (file >= 0) {
      town.houses[file].heat = 1;
      if (town.houses[file].state != FAILED) town.houses[file].state = STANDS;
      if (happened) happened('H', file, j->file, j->lane);
    }
    return;
  }
  if (what == 'E') {
    const int status = (int)strtol(rest, &rest, 10);
    const long long size = strtoll(rest, &rest, 10);
    house *h = &town.houses[j->file];
    /* What follows the last header is the source's own: Clang does not tell where a header ends. */
    closes(j, 1, j->last);
    if (h->kind != PROGRAM) {
      h->reads = malloc(sizeof(read_) * (size_t)(j->count + 1)), h->read_count = j->count;
      memcpy(h->reads, j->reads, sizeof(read_) * (size_t)j->count);
      ++town.done;
    } else h->size = size;
    h->seconds = (float)(when - j->began), h->told = when;
    h->state = status ? FAILED : STANDS;
    if (status) for (int i = 0; i < town.trouble_count; ++i) if (town.troubles[i].file != j->file) h->state = LOT; /* The fire is at the header. */
    for (int i = 0; status && i < town.trouble_count; ++i) if (town.troubles[i].file == j->file) h->state = FAILED;
    if (town.span_count == town.span_room) town.spans = realloc(town.spans, sizeof(span) * (size_t)(town.span_room = town.span_room * 2 + 256));
    town.spans[town.span_count++] = (span){j->lane, j->file, status, j->began, when};
    j->id = 0;
    if (happened) happened('E', j->file, status, j->lane);
  }
}

static void take_record(void) {
  for (ssize_t got; town.record > 0 && (got = read(town.record, town.held + town.held_count, sizeof(town.held) - 1 - town.held_count)) > 0;) {
    town.held_count += (size_t)got, town.held[town.held_count] = 0;
    char *line = town.held;
    for (char *end; (end = strchr(line, '\n')); line = end + 1) *end = 0, take_line(line);
    town.held_count = strlen(line);
    memmove(town.held, line, town.held_count);
  }
}

static bool reads(const house *source, int header) {
  for (int i = 0; i < source->read_count; ++i) if (source->reads[i].file == header) return true;
  return false;
}
