/* A source tree as a city (tree.c): every file a block of a square grid, every folder a plate, and a search over the
 * files on every thread, which says of each file when it was read and how often the pattern was in it. */
#include <stdint.h>

typedef struct {
  uint32_t files, read, matches, matched; /* Files there are; read so far; matches; files with one. */
  uint32_t threads, running;
  uint64_t bytes;                         /* Read so far. */
  float seconds;                          /* Since the search began, or what it took. */
  uint32_t busy;                          /* Its milliseconds between frames, where the program gets no threads. */
} tree_progress;

typedef struct {
  int x, y, width, height, top; /* On the grid; its plate's height, in sixteenths. */
  const char *name;
} tree_folder;

/* Walks ROOT and lays it out on SIDE by SIDE cells (a power of two); the files there are, or -1. */
int tree_open(const char *root, int side);
/* Before tree_open: a file not there yet, that will have SIZE bytes; it has its ground, and no height. */
void tree_expect(const char *path, uint32_t size);
/* SIDE*SIDE words: the file's number plus one in the low 20 bits (0: a plate or street), the height above in sixteenths of
 * a cell. Then the halves of the heights alone, each the highest of its four, down to one. */
const uint32_t *tree_grid(void);
int tree_grid_words(void);
const char *tree_path(int file);
uint32_t tree_size(int file);
void tree_place(int file, int32_t *place); /* The middle of its roof: across, along, high, in cells. */
int tree_again(void); /* The root walked and laid out again, its files' states kept; the files there are. */
int tree_find(const char *path); /* The file at a path under the root, or -1. */
void tree_grow(int file, uint32_t size); /* Its height follows a new size; the grid's words change, their rows in tree_changed. */
void tree_put(int file, uint32_t when, uint32_t count); /* Its two words of tree_states as they were. */
void tree_forget(void); /* Every file's words 0. */
void tree_act(int file, float seconds, int wrote); /* A file read or written at SECONDS, in tree_states' words. */
int tree_changed(int *top, int *rows); /* The grid's rows that grew since the last call; 0 where none did. */
int tree_folders(tree_folder *folders, int most); /* The largest first. */
typedef struct { double seconds; int file, spare; } tree_touched;
int tree_lately(double seconds, tree_touched *touched, int most); /* The files changed in the last SECONDS and when (since 1970), the first first. */
int tree_clock(double epoch, const char *form, char *text, int room); /* strftime's, in the time zone here. */

/* Without anybody's record: a thread that asks every file under the root again and again whether it changed, resting at least six
 * times as long as a round took; those changed in the last ten seconds it asks each tenth of one. It finds what was written or
 * made, not what was read, nor by whom. */
void tree_watch(void);
int tree_watched(char *path, int room, uint32_t *size); /* The next that changed since; 0 none. */
void tree_watch_costs(uint32_t *files, float *round, float *wait); /* The last round's files and milliseconds, and the rest after it. */

/* Looks for TEXT in every file, on THREADS threads (0: as many as the machine has); a search that runs is dropped. */
void tree_search(const char *text, int threads);
/* Searches on for so long, where the program gets no threads; false once there is nothing left. */
int tree_search_on(float seconds);
/* Two words a file: the float seconds after the start at which it was read (0: not yet), and its matches. */
const uint32_t *tree_states(void);
void tree_look(tree_progress *progress);
/* Up to COUNT numbered lines of FILE, from BEFORE lines above LINE (0: the first with the pattern, else the top), newlines
 * between them; which of them has it, or -1. */
int tree_lines(int file, int line, int before, int count, char *lines, int room);
/* The first line of FILE with the pattern, its number returned; 0 without one. */
int tree_line(int file, char *line, int room);
