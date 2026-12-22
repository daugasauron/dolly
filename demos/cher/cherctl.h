/* A program's side of cher (cherctl.c): what cher shows (/tmp/cher/state), a command to it as a key
 * would send (man cher), and the window of a program it starts: where it opens, how it is shown
 * again, and what happens as its program ends. The landing's home and the cherctl command
 * (cherctl-main.c) open programs with it; the bar (tabs.c) reads the same state and names. */
#ifndef CHER_CHERCTL_H
#define CHER_CHERCTL_H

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
/* The name of the program each window of the state is (/tmp/cher/tabs), NULL for none. */
void cher_names(const cher_state *state, const char *names[CHER_WINDOWS]);
/* No program has a window open: a session begins, whose files may be a saved one's. */
void cher_names_clear(void);

/* A window about to open, of a program whose window's title begins with `title`, named `name`: on
 * WORKSPACE where that is above 0; else over what is shown where windows open framed, or on a
 * workspace of its own, shown at once, whatever is shown by the time it opens. The window's handle,
 * above 0. TITLE "X" is an X server's, whose window begins as NAME: CHER_NAME is set to it for what is
 * started next. */
int cher_window_open(const char *title, const char *name, int workspace);
/* The window's ID once cher lists it, else 0. */
unsigned long cher_window_id(int window, const cher_state *state);
/* The window shown again: raised and focused, on its workspace. */
void cher_window_show(int window);
/* Its program ended: where it had a workspace of its own and that is shown, the first one is.
 * `window` 0: the desktop alone shown. */
void cher_window_closed(int window);
#endif
