/* The landing's side of cher (cherctl.c): what cher shows (/tmp/cher/state), a command to it as a
 * key would send (man cher), and a tile's window: where it opens, how it is shown again, and what
 * happens as its program ends. home asks; the bar (tabs.c) reads the same state and the tiles'
 * names. */
#ifndef LANDING_CHERCTL_H
#define LANDING_CHERCTL_H

enum { CHER_WINDOWS = 64 };

/* A window as cher's state lists it: its ID, its workspace, its flags (focused, minimized,
 * maximized, full and desktop, those it is, joined by commas), its frame on the screen and its
 * title. */
typedef struct {
  unsigned long id;
  int workspace, x, y, width, height;
  char flags[64], title[96];
} cher_window;

/* cher's state: the workspaces with windows and the one shown; whether a window that asks for the
 * screen opens framed (a wide screen) or full (a phone's); the windows, bottom to top. */
typedef struct {
  int spaces[32], count, shown, framed, window_count;
  cher_window windows[CHER_WINDOWS];
} cher_state;
void cher_read(cher_state *state);
/* Whether the window's flags hold the flag. */
int cher_flag(const cher_window *window, const char *flag);
/* A command to cher, a line each where there are several. */
void cher_tell(const char *command);
/* The name of the tile each window of the state is (/tmp/landing/tabs), NULL for none. */
void cher_names(const cher_state *state, const char *names[CHER_WINDOWS]);

/* A window about to open, of a program whose window's title begins with `title`, for the tile
 * `name`: framed over home where windows open framed, else on a workspace of its own, shown at
 * once, whatever is shown by the time it opens. The window's handle, above 0. */
int cher_window_open(const char *title, const char *name);
/* The window shown again: raised and focused, on its workspace. */
void cher_window_show(int window);
/* Its program ended: on a phone, home is shown if the window's workspace was. `window` 0: home
 * alone shown. */
void cher_window_closed(int window);
#endif
