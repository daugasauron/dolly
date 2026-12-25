#include "tree.h"

#include <dirent.h>
#include <fcntl.h>
#include <math.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

enum { MOST_THREADS = 64, PATH = 4096, TALLEST = 4095, FILE_BITS = 20 };

typedef struct node {
  char *name;
  struct node *parent, **children;
  int count, room, file; /* FILE: its number, -1 a folder. */
  uint32_t size;
  double changed;
  float weight;
  int x, y, width, height, top;
} node;

static node *root_node, **files, **folders;
static int file_count, file_room, folder_count, folder_room, side;
static uint32_t *grid;
static char root_path[PATH];

static void *grown(void *list, int count, int *room, size_t each) {
  if (count < *room) return list;
  *room = *room ? *room * 2 : 16;
  return realloc(list, (size_t)*room * each);
}

static node *walk(char *path, size_t length, const char *name, node *parent) {
  node *folder = calloc(1, sizeof *folder);
  folder->name = strdup(name), folder->parent = parent, folder->file = -1;
  DIR *open = opendir(path);
  if (!open) return folder;
  for (struct dirent *entry; (entry = readdir(open));) {
    if (entry->d_name[0] == '.' || length + strlen(entry->d_name) + 2 > PATH) continue;
    const size_t whole = length + (size_t)snprintf(path + length, PATH - length, "/%s", entry->d_name);
    struct stat status;
    node *child = NULL;
    if (lstat(path, &status) == 0) {
      if (S_ISDIR(status.st_mode)) child = walk(path, whole, entry->d_name, folder);
      else if (S_ISREG(status.st_mode)) {
        child = calloc(1, sizeof *child);
        child->name = strdup(entry->d_name), child->parent = folder, child->size = (uint32_t)status.st_size, child->changed = (double)status.st_mtim.tv_sec;
        child->weight = 14 + powf((float)status.st_size, 0.55f);
      }
    }
    path[length] = 0;
    if (!child || (child->file < 0 && !child->count)) continue;
    folder->children = grown(folder->children, folder->count, &folder->room, sizeof *folder->children);
    folder->children[folder->count++] = child;
    folder->weight += child->weight;
  }
  closedir(open);
  return folder;
}

static int heavier(const void *a, const void *b) {
  const node *x = *(node *const *)a, *y = *(node *const *)b;
  return x->weight != y->weight ? (x->weight < y->weight) - (x->weight > y->weight) : strcmp(x->name, y->name);
}

static void fill(const node *at, uint32_t word) {
  for (int y = at->y; y < at->y + at->height; y++)
    for (int x = at->x; x < at->x + at->width; x++) grid[(size_t)y * side + x] = word;
}

static void plan(node *at, float x, float y, float width, float height, int depth);

/* Children in rows of near squares (Bruls, Huizing and van Wijk's squarified treemap). */
static void lay(node *folder, float x, float y, float width, float height, int depth) {
  float left = folder->weight;
  for (int from = 0; from < folder->count;) {
    const int across = width < height;
    const float length = across ? width : height, area = width * height / left;
    float sum = 0, worst = 1e30f;
    int to = from;
    while (to < folder->count) {
      const float next = sum + folder->children[to]->weight, thick = next * area / length;
      const float first = folder->children[from]->weight * area / thick, last = folder->children[to]->weight * area / thick;
      const float ratio = fmaxf(fmaxf(first / thick, thick / first), fmaxf(last / thick, thick / last));
      if (ratio > worst) break;
      worst = ratio, sum = next, to++;
    }
    const float thick = sum * area / length;
    float along = 0;
    for (; from < to; from++) {
      const float part = folder->children[from]->weight * area / thick;
      if (across) plan(folder->children[from], x + along, y, part, thick, depth);
      else plan(folder->children[from], x, y + along, thick, part, depth);
      along += part;
    }
    if (across) y += thick, height -= thick;
    else x += thick, width -= thick;
    left -= sum;
  }
}

static int tall(const node *at, uint32_t size) {
  const int high = at->parent->top + 16 * 2 + (int)(16 * 3.4f * log2f(1 + (float)size / 160));
  return size ? high < TALLEST ? high : TALLEST : at->parent->top;
}

static void plan(node *at, float x, float y, float width, float height, int depth) {
  at->x = (int)roundf(x), at->y = (int)roundf(y);
  at->width = (int)roundf(x + width) - at->x, at->height = (int)roundf(y + height) - at->y;
  if (at->file >= 0) {
    at->file = file_count;
    files = grown(files, file_count, &file_room, sizeof *files), files[file_count++] = at;
    if (at->width > 3) at->width--; /* An alley, where there is room. */
    if (at->height > 3) at->height--;
    at->top = tall(at, at->size);
    fill(at, (uint32_t)(at->file + 1) | (uint32_t)at->top << FILE_BITS);
    return;
  }
  folders = grown(folders, folder_count, &folder_room, sizeof *folders), folders[folder_count++] = at;
  at->top = depth * 40;
  const float narrow = fminf(width, height), street = narrow > 400 ? 6 : narrow > 120 ? 3 : narrow > 30 ? 2 : narrow > 10 ? 1 : 0;
  at->x += (int)street / 2, at->y += (int)street / 2, at->width -= (int)street, at->height -= (int)street;
  fill(at, (uint32_t)at->top << FILE_BITS);
  qsort(at->children, (size_t)at->count, sizeof *at->children, heavier);
  const float edge = street > 1 ? street : street / 2;
  lay(at, x + edge, y + edge, width - 2 * edge, height - 2 * edge, depth + 1);
}

int tree_grid_words(void) { return (4 * side * side - 1) / 3; }

static struct { char *path; uint32_t size; } *expected;
static int expected_count, expected_room;
void tree_expect(const char *path, uint32_t size) {
  expected = grown(expected, expected_count, &expected_room, sizeof *expected);
  expected[expected_count].path = strdup(path), expected[expected_count++].size = size;
}

static void make(const char *path, uint32_t size) {
  const float weight = 14 + powf((float)size, 0.55f);
  node *at = root_node;
  for (;;) {
    const size_t length = strcspn(path, "/");
    node *next = NULL;
    for (int i = 0; i < at->count && !next; i++)
      if (!strncmp(at->children[i]->name, path, length) && !at->children[i]->name[length]) next = at->children[i];
    if (next && (!path[length] || next->file >= 0)) return; /* It is there. */
    if (!next) {
      next = calloc(1, sizeof *next);
      next->name = strndup(path, length), next->parent = at, next->file = path[length] ? -1 : 0;
      at->children = grown(at->children, at->count, &at->room, sizeof *at->children), at->children[at->count++] = next;
    }
    at = next;
    if (!path[length]) break;
    path += length + 1;
  }
  for (; at; at = at->parent) at->weight += weight;
}

/* The heights' halves over a part of the ground. */
static void halve(int left, int top, int right, int bottom) {
  uint32_t *upper = grid, *lower = grid + (size_t)side * side;
  for (int width = side; width > 1; width /= 2) {
    left /= 2, top /= 2, right = (right + 1) / 2, bottom = (bottom + 1) / 2;
    for (int y = top; y < bottom; y++)
      for (int x = left; x < right; x++) {
        uint32_t most = 0;
        for (int corner = 0; corner < 4; corner++) {
          uint32_t word = upper[(size_t)(y * 2 + corner / 2) * width + x * 2 + corner % 2];
          if (width == side) word >>= FILE_BITS;
          if (word > most) most = word;
        }
        lower[(size_t)y * (width / 2) + x] = most;
      }
    upper = lower, lower += (size_t)(width / 2) * (width / 2);
  }
}

int tree_open(const char *root, int cells) {
  char path[PATH];
  side = cells;
  snprintf(root_path, sizeof root_path, "%s", root), snprintf(path, sizeof path, "%s", root);
  root_node = walk(path, strlen(path), root, NULL);
  for (int i = 0; i < expected_count; i++) make(expected[i].path, expected[i].size);
  if (!root_node->count) return -1;
  grid = calloc((size_t)tree_grid_words(), sizeof *grid);
  plan(root_node, 0, 0, (float)side, (float)side, 0);
  halve(0, 0, side, side);
  return file_count;
}

const uint32_t *tree_grid(void) { return grid; }
uint32_t tree_size(int file) { return files[file]->size; }
void tree_place(int file, int32_t *place) {
  const node *at = files[file];
  place[0] = at->x + at->width / 2, place[1] = at->y + at->height / 2, place[2] = at->top / 16;
}

static int changed_top, changed_bottom;
void tree_grow(int file, uint32_t size) {
  node *at = files[file];
  const int top = tall(at, size);
  at->size = size;
  if (top == at->top) return;
  at->top = top;
  fill(at, (uint32_t)(file + 1) | (uint32_t)top << FILE_BITS);
  halve(at->x, at->y, at->x + at->width, at->y + at->height);
  if (changed_top == changed_bottom) changed_top = at->y, changed_bottom = at->y + at->height;
  if (at->y < changed_top) changed_top = at->y;
  if (at->y + at->height > changed_bottom) changed_bottom = at->y + at->height;
}

int tree_changed(int *top, int *rows) {
  *top = changed_top, *rows = changed_bottom - changed_top;
  changed_top = changed_bottom = 0;
  return *rows;
}

int tree_find(const char *path) {
  const node *at = root_node;
  while (*path) {
    const size_t length = strcspn(path, "/");
    int i = 0;
    while (i < at->count && (strncmp(at->children[i]->name, path, length) || at->children[i]->name[length])) i++;
    if (i == at->count) return -1;
    at = at->children[i], path += length;
    if (*path) path++;
  }
  return at->file;
}

static int path_of(const node *at, char *path, int room) {
  if (!at->parent) return snprintf(path, (size_t)room, "%s", root_path);
  const int length = path_of(at->parent, path, room);
  return length + snprintf(path + length, (size_t)(room - length), "/%s", at->name);
}

const char *tree_path(int file) {
  static char path[PATH];
  path_of(files[file], path, PATH);
  return path + strlen(root_path) + 1;
}

static int earlier(const void *a, const void *b) {
  const double x = ((const tree_touched *)a)->seconds, y = ((const tree_touched *)b)->seconds;
  return (x > y) - (x < y);
}

int tree_lately(double lately, tree_touched *touched, int most) {
  const double from = (double)time(NULL) - lately;
  int count = 0;
  for (int i = 0; i < file_count && count < most; i++)
    if (files[i]->changed >= from) touched[count++] = (tree_touched){files[i]->changed, i, 0};
  qsort(touched, (size_t)count, sizeof *touched, earlier);
  return count;
}

int tree_clock(double epoch, const char *form, char *text, int room) {
  const time_t at = (time_t)epoch;
  struct tm parts;
  return (int)strftime(text, (size_t)room, form, localtime_r(&at, &parts));
}

static int larger(const void *a, const void *b) {
  const node *x = *(node *const *)a, *y = *(node *const *)b;
  const int one = x->width * x->height, other = y->width * y->height;
  return (one < other) - (one > other);
}

int tree_folders(tree_folder *out, int most) {
  node **sorted = malloc((size_t)folder_count * sizeof *sorted);
  memcpy(sorted, folders, (size_t)folder_count * sizeof *sorted);
  qsort(sorted, (size_t)folder_count, sizeof *sorted, larger);
  int count = 0;
  for (int i = 0; i < folder_count && count < most; i++) {
    const node *at = sorted[i];
    if (!at->parent || at->count < 3) continue;
    out[count++] = (tree_folder){at->x, at->y, at->width, at->height, at->top, at->name};
  }
  free(sorted);
  return count;
}

/* The search. A thread takes the next few files in the order they stand, so it is a front that moves through the city. */
static struct { pthread_t threads[MOST_THREADS]; int count, length; char text[256]; double begun; } search;
static atomic_uint next_file, done_files, matches, matched, stopping, working;
static atomic_ullong done_bytes;
static atomic_uint took; /* The float seconds of a search that is done. */
static uint32_t *states;

static double seconds(void) {
  struct timespec now;
  clock_gettime(CLOCK_MONOTONIC, &now);
  return (double)now.tv_sec + (double)now.tv_nsec / 1e9;
}

typedef uint8_t lanes __attribute__((vector_size(16)));
typedef uint64_t halves __attribute__((vector_size(16)));

/* The first place at or after FROM with the text, or LENGTH: sixteen places at a time by its first and last byte. */
static size_t found(const uint8_t *bytes, size_t length, size_t from) {
  const size_t text = (size_t)search.length;
  const lanes first = (lanes){0} + (uint8_t)search.text[0], last = (lanes){0} + (uint8_t)search.text[text - 1];
  for (size_t at = from; at + text <= length; at += 16) { /* The buffer has room past its end. */
    lanes one, other;
    memcpy(&one, bytes + at, 16), memcpy(&other, bytes + at + text - 1, 16);
    const lanes both = (lanes)(one == first) & (lanes)(other == last);
    const halves any = (halves)both;
    if (!(any[0] | any[1])) continue;
    for (size_t lane = 0; lane < 16; lane++)
      if (both[lane] && at + lane + text <= length && !memcmp(bytes + at + lane, search.text, text)) return at + lane;
  }
  return length;
}

static uint8_t *contents(int file, uint8_t **buffer, size_t *room, size_t *length) {
  char path[PATH];
  *length = 0;
  path_of(files[file], path, PATH);
  const int open_file = open(path, O_RDONLY | O_CLOEXEC);
  if (open_file < 0) return *buffer;
  struct stat status;
  const size_t size = fstat(open_file, &status) ? 0 : (size_t)status.st_size, need = size + sizeof search.text + 32;
  if (need > *room) *buffer = realloc(*buffer, *room = need * 2);
  const ssize_t got = read(open_file, *buffer, size);
  close(open_file);
  *length = got > 0 ? (size_t)got : 0;
  memset(*buffer + *length, 0, sizeof search.text + 32);
  return *buffer;
}

/* What tree_search_on has read once it keeps: a second search opens no file. tree_again lets it go. */
enum { BLOCK = 16 << 20 };
static struct { uint8_t **bytes, **blocks; uint32_t *lengths; int blocks_count; size_t left; double busy; } held;

static const uint8_t *held_contents(int file, uint8_t **buffer, size_t *room, size_t *length) {
  if (!held.bytes) held.bytes = calloc((size_t)file_count, sizeof *held.bytes), held.lengths = calloc((size_t)file_count, sizeof *held.lengths);
  if (!held.bytes[file]) {
    contents(file, buffer, room, length);
    const size_t need = *length + sizeof search.text + 32;
    if (need > BLOCK) return *buffer;
    if (need > held.left) {
      held.blocks = realloc(held.blocks, (size_t)(held.blocks_count + 1) * sizeof *held.blocks);
      held.blocks[held.blocks_count++] = malloc(BLOCK), held.left = BLOCK;
    }
    held.bytes[file] = held.blocks[held.blocks_count - 1] + BLOCK - held.left, held.left -= need;
    memcpy(held.bytes[file], *buffer, need), held.lengths[file] = (uint32_t)*length;
  }
  *length = held.lengths[file];
  return held.bytes[file];
}

static void let_go(void) {
  for (int i = 0; i < held.blocks_count; i++) free(held.blocks[i]);
  free(held.blocks), free(held.bytes), free(held.lengths);
  memset(&held, 0, sizeof held);
}

static void search_file(int file, uint8_t **buffer, size_t *room, int holds) {
  size_t length;
  const uint8_t *bytes = holds ? held_contents(file, buffer, room, &length) : contents(file, buffer, room, &length);
  uint32_t count = 0;
  if (search.length)
    for (size_t at = 0; (at = found(bytes, length, at)) < length; at += (size_t)search.length) count++;
  const float when = (float)(seconds() - search.begun) + 1e-6f;
  states[file * 2 + 1] = count;
  memcpy(states + file * 2, &when, 4);
  if (count) atomic_fetch_add(&matches, count), atomic_fetch_add(&matched, 1);
  atomic_fetch_add(&done_bytes, length), atomic_fetch_add(&done_files, 1);
}

static void search_ends(void) {
  const float when = (float)(seconds() - search.begun);
  uint32_t word;
  memcpy(&word, &when, 4);
  if (atomic_fetch_sub(&working, 1) == 1) atomic_store(&took, word);
}

int tree_search_on(float most) {
  static uint8_t *buffer;
  static size_t room;
  if (!search.length || search.count || !atomic_load(&working)) return 0;
  const double from = seconds();
  double now = from;
  for (; now < from + most; now = seconds()) {
    const unsigned file = atomic_fetch_add(&next_file, 1);
    if (file >= (unsigned)file_count) {
      held.busy += now - from;
      search_ends();
      return 0;
    }
    search_file((int)file, &buffer, &room, 1);
  }
  held.busy += now - from;
  return 1;
}

static void *searcher(void *unused) {
  (void)unused;
  uint8_t *buffer = NULL;
  size_t room = 0;
  for (;;) {
    const unsigned from = atomic_fetch_add(&next_file, 12);
    for (unsigned file = from; file < from + 12; file++) {
      if (file >= (unsigned)file_count || atomic_load_explicit(&stopping, memory_order_relaxed)) goto end;
      search_file((int)file, &buffer, &room, 0);
    }
  }
end:
  free(buffer);
  search_ends();
  return NULL;
}

void tree_search(const char *text, int threads) {
  atomic_store(&stopping, 1);
  for (int i = 0; i < search.count; i++) pthread_join(search.threads[i], NULL);
  if (!states) states = malloc((size_t)file_count * 8);
  memset(states, 0, (size_t)file_count * 8);
  atomic_store(&working, 0), atomic_store(&stopping, 0), atomic_store(&next_file, 0), atomic_store(&done_files, 0), atomic_store(&done_bytes, 0);
  atomic_store(&matches, 0), atomic_store(&matched, 0), atomic_store(&took, 0);
  snprintf(search.text, sizeof search.text, "%s", text);
  search.length = (int)strlen(search.text), search.count = 0, held.busy = 0;
  if (!search.length) return;
  if (threads <= 0) threads = (int)sysconf(_SC_NPROCESSORS_ONLN);
  if (threads > MOST_THREADS) threads = MOST_THREADS;
  search.begun = seconds();
  atomic_store(&working, (unsigned)threads);
  while (search.count < threads && !pthread_create(&search.threads[search.count], NULL, searcher, NULL)) search.count++;
  atomic_fetch_sub(&working, (unsigned)(threads - (search.count ? search.count : 1))); /* With no thread, tree_search_on's caller works. */
}

int tree_again(void) {
  char root[PATH];
  snprintf(root, sizeof root, "%s", root_path);
  atomic_store(&stopping, 1);
  for (int i = 0; i < search.count; i++) pthread_join(search.threads[i], NULL);
  search.count = 0;
  let_go();
  const int had = file_count;
  char **paths = calloc((size_t)had, sizeof *paths);
  uint32_t *kept = states;
  for (int i = 0; i < had; i++)
    if (kept[i * 2]) paths[i] = strdup(tree_path(i));
  file_count = folder_count = 0, free(grid);
  const int count = tree_open(root, side);
  states = calloc((size_t)(count > 0 ? count : 1), 8);
  for (int i = 0; i < had; i++) {
    const int file = paths[i] ? tree_find(paths[i]) : -1;
    if (file >= 0) memcpy(states + file * 2, kept + i * 2, 8);
    free(paths[i]);
  }
  free(paths), free(kept);
  return count;
}

void tree_act(int file, float seconds, int wrote) {
  memcpy(&states[file * 2], &seconds, 4);
  if (wrote) states[file * 2 + 1]++;
}

void tree_put(int file, uint32_t when, uint32_t count) { states[file * 2] = when, states[file * 2 + 1] = count; }
void tree_forget(void) { memset(states, 0, (size_t)file_count * 8); }
const uint32_t *tree_states(void) { return states; }

void tree_look(tree_progress *p) {
  const uint32_t word = atomic_load(&took);
  *p = (tree_progress){.files = (uint32_t)file_count, .read = atomic_load(&done_files), .matches = atomic_load(&matches), .matched = atomic_load(&matched),
    .threads = (uint32_t)(search.count ? search.count : 1), .running = search.length && atomic_load(&working), .bytes = atomic_load(&done_bytes), .busy = (uint32_t)(held.busy * 1000)};
  if (p->running) p->seconds = (float)(seconds() - search.begun);
  else memcpy(&p->seconds, &word, 4);
}

int tree_line(int file, char *line, int room) {
  uint8_t *buffer = NULL;
  size_t have = 0, length;
  int number = 0;
  line[0] = 0;
  if (!search.length) return 0;
  contents(file, &buffer, &have, &length);
  const size_t at = length ? found(buffer, length, 0) : 0;
  if (at < length) {
    size_t from = at, to = at;
    while (from && buffer[from - 1] != '\n') from--;
    while (to < length && buffer[to] != '\n') to++;
    number = 1;
    for (size_t i = 0; i < from; i++) number += buffer[i] == '\n';
    while (from < at && (buffer[from] == ' ' || buffer[from] == '\t')) from++;
    snprintf(line, (size_t)room, "%.*s", (int)(to - from), (char *)buffer + from);
  }
  free(buffer);
  return number;
}

int tree_lines(int file, int line, int before, int count, char *lines, int room) {
  uint8_t *buffer = NULL;
  size_t have = 0, length, from = 0;
  int number = 1, chosen = -1, used = 0;
  lines[0] = 0;
  contents(file, &buffer, &have, &length);
  size_t at = !line && search.length && length ? found(buffer, length, 0) : line ? 0 : length;
  for (int left = line - 1; left > 0 && at < length; at++) left -= buffer[at] == '\n';
  if (at < length) {
    int back = 0;
    for (from = at; from && (buffer[from - 1] != '\n' || back < before); from--) back += buffer[from - 1] == '\n';
    for (size_t i = 0; i < from; i++) number += buffer[i] == '\n';
    chosen = back;
  }
  for (int i = 0; i < count && from < length && used + 16 < room; i++, number++) {
    used += snprintf(lines + used, (size_t)(room - used), "%s%5d  ", i ? "\n" : "", number);
    for (; from < length && buffer[from] != '\n'; from++) {
      const int spaces = buffer[from] == '\t' ? 4 : 1;
      for (int k = 0; k < spaces && used + 2 < room; k++) lines[used++] = buffer[from] < 32 ? ' ' : (char)buffer[from];
    }
    from++;
  }
  lines[used < room ? used : room - 1] = 0;
  free(buffer);
  return chosen;
}

/* The watcher has names of its own: the city may be laid out again meanwhile. */
typedef struct { char *path; struct timespec changed; off_t size; double hot; int folder; } watched;
static watched *watch;
static char watch_root[PATH]; /* The thread's own: root_path is written anew as the city is laid out. */
static int watch_count, watch_room, *slots, slot_count;
static struct { char *path; uint32_t size; } *news;
static int news_count, news_room, news_read;
static uint32_t watch_files;
static float watch_round, watch_wait;
static pthread_mutex_t news_lock = PTHREAD_MUTEX_INITIALIZER;

static int *slot_of(const char *path) {
  uint32_t hash = 2166136261u;
  for (const char *at = path; *at; at++) hash = (hash ^ (uint8_t)*at) * 16777619u;
  int slot = (int)(hash & (uint32_t)(slot_count - 1));
  while (slots[slot] && strcmp(watch[slots[slot] - 1].path, path)) slot = (slot + 1) & (slot_count - 1);
  return &slots[slot];
}

static void tell_news(const char *path, off_t size) {
  pthread_mutex_lock(&news_lock);
  if (news_read == news_count) news_read = news_count = 0;
  news = grown(news, news_count, &news_room, sizeof *news);
  news[news_count].path = strdup(path + strlen(watch_root) + 1), news[news_count++].size = (uint32_t)size;
  pthread_mutex_unlock(&news_lock);
}

static void watch_folder(const char *path, int tells);
static void watch_one(const char *path, int tells) {
  struct stat status;
  if (lstat(path, &status) || !(S_ISDIR(status.st_mode) || S_ISREG(status.st_mode))) return;
  if ((watch_count + 1) * 2 > slot_count) {
    slot_count = slot_count ? slot_count * 2 : 4096;
    free(slots), slots = calloc((size_t)slot_count, sizeof *slots);
    for (int i = 0; i < watch_count; i++) *slot_of(watch[i].path) = i + 1;
  }
  int *slot = slot_of(path);
  if (*slot) return;
  watch = grown(watch, watch_count, &watch_room, sizeof *watch);
  watch[watch_count] = (watched){strdup(path), status.st_mtim, status.st_size, tells ? seconds() : 0, S_ISDIR(status.st_mode)};
  *slot = ++watch_count;
  if (S_ISDIR(status.st_mode)) watch_folder(path, tells);
  else if (tells) tell_news(path, status.st_size);
}

static void watch_folder(const char *path, int tells) {
  DIR *open = opendir(path);
  if (!open) return;
  for (struct dirent *entry; (entry = readdir(open));) {
    char next[PATH];
    if (entry->d_name[0] != '.' && snprintf(next, sizeof next, "%s/%s", path, entry->d_name) < PATH) watch_one(next, tells);
  }
  closedir(open);
}

static void ask_one(int i) {
  struct stat status;
  if (lstat(watch[i].path, &status)) return; /* It is gone; its house stays. */
  if (status.st_mtim.tv_sec == watch[i].changed.tv_sec && status.st_mtim.tv_nsec == watch[i].changed.tv_nsec && status.st_size == watch[i].size) return;
  watch[i].changed = status.st_mtim, watch[i].size = status.st_size, watch[i].hot = seconds();
  if (!watch[i].folder) tell_news(watch[i].path, status.st_size);
  else {
    char path[PATH];
    snprintf(path, sizeof path, "%s", watch[i].path);
    watch_folder(path, 1);
  }
}

static void *watcher(void *unused) {
  (void)unused;
  watch_one(watch_root, 0);
  for (;;) {
    const double began = seconds();
    const int count = watch_count;
    for (int i = 0; i < count; i++) ask_one(i);
    const double took = seconds() - began, rest = took * 6 > 0.1 ? took * 6 : 0.1;
    watch_files = (uint32_t)count, watch_round = (float)(took * 1e3), watch_wait = (float)(rest * 1e3);
    for (const double until = seconds() + rest; seconds() < until;) {
      usleep(100000);
      const double now = seconds();
      for (int i = 0; i < watch_count && rest > 0.2; i++)
        if (now - watch[i].hot < 10) ask_one(i);
    }
  }
  return NULL;
}

void tree_watch(void) {
  pthread_t thread;
  snprintf(watch_root, sizeof watch_root, "%s", root_path);
  if (!pthread_create(&thread, NULL, watcher, NULL)) pthread_detach(thread);
}

int tree_watched(char *path, int room, uint32_t *size) {
  pthread_mutex_lock(&news_lock);
  const int any = news_read < news_count;
  if (any) {
    snprintf(path, (size_t)room, "%s", news[news_read].path), *size = news[news_read].size;
    free(news[news_read++].path);
  }
  pthread_mutex_unlock(&news_lock);
  return any;
}

void tree_watch_costs(uint32_t *count, float *round, float *wait) { *count = watch_files, *round = watch_round, *wait = watch_wait; }
