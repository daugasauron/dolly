/* The landing's side of cher (cherctl.c): what cher shows (/tmp/cher/state), a command to it as a
 * key would send (man cher), and a tile's window: where it opens, how it is shown again, and what
 * happens as its program ends. home asks; the bar (tabs.c) reads the same state and the names. */
#ifndef LANDING_CHERCTL_H
#define LANDING_CHERCTL_H

/* cher's state: the workspaces with windows, and the one shown. */
typedef struct {
  int spaces[32], count, shown;
} cher_state;
void cher_read(cher_state *state);
/* A command to cher, a line each where there are several. */
void cher_tell(const char *command);

/* A window about to open, of a program whose window's title begins with `title`, for the tile
 * `name`: a place is made for it and shown, and it opens there whatever is shown by then. The
 * window's handle, above 0. */
int cher_window_open(const char *title, const char *name);
/* The window shown again. */
void cher_window_show(int window);
/* Its program ended: home is shown if the window was what was shown. `window` 0: only home shown. */
void cher_window_closed(int window);
#endif
