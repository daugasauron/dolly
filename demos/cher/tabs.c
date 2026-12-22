/* tabs: a bar for cher with a tab a window, the window titled bar that cher keeps across the top of
 * every workspace.
 * A tab for each window cher lists (/tmp/cher/state): home's, the desktop, first, then the others
 * as they opened, each named by who opened it (/tmp/cher/tabs) or else by its title; the focused one
 * lit, a minimized one quiet. A press on a tab sends cher the command that shows its window
 * (window ID; home's: desktop). While the focused window is the whole screen where windows open
 * framed, a window's square before the clock makes it a window again (fullscreen). The clock is at
 * the right. What a press does where is in /tmp/cher/bar for anyone, "X WIDTH COMMAND" a line.
 * The screen's scale in thousandths is in /tmp/cher/scale, for who sizes a program. Sized by it, and taller on a phone's narrow screen, for a fingertip. Usage: tabs */
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>

#include "cherctl.h"
#include "ui.h"

enum { NARROW = 700 };

typedef struct {
  int lit, quiet, still; /* still: a press on it does nothing */
  char label[64], command[48]; /* what a press on it tells cher */
} tab;

/* A part of the bar a press acts on. */
typedef struct {
  int x, width;
  char command[48];
} target;

static ui_frame frame = {.width = 640, .height = 30, .scale = 1000};
static tab tabs[CHER_WINDOWS];
static target targets[CHER_WINDOWS + 1];
static int tab_count, target_count, framing;
static char drawn[4096];

static int narrow(void) { return (int)frame.width * 1000 < NARROW * (int)frame.scale; }
static int bar_height(void) { return ui_px(&frame, narrow() ? 44 : 30); }

/* Whether the state's window a goes before b: a desktop first, then by ID, the order they opened. */
static int before(const cher_window *a, const cher_window *b) {
  const int a_desktop = cher_flag(a, "desktop"), b_desktop = cher_flag(b, "desktop");
  return a_desktop != b_desktop ? a_desktop : a->id < b->id;
}

static void read_tabs(void) {
  static cher_state state;
  const char *names[CHER_WINDOWS];
  int order[CHER_WINDOWS];
  cher_read(&state);
  cher_names(&state, names);
  framing = 0, tab_count = 0;
  for (int i = 0; i < state.window_count; ++i) {
    const cher_window *window = &state.windows[i];
    if (state.framed && cher_flag(window, "focused") && cher_flag(window, "full") && !cher_flag(window, "desktop")) framing = 1;
    int at = tab_count++;
    for (; at > 0 && before(window, &state.windows[order[at - 1]]); --at) order[at] = order[at - 1];
    order[at] = i;
  }
  for (int t = 0; t < tab_count; ++t) {
    const cher_window *window = &state.windows[order[t]];
    const int desktop = cher_flag(window, "desktop");
    tab *made = &tabs[t];
    made->lit = cher_flag(window, "focused");
    made->quiet = cher_flag(window, "minimized");
    made->still = made->lit && !made->quiet && !state.framed;
    snprintf(made->label, sizeof(made->label), "%s",
             desktop ? "Home" : names[order[t]] != NULL ? names[order[t]] : window->title[0] ? window->title : "window");
    if (made->still) made->command[0] = 0;
    else if (desktop) snprintf(made->command, sizeof(made->command), "desktop");
    else snprintf(made->command, sizeof(made->command), "window %lu", window->id);
  }
}

static void aim(int x, int width, const char *command) {
  target *made = &targets[target_count++];
  made->x = x, made->width = width;
  snprintf(made->command, sizeof(made->command), "%s", command);
}

static void draw(void) {
  const int height = (int)frame.height, size = ui_px(&frame, 15), pad = ui_px(&frame, 12), top = (height - size) / 2 - ui_px(&frame, 1);
  ui_fill(&frame, 0, 0, (int)frame.width, height, UI_SUNKEN);
  char clock[64];
  const time_t now = time(NULL);
  strftime(clock, sizeof(clock), "%H:%M", localtime(&now));
  int right = (int)frame.width - pad - ui_text_width(size, clock);
  ui_text(&frame, right, top, size, clock, UI_QUIET, 0);
  target_count = 0;
  if (framing) {
    const int side = ui_px(&frame, 12), line = ui_px(&frame, 1) > 0 ? ui_px(&frame, 1) : 1;
    right -= side + 2 * pad;
    ui_border(&frame, right + pad, (height - side) / 2, side, side, line, UI_SOFT);
    aim(right, side + 2 * pad, "fullscreen");
  }
  for (int i = 0, x = 0; i < tab_count; ++i) {
    const tab *shown = &tabs[i];
    const int width = ui_text_width(size, shown->label) + 2 * pad;
    if (x + width > right - pad) continue;
    ui_fill(&frame, x, 0, width, height, shown->lit ? UI_ACCENT : UI_SUNKEN);
    ui_text(&frame, x + pad, top, size, shown->label, shown->lit ? UI_INK : shown->quiet ? UI_QUIET : UI_SOFT, 0);
    aim(x, width, shown->command);
    x += width;
  }
  ui_show(&frame);
  FILE *file = fopen("/tmp/cher/bar.new", "w");
  if (file == NULL) return;
  for (int i = 0; i < target_count; ++i) fprintf(file, "%d %d %s\n", targets[i].x, targets[i].width, targets[i].command);
  fclose(file);
  rename("/tmp/cher/bar.new", "/tmp/cher/bar");
}

/* cher's state, the windows' names and the minute, drawn when they changed. */
static void refresh(void) {
  char text[sizeof(drawn)];
  read_tabs();
  int length = snprintf(text, sizeof(text), "%u %u %d %ld", frame.width, frame.height, framing, (long)(time(NULL) / 60));
  for (int i = 0; i < tab_count && length < (int)sizeof(text) - 128; ++i)
    length += snprintf(text + length, sizeof(text) - (size_t)length, " %s:%d%d:%s", tabs[i].command, tabs[i].lit, tabs[i].quiet, tabs[i].label);
  if (strcmp(text, drawn) == 0) return;
  snprintf(drawn, sizeof(drawn), "%s", text);
  draw();
}

static void write_scale(void) {
  FILE *file = fopen("/tmp/cher/scale", "w");
  if (file == NULL) return;
  fprintf(file, "%u\n", frame.scale);
  fclose(file);
}

/* A press where windows open full does not minimize the one shown, as cher's command would. */
static void press(int x) {
  for (int i = 0; i < target_count; ++i)
    if (x >= targets[i].x && x < targets[i].x + targets[i].width && targets[i].command[0]) cher_tell(targets[i].command);
}

int main(void) {
  if (tina_window_open(&frame.window, "bar", frame.width, frame.height) != 0) return perror("tabs: new window"), 1;
  if (ui_font_open() != 0) fputs("tabs: no font: the bar goes without text\n", stderr);
  ui_resize(&frame, frame.width, frame.height);
  for (;;) {
    refresh();
    struct pollfd ready = {.fd = frame.window.events, .events = POLLIN};
    if (poll(&ready, 1, 200) <= 0) continue;
    tina_record records[16];
    const int got = tina_window_read(&frame.window, records, 16);
    if (got < 0) break;
    for (int i = 0; i < got; ++i) {
      if (records[i].type == DOLLY_ARETHA_CLOSE) return 0;
      /* The width asked; its height its own, by the screen's scale. */
      if (records[i].type == DOLLY_ARETHA_RESIZE && records[i].x > 0) {
        if (records[i].a > 0) frame.scale = records[i].a, write_scale();
        const uint32_t width = (uint32_t)records[i].x;
        frame.width = width;
        if (frame.pixels == NULL || width != frame.window.width || (uint32_t)bar_height() != frame.height) ui_resize(&frame, width, (uint32_t)bar_height());
        drawn[0] = 0;
      }
      if (records[i].type == DOLLY_ARETHA_POINTER && records[i].action == DOLLY_ARETHA_PRESS) press(records[i].x);
    }
  }
  return 0;
}
