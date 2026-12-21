/* The landing's side of cher (cherctl.h). A tile's window is a workspace of its own: its handle is
 * the workspace's number, home's is 1, and the bar's tabs are named in /tmp/landing/tabs
 * ("N NAME" a line). */
#include "cherctl.h"

#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

enum { MAX_WINDOWS = 32 };
/* The names of the workspaces tiles hold, by number: empty, free. */
static char names[MAX_WINDOWS][96];

void cher_read(cher_state *state) {
  char line[256];
  state->count = 0, state->shown = 0;
  FILE *file = fopen("/tmp/cher/state", "r");
  if (file == NULL) return;
  while (fgets(line, sizeof(line), file) != NULL) {
    if (strncmp(line, "workspaces", 10) == 0) {
      char *at = line + 10, *end;
      for (long n; state->count < 32 && (n = strtol(at, &end, 10), end != at); at = end) state->spaces[state->count++] = (int)n;
    } else {
      sscanf(line, "shown %d", &state->shown);
    }
  }
  fclose(file);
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

static void write_names(void) {
  mkdir("/tmp/landing", 0755);
  FILE *file = fopen("/tmp/landing/tabs", "w");
  if (file == NULL) return;
  for (int number = 2; number < MAX_WINDOWS; ++number)
    if (names[number][0]) fprintf(file, "%d %s\n", number, names[number]);
  fclose(file);
}

int cher_window_open(const char *title, const char *name) {
  cher_state state;
  cher_read(&state);
  /* The lowest workspace above home's that neither a tile nor a window has. */
  int number = 2;
  for (;; ++number) {
    int taken = number < MAX_WINDOWS && names[number][0];
    for (int i = 0; i < state.count; ++i) taken |= state.spaces[i] == number;
    if (!taken) break;
  }
  if (number >= MAX_WINDOWS) number = MAX_WINDOWS - 1;
  snprintf(names[number], sizeof(names[number]), "%s", name);
  write_names();
  /* The workspace shown, and the window to open there whichever workspace is shown by then. */
  char command[160];
  snprintf(command, sizeof(command), "place %s %d\nworkspace %d", title, number, number);
  cher_tell(command);
  return number;
}

void cher_window_show(int window) {
  char command[32];
  snprintf(command, sizeof(command), "workspace %d", window);
  cher_tell(command);
}

void cher_window_closed(int window) {
  cher_state state;
  cher_read(&state);
  if (window > 0 && window < MAX_WINDOWS) names[window][0] = 0;
  write_names();
  if (window == 0 || state.shown == window) cher_tell("workspace 1");
}
