/* A program's side of cher (cherctl.h). A program's window is the first window cher lists after it
 * was asked for (its ID above the highest listed then) whose title begins with the program's title.
 * /tmp/cher/tabs holds a file for each program that has a window open, "SINCE WORKSPACE ID TITLE NAME"
 * (WORKSPACE the one made for it, 0 where it opened on the one shown; ID its window's once found,
 * 0 before: a window may change its title), named by the process that
 * opened it and the place in its own list, so that several may open programs: all find the windows
 * from them alike. A handle is that place, from 1. */
#include "cherctl.h"

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

enum { MAX_TILES = 32, MAX_NAMED = 64 };

typedef struct {
  unsigned long since, id;
  int workspace;
  char title[48], name[96]; /* no name: a free place */
  char file[32]; /* its file in /tmp/cher/tabs */
} tile_window;

/* This process's: the programs it opened, by handle. */
static tile_window opened[MAX_TILES];

void cher_read(cher_state *state) {
  char line[256];
  state->count = 0, state->shown = 0, state->framed = 0, state->window_count = 0;
  FILE *file = fopen("/tmp/cher/state", "r");
  if (file == NULL) return;
  while (fgets(line, sizeof(line), file) != NULL) {
    line[strcspn(line, "\n")] = 0;
    if (strncmp(line, "workspaces", 10) == 0) {
      char *at = line + 10, *end;
      for (long n; state->count < 32 && (n = strtol(at, &end, 10), end != at); at = end) state->spaces[state->count++] = (int)n;
    } else if (strncmp(line, "window ", 7) == 0 && state->window_count < CHER_WINDOWS) {
      cher_window *window = &state->windows[state->window_count];
      int title = 0;
      if (sscanf(line, "window %lu %d %63s %d %d %d %d %n", &window->id, &window->workspace, window->flags, &window->x, &window->y,
                 &window->width, &window->height, &title) == 7 && title > 0) {
        snprintf(window->title, sizeof(window->title), "%s", line + title);
        ++state->window_count;
      }
    } else if (strcmp(line, "windows framed") == 0) {
      state->framed = 1;
    } else {
      sscanf(line, "shown %d", &state->shown);
    }
  }
  fclose(file);
}

int cher_flag(const cher_window *window, const char *flag) {
  const size_t length = strlen(flag);
  for (const char *at = window->flags;;) {
    const size_t word = strcspn(at, ",");
    if (word == length && strncmp(at, flag, length) == 0) return 1;
    if (at[word] == 0) return 0;
    at += word + 1;
  }
}

void cher_tell(const char *command) {
  /* One program at a time: two that write at once would lose the first one's command. A turn left by
   * one that was killed is taken after a second. */
  int turn;
  for (int tries = 0; (turn = open("/tmp/cher/telling", O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0644)) < 0 && errno == EEXIST && tries < 100; ++tries) usleep(10000);
  if (turn >= 0) close(turn);
  /* The one before is taken first, a second at most: cher reads the file and removes it. */
  for (int tries = 0; tries < 100 && access("/tmp/cher/command", F_OK) == 0; ++tries) usleep(10000);
  char path[48];
  snprintf(path, sizeof(path), "/tmp/cher/command.%d", (int)getpid());
  FILE *file = fopen(path, "w");
  if (file == NULL) return (void)unlink("/tmp/cher/telling");
  fprintf(file, "%s\n", command);
  fclose(file);
  rename(path, "/tmp/cher/command");
  unlink("/tmp/cher/telling");
  int pid = 0;
  FILE *pid_file = fopen("/tmp/cher/pid", "r");
  if (pid_file != NULL) {
    if (fscanf(pid_file, "%d", &pid) != 1) pid = 0;
    fclose(pid_file);
  }
  if (pid > 0) kill(pid, SIGUSR1);
}

static void write_tile(const tile_window *tile);

/* Each tile's window, its place among the state's or -1: the one it had, else, the tiles in the order they asked, each
 * the window of lowest ID above its SINCE whose title begins with its own that none before took. */
static void find_windows(const cher_state *state, tile_window tiles[], int count, int window_of[]) {
  int taken[CHER_WINDOWS] = {0}, done[MAX_NAMED] = {0};
  for (int t = 0; t < count; ++t) {
    int listed = 0;
    for (int i = 0; i < state->window_count; ++i)
      if (tiles[t].id == state->windows[i].id) listed = taken[i] = 1;
    if (!listed) tiles[t].id = 0; /* gone, or not yet there: a program started again opens another */
  }
  for (int round = 0; round < count; ++round) {
    int next = -1;
    for (int t = 0; t < count; ++t)
      if (!done[t] && (next < 0 || tiles[t].since < tiles[next].since)) next = t;
    tile_window *tile = &tiles[next];
    done[next] = 1, window_of[next] = -1;
    for (int i = 0; i < state->window_count && tile->name[0]; ++i) {
      const cher_window *window = &state->windows[i];
      if (tile->id != 0) {
        if (window->id == tile->id) window_of[next] = i;
        continue;
      }
      if (taken[i] || window->id <= tile->since || strncmp(window->title, tile->title, strlen(tile->title)) != 0) continue;
      if (window_of[next] < 0 || window->id < state->windows[window_of[next]].id) window_of[next] = i;
    }
    if (window_of[next] < 0) continue;
    taken[window_of[next]] = 1;
    if (tile->id == 0) tile->id = state->windows[window_of[next]].id, write_tile(tile);
  }
}

/* Every program with a window open, whoever opened it: their count. */
static int read_named(tile_window tiles[MAX_NAMED]) {
  int count = 0;
  char path[320], line[256];
  DIR *directory = opendir("/tmp/cher/tabs");
  if (directory == NULL) return 0;
  for (struct dirent *entry; count < MAX_NAMED && (entry = readdir(directory)) != NULL;) {
    tile_window *tile = &tiles[count];
    int name = 0;
    if (entry->d_name[0] == '.' || strlen(entry->d_name) >= sizeof(tile->file)) continue;
    snprintf(path, sizeof(path), "/tmp/cher/tabs/%s", entry->d_name);
    FILE *file = fopen(path, "r");
    if (file == NULL) continue;
    const int read = fgets(line, sizeof(line), file) != NULL;
    fclose(file);
    if (!read) continue;
    line[strcspn(line, "\n")] = 0;
    if (sscanf(line, "%lu %d %lu %47s %n", &tile->since, &tile->workspace, &tile->id, tile->title, &name) != 4 || name == 0 || line[name] == 0) continue;
    snprintf(tile->name, sizeof(tile->name), "%s", line + name);
    snprintf(tile->file, sizeof(tile->file), "%s", entry->d_name);
    ++count;
  }
  closedir(directory);
  return count;
}

void cher_names(const cher_state *state, const char *names[CHER_WINDOWS]) {
  static tile_window tiles[MAX_NAMED];
  int window_of[MAX_NAMED];
  const int count = read_named(tiles);
  find_windows(state, tiles, count, window_of);
  for (int i = 0; i < CHER_WINDOWS; ++i) names[i] = NULL;
  for (int t = 0; t < count; ++t)
    if (window_of[t] >= 0) names[window_of[t]] = tiles[t].name;
}

void cher_names_clear(void) {
  static tile_window tiles[MAX_NAMED];
  char path[64];
  const int count = read_named(tiles);
  for (int t = 0; t < count; ++t) {
    snprintf(path, sizeof(path), "/tmp/cher/tabs/%s", tiles[t].file);
    unlink(path);
  }
}

/* A program's file written; removed where its place is free. */
static void write_tile(const tile_window *tile) {
  char path[64], made[96];
  snprintf(path, sizeof(path), "/tmp/cher/tabs/%s", tile->file);
  if (tile->name[0] == 0) {
    unlink(path);
    return;
  }
  mkdir("/tmp/cher", 0755);
  mkdir("/tmp/cher/tabs", 0755);
  if (tile->id != 0 && access(path, F_OK) != 0) return; /* closed meanwhile */
  snprintf(made, sizeof(made), "/tmp/cher/tabs/.%s.%d", tile->file, (int)getpid());
  FILE *file = fopen(made, "w");
  if (file == NULL) return;
  fprintf(file, "%lu %d %lu %s %s\n", tile->since, tile->workspace, tile->id, tile->title, tile->name);
  fclose(file);
  rename(made, path);
}

int cher_window_open(const char *title, const char *name, int workspace) {
  static tile_window tiles[MAX_NAMED];
  cher_state state;
  cher_read(&state);
  int slot = 0;
  while (slot < MAX_TILES - 1 && opened[slot].name[0]) ++slot;
  tile_window *tile = &opened[slot];
  tile->since = tile->id = 0;
  /* An X server's window begins as the program's name (/usr/share/cher/run x). */
  setenv("CHER_NAME", name, 1);
  if (strcmp(title, "X") == 0) title = name;
  for (int i = 0; i < state.window_count; ++i)
    if (state.windows[i].id > tile->since) tile->since = state.windows[i].id;
  snprintf(tile->title, sizeof(tile->title), "%.*s", (int)strcspn(title, " "), title);
  snprintf(tile->name, sizeof(tile->name), "%s", name);
  snprintf(tile->file, sizeof(tile->file), "%d-%d", (int)getpid(), slot);
  tile->workspace = 0;
  char command[160];
  if (workspace > 0) {
    snprintf(command, sizeof(command), "place %s %d", tile->title, workspace);
    cher_tell(command);
  } else if (!state.framed) {
    /* The lowest workspace above the first that neither a program nor a window has, shown, the
     * window to open there whichever workspace is shown by then. */
    const int count = read_named(tiles);
    int number = 2;
    for (int taken = 1; taken; number += taken) {
      taken = 0;
      for (int t = 0; t < count; ++t) taken |= tiles[t].workspace == number;
      for (int i = 0; i < state.count; ++i) taken |= state.spaces[i] == number;
    }
    tile->workspace = number;
    snprintf(command, sizeof(command), "place %s %d\nworkspace %d", tile->title, number, number);
    cher_tell(command);
  }
  write_tile(tile);
  return slot + 1;
}

unsigned long cher_window_id(int window, const cher_state *state) {
  static tile_window tiles[MAX_NAMED];
  int window_of[MAX_NAMED];
  if (window < 1 || window > MAX_TILES || !opened[window - 1].name[0]) return 0;
  const int count = read_named(tiles);
  find_windows(state, tiles, count, window_of);
  for (int t = 0; t < count; ++t)
    if (strcmp(tiles[t].file, opened[window - 1].file) == 0) return window_of[t] >= 0 ? state->windows[window_of[t]].id : 0;
  return 0;
}

void cher_window_show(int window) {
  if (window < 1 || window > MAX_TILES || !opened[window - 1].name[0]) return;
  cher_state state;
  cher_read(&state);
  const unsigned long id = cher_window_id(window, &state);
  const int workspace = opened[window - 1].workspace;
  char command[48];
  if (id > 0) snprintf(command, sizeof(command), "window %lu", id);
  else if (workspace > 0) snprintf(command, sizeof(command), "workspace %d", workspace);
  else return;
  cher_tell(command);
}

void cher_window_closed(int window) {
  if (window < 1 || window > MAX_TILES) {
    cher_tell("desktop");
    return;
  }
  cher_state state;
  cher_read(&state);
  const int workspace = opened[window - 1].workspace;
  opened[window - 1].name[0] = 0;
  write_tile(&opened[window - 1]);
  if (workspace > 0 && state.shown == workspace) cher_tell("workspace 1");
}
