/* tabs: the landing's bar, the window titled bar that cher keeps across the top of every workspace.
 * A tab for each workspace that has a window, its number and the name home gave it
 * (/tmp/landing/tabs, "N NAME" a line), the shown one lit; a press on a tab sends cher the command
 * its key sends (workspace N). The clock is at its right. Sized by the screen's scale, and taller
 * on a phone's narrow screen, for a fingertip. Usage: tabs */
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include "cherctl.h"
#include "ui.h"

enum { MAX_TABS = 32, NARROW = 700 };

static ui_frame frame = {.width = 640, .height = 30, .scale = 1000};
static cher_state cher;
static char names[MAX_TABS][48], drawn[2048];
static int tab_left[MAX_TABS], tab_right[MAX_TABS];

static int narrow(void) { return (int)frame.width * 1000 < NARROW * (int)frame.scale; }
static int bar_height(void) { return ui_px(&frame, narrow() ? 44 : 30); }

static void read_names(void) {
  char line[128];
  memset(names, 0, sizeof(names));
  snprintf(names[1], sizeof(names[1]), "Home");
  FILE *file = fopen("/tmp/landing/tabs", "r");
  if (file == NULL) return;
  while (fgets(line, sizeof(line), file) != NULL) {
    char *end;
    const long number = strtol(line, &end, 10);
    line[strcspn(line, "\n")] = 0;
    if (end != line && *end == ' ' && number > 0 && number < MAX_TABS) snprintf(names[number], sizeof(names[number]), "%s", end + 1);
  }
  fclose(file);
}

static void draw(void) {
  const int height = (int)frame.height, size = ui_px(&frame, 15), pad = ui_px(&frame, 12), top = (height - size) / 2 - ui_px(&frame, 1);
  ui_fill(&frame, 0, 0, (int)frame.width, height, UI_SUNKEN);
  char clock[64];
  const time_t now = time(NULL);
  strftime(clock, sizeof(clock), "%H:%M", localtime(&now));
  const int clock_left = (int)frame.width - pad - ui_text_width(size, clock);
  int x = 0;
  for (int i = 0; i < cher.count; ++i) {
    const int number = cher.spaces[i], lit = number == cher.shown;
    char label[64];
    snprintf(label, sizeof(label), number < MAX_TABS && names[number][0] ? "%d %s" : "%d", number, number < MAX_TABS ? names[number] : "");
    const int width = ui_text_width(size, label) + 2 * pad;
    if (x + width > clock_left - pad) break;
    tab_left[i] = x, tab_right[i] = x + width;
    ui_fill(&frame, x, 0, width, height, lit ? UI_ACCENT : UI_SUNKEN);
    ui_text(&frame, x + pad, top, size, label, lit ? UI_INK : UI_SOFT, 0);
    x += width;
  }
  for (int i = cher.count; i < MAX_TABS; ++i) tab_left[i] = tab_right[i] = -1;
  ui_text(&frame, clock_left, top, size, clock, UI_QUIET, 0);
  ui_show(&frame);
}

/* cher's state, the names and the minute, drawn when they changed. */
static void refresh(void) {
  char text[2048];
  cher_read(&cher);
  read_names();
  int length = snprintf(text, sizeof(text), "%u %u %d %ld", frame.width, frame.height, cher.shown, (long)(time(NULL) / 60));
  for (int i = 0; i < cher.count && length < (int)sizeof(text) - 64; ++i)
    length += snprintf(text + length, sizeof(text) - (size_t)length, " %d:%s", cher.spaces[i], cher.spaces[i] < MAX_TABS ? names[cher.spaces[i]] : "");
  if (strcmp(text, drawn) == 0) return;
  snprintf(drawn, sizeof(drawn), "%s", text);
  draw();
}

static void press(int x) {
  for (int i = 0; i < cher.count; ++i) {
    if (x < tab_left[i] || x >= tab_right[i]) continue;
    char command[32];
    snprintf(command, sizeof(command), "workspace %d", cher.spaces[i]);
    cher_tell(command);
  }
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
        if (records[i].a > 0) frame.scale = records[i].a;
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
