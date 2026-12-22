/* The landing's side of cher (cherctl.h). A tile's window is the first window cher lists after the
 * tile asked for it (its ID above the highest listed then) whose title begins with the tile's
 * title. /tmp/landing/tabs holds the tiles that have a window open, in the order they asked,
 * "SINCE WORKSPACE TITLE NAME" a line (WORKSPACE the one made for it on a phone, 0 where windows
 * open framed): home writes it, and home and the bar find the windows from it alike. A handle is
 * the tile's place in that list, from 1. */
#include "cherctl.h"

#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

enum { MAX_TILES = 32 };

typedef struct {
  unsigned long since;
  int workspace;
  char title[48], name[96]; /* no name: a free place */
} tile_window;

/* home's: the tiles with a window open. */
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
  FILE *file = fopen("/tmp/cher/command", "w");
  if (file == NULL) return;
  fprintf(file, "%s\n", command);
  fclose(file);
  int pid = 0;
  FILE *pid_file = fopen("/tmp/cher/pid", "r");
  if (pid_file != NULL) {
    if (fscanf(pid_file, "%d", &pid) != 1) pid = 0;
    fclose(pid_file);
  }
  if (pid > 0) kill(pid, SIGUSR1);
}

/* Each tile's window, its place among the state's or -1: the tiles in the order they asked, each
 * the window of lowest ID above its SINCE whose title begins with its own that none before took. */
static void find_windows(const cher_state *state, const tile_window tiles[], int count, int window_of[]) {
  int taken[CHER_WINDOWS] = {0}, done[MAX_TILES] = {0};
  for (int round = 0; round < count; ++round) {
    int next = -1;
    for (int t = 0; t < count; ++t)
      if (!done[t] && (next < 0 || tiles[t].since < tiles[next].since)) next = t;
    const tile_window *tile = &tiles[next];
    done[next] = 1, window_of[next] = -1;
    for (int i = 0; i < state->window_count && tile->name[0]; ++i) {
      const cher_window *window = &state->windows[i];
      if (taken[i] || window->id <= tile->since || strncmp(window->title, tile->title, strlen(tile->title)) != 0) continue;
      if (window_of[next] < 0 || window->id < state->windows[window_of[next]].id) window_of[next] = i;
    }
    if (window_of[next] >= 0) taken[window_of[next]] = 1;
  }
}

void cher_names(const cher_state *state, const char *names[CHER_WINDOWS]) {
  static tile_window tiles[MAX_TILES];
  int count = 0, window_of[MAX_TILES];
  char line[256];
  FILE *file = fopen("/tmp/landing/tabs", "r");
  while (file != NULL && count < MAX_TILES && fgets(line, sizeof(line), file) != NULL) {
    tile_window *tile = &tiles[count];
    int name = 0;
    line[strcspn(line, "\n")] = 0;
    if (sscanf(line, "%lu %d %47s %n", &tile->since, &tile->workspace, tile->title, &name) == 3 && name > 0 && line[name]) {
      snprintf(tile->name, sizeof(tile->name), "%s", line + name);
      ++count;
    }
  }
  if (file != NULL) fclose(file);
  find_windows(state, tiles, count, window_of);
  for (int i = 0; i < CHER_WINDOWS; ++i) names[i] = NULL;
  for (int t = 0; t < count; ++t)
    if (window_of[t] >= 0) names[window_of[t]] = tiles[t].name;
}

static void write_tiles(void) {
  mkdir("/tmp/landing", 0755);
  FILE *file = fopen("/tmp/landing/tabs.new", "w");
  if (file == NULL) return;
  for (int t = 0; t < MAX_TILES; ++t)
    if (opened[t].name[0]) fprintf(file, "%lu %d %s %s\n", opened[t].since, opened[t].workspace, opened[t].title, opened[t].name);
  fclose(file);
  rename("/tmp/landing/tabs.new", "/tmp/landing/tabs");
}

int cher_window_open(const char *title, const char *name) {
  cher_state state;
  cher_read(&state);
  int slot = 0;
  while (slot < MAX_TILES - 1 && opened[slot].name[0]) ++slot;
  tile_window *tile = &opened[slot];
  tile->since = 0;
  for (int i = 0; i < state.window_count; ++i)
    if (state.windows[i].id > tile->since) tile->since = state.windows[i].id;
  snprintf(tile->title, sizeof(tile->title), "%.*s", (int)strcspn(title, " "), title);
  snprintf(tile->name, sizeof(tile->name), "%s", name);
  tile->workspace = 0;
  if (!state.framed) {
    /* A phone's: the lowest workspace above home's that neither a tile nor a window has, shown, the
     * window to open there whichever workspace is shown by then. */
    int number = 2;
    for (int taken = 1; taken; number += taken) {
      taken = 0;
      for (int t = 0; t < MAX_TILES; ++t) taken |= t != slot && opened[t].name[0] && opened[t].workspace == number;
      for (int i = 0; i < state.count; ++i) taken |= state.spaces[i] == number;
    }
    tile->workspace = number;
    char command[160];
    snprintf(command, sizeof(command), "place %s %d\nworkspace %d", tile->title, number, number);
    cher_tell(command);
  }
  write_tiles();
  return slot + 1;
}

void cher_window_show(int window) {
  if (window < 1 || window > MAX_TILES || !opened[window - 1].name[0]) return;
  cher_state state;
  int window_of[MAX_TILES];
  cher_read(&state);
  find_windows(&state, opened, MAX_TILES, window_of);
  const int at = window_of[window - 1], workspace = opened[window - 1].workspace;
  char command[48];
  if (at >= 0) snprintf(command, sizeof(command), "window %lu", state.windows[at].id);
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
  write_tiles();
  if (workspace > 0 && state.shown == workspace) cher_tell("workspace 1");
}
