/* home: the landing's first window, the whole screen under the bar. A tile for each thing a
 * visitor may open, in the groups of amy's categories (/usr/share/amy-categories/categories, the
 * X desktop's list, after the landing's own first ones, /usr/share/landing/first), each with its
 * icon (the landing's own, else amy's); how a tile runs on cher is cher-apps's to say (/usr/share/cher/apps). A tap, a click
 * or Enter opens the tile: packages the session lacks are fetched first (amy install, which has
 * nena enable the host modules they need), showing how much has come; then its command runs, a
 * window of cher's (cherctl.h), which the bar's tab and the tile lead back to, or a program
 * that takes the page until it quits. Below, the page's links (href), each offered by the page
 * itself, the whole workspaces among them (/usr/share/landing/workspaces) as large tiles near the
 * top, and what the system holds right now (/proc/memory). A tile's program writes its output to
 * /tmp/landing/log/PACKAGE; one that fails (amy's install, or the program ending with an error)
 * says why on its tile, in the last line written. Its tiles are in /tmp/landing/home for anyone, a
 * line each: its state (ready, fetching, open, failed, absent), where it is in the window (X Y
 * WIDTH HEIGHT) and its name, then a tab and why it failed where it did. Usage: home */
#include <ctype.h>
#include <errno.h>
#include <limits.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

#include <time.h>

#include "cherctl.h"
#include "scroll.h"
#include "ui.h"

extern char **environ;

enum { MAX_TILES = 96, MAX_GROUPS = 16, NARROW = 700, LINE = 512 };
enum { READY, FETCHING, OPEN, FAILED, ABSENT };

typedef struct {
  char package[48], name[96], install[160], command[256], link[40], note[160];
  char about[32]; /* what it is, in a word or two */
  char title[48]; /* its command opens a window of cher's, whose title begins so; none: it takes the page */
  char sentence[160]; /* a workspace's: what it is; none: a tile as any other */
  int megabytes, group;
  int state, window; /* its window's handle (cherctl.h), 0 for none */
  pid_t pid;
  double came, size; /* megabytes of the package being fetched */
  int x, y, width, height; /* where it is in the page */
  ui_icon icon;
  int icon_read, hidden; /* hidden: it has not what was typed */
} tile;

static ui_frame frame = {.width = 800, .height = 600, .scale = 1000};
static tile tiles[MAX_TILES];
static char groups[MAX_GROUPS][48];
static int group_y[MAX_GROUPS];
static int tile_count, group_count, selected, hovered = -1, facts_top, hint_top, icons_read;
static int keys_seen; /* a key came: the hints name keys */
static int sized; /* the screen's size is known, or was waited for: frames are drawn */
static char facts[160];
static char wanted[32]; /* what was typed: only the tiles that have it are shown */
static scroller scroll; /* the page's scroll by a held pointer (scroll.h) */
/* The page's top asked for and not yet shown (NO_SCROLL: none; a pull past the top is below 0): one
 * scroll is shown a frame of cher's, the moves that come meanwhile added up; and whether cher still
 * owes FRAME for the last one. */
enum { NO_SCROLL = INT_MIN };
static int scroll_want = NO_SCROLL, frame_owed;
static long long owed_since, facts_at;
/* The one fetch at a time: amy's pid and its output. */
static pid_t fetch_pid;
static int fetch_status = -1; /* amy's, once reaped */
static int fetch_fd = -1, fetching = -1, links_fd = -1;
static char fetch_text[LINE], links_text[4096], fetch_error[160];
static size_t fetch_length, links_length, fetch_scanned;

static int narrow(void) { return (int)frame.width * 1000 < NARROW * (int)frame.scale; }
static int px(int css) { return ui_px(&frame, css); }
/* On a wide screen a tile is a row of its group's list, and the lists stand in columns, so that
 * everything there is fits one screen; on a phone it is a box a finger finds. */
static int row(const tile *app) { return !narrow() && !app->sentence[0]; }

/* A field of a `|` separated line, copied without the blanks around it; the rest of the line. */
static char *field(char *at, char *into, size_t room) {
  while (*at == ' ') ++at;
  size_t length = strcspn(at, "|\n");
  char *rest = at[length] == '|' ? at + length + 1 : at + length;
  while (length > 0 && at[length - 1] == ' ') --length;
  snprintf(into, room, "%.*s", (int)length, at);
  return rest;
}

static tile *tile_of(const char *package) {
  for (int i = 0; i < tile_count; ++i)
    if (strcmp(tiles[i].package, package) == 0) return &tiles[i];
  return NULL;
}

/* A list as amy's categories are: a group's name on a line, then its tiles, "PACKAGE | NAME" each
 * (what follows the name there is the X desktop's way to open it, not cher's). */
static void read_list(const char *path) {
  char line[LINE];
  FILE *file = fopen(path, "r");
  if (file == NULL) return;
  while (fgets(line, sizeof(line), file) != NULL) {
    if (line[0] == '\n' || line[0] == '#') continue;
    if (strchr(line, '|') == NULL) {
      if (group_count < MAX_GROUPS) field(line, groups[group_count++], sizeof(groups[0]));
      continue;
    }
    if (tile_count == MAX_TILES - 16 || group_count == 0) continue;
    tile *made = &tiles[tile_count];
    char *at = field(line, made->package, sizeof(made->package));
    field(at, made->name, sizeof(made->name));
    if (tile_of(made->package) != NULL) continue; /* Listed twice: once is enough. */
    made->group = group_count - 1, made->state = ABSENT;
    ++tile_count;
  }
  fclose(file);
}

/* The images that are whole workspaces of their own, "LINK | NAME | WHAT IT IS" each after their
 * group's name: each opens by the page's link of that name (href), where the page has one. */
static void read_workspaces(void) {
  char line[LINE];
  FILE *file = fopen("/usr/share/landing/workspaces", "r");
  if (file == NULL) return perror("home: /usr/share/landing/workspaces");
  if (fgets(line, sizeof(line), file) != NULL && group_count < MAX_GROUPS) field(line, groups[group_count++], sizeof(groups[0]));
  while (fgets(line, sizeof(line), file) != NULL && tile_count < MAX_TILES - 16) {
    tile *made = &tiles[tile_count++];
    char *at = field(line, made->link, sizeof(made->link));
    field(field(at, made->name, sizeof(made->name)), made->sentence, sizeof(made->sentence));
    snprintf(made->package, sizeof(made->package), "%s", made->link);
    made->group = group_count - 1;
  }
  fclose(file);
}

/* How each runs on cher: PACKAGE|INSTALL|MEGABYTES|window TITLE or page|COMMAND, INSTALL the
 * packages amy installs first (- for none). A tile the file does not name stays absent. */
static void read_apps(void) {
  char line[LINE], package[48], number[16], kind[64];
  FILE *file = fopen("/usr/share/cher/apps", "r");
  if (file == NULL) return perror("home: /usr/share/cher/apps");
  while (fgets(line, sizeof(line), file) != NULL) {
    if (line[0] == '#' || line[0] == '\n') continue;
    char *at = field(line, package, sizeof(package));
    tile *app = tile_of(package);
    if (app == NULL) continue;
    at = field(at, app->install, sizeof(app->install));
    at = field(at, number, sizeof(number));
    at = field(at, kind, sizeof(kind));
    field(at, app->command, sizeof(app->command));
    app->megabytes = atoi(number);
    if (strncmp(kind, "window ", 7) == 0) snprintf(app->title, sizeof(app->title), "%s", kind + 7);
    app->state = READY;
  }
  fclose(file);
}

/* What each is, for who does not know its name: "PACKAGE | A FEW WORDS" a line. */
static void read_about(void) {
  char line[LINE], package[48];
  FILE *file = fopen("/usr/share/landing/about", "r");
  if (file == NULL) return perror("home: /usr/share/landing/about");
  while (fgets(line, sizeof(line), file) != NULL) {
    char *at = field(line, package, sizeof(package));
    tile *app = tile_of(package);
    if (app != NULL) field(at, app->about, sizeof(app->about));
  }
  fclose(file);
}

/* Whether the session has every package the tile installs. */
static int installed(const tile *app) {
  char path[256];
  for (const char *at = app->install; *at && strcmp(app->install, "-") != 0;) {
    const size_t length = strcspn(at, " ");
    snprintf(path, sizeof(path), "/etc/dolly/files/%.*s", (int)length, at);
    if (access(path, F_OK) != 0) return 0;
    at += length;
    while (*at == ' ') ++at;
  }
  return 1;
}

/* A program with its output on a pipe, whose read end is returned in *OUTPUT, or in the file LOG
 * (or neither). */
static pid_t start(char *const argv[], int *output, const char *log) {
  posix_spawn_file_actions_t actions;
  posix_spawn_file_actions_init(&actions);
  int ends[2] = {-1, -1};
  if (log != NULL) {
    posix_spawn_file_actions_addopen(&actions, 1, log, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    posix_spawn_file_actions_adddup2(&actions, 1, 2);
  }
  if (output != NULL) {
    if (pipe(ends) != 0) return -1;
    fcntl(ends[0], F_SETFD, FD_CLOEXEC);
    fcntl(ends[0], F_SETFL, O_NONBLOCK);
    posix_spawn_file_actions_adddup2(&actions, ends[1], 1);
    posix_spawn_file_actions_adddup2(&actions, ends[1], 2);
    posix_spawn_file_actions_addclose(&actions, ends[1]);
  }
  pid_t pid;
  const int failed = posix_spawn(&pid, argv[0], &actions, NULL, argv, environ);
  posix_spawn_file_actions_destroy(&actions);
  if (output != NULL) {
    close(ends[1]);
    if (failed) close(ends[0]);
    else *output = ends[0];
  }
  return failed ? -1 : pid;
}

/* ---- The page: laid out for the window's width, then drawn; a scroll shows other rows of it. ---- */

/* TEXT in lines of at most `width`, from (x, y); the y after the last. With `draw` 0, only measured. */
static int paragraph(int x, int y, int width, int size, const char *text, uint32_t colour, int draw) {
  char line[LINE] = "";
  const int advance = size + size / 2;
  for (const char *at = text; *at;) {
    const size_t word = strcspn(at, " ");
    char tried[LINE];
    snprintf(tried, sizeof(tried), "%s%s%.*s", line, line[0] ? " " : "", (int)word, at);
    if (line[0] && ui_text_width(size, tried) > width) {
      if (draw) ui_text(&frame, x, y, size, line, colour, 0);
      y += advance;
      snprintf(line, sizeof(line), "%.*s", (int)word, at);
    } else {
      snprintf(line, sizeof(line), "%s", tried);
    }
    at += word;
    while (*at == ' ') ++at;
  }
  if (line[0]) {
    if (draw) ui_text(&frame, x, y, size, line, colour, 0);
    y += advance;
  }
  return y;
}

static void status_of(const tile *app, char *text, size_t room, uint32_t *colour) {
  *colour = UI_QUIET;
  if (app->state == FETCHING && app->size > 0) snprintf(text, room, "%.1f of %.1f MB", app->came, app->size);
  else if (app->state == FETCHING) snprintf(text, room, "%s", app->note[0] ? app->note : "fetching");
  else if (app->state == OPEN) snprintf(text, room, "open"), *colour = UI_ACCENT;
  else if (app->state == FAILED) snprintf(text, room, "%s", app->note), *colour = UI_ALERT;
  else if (app->state == ABSENT) snprintf(text, room, "not on cher yet");
  else if (app->link[0]) snprintf(text, room, "a new tab ↗");
  else if (installed(app)) snprintf(text, room, "%s", app->about);
  else snprintf(text, room, "%s, %d MB", app->about, app->megabytes);
}

/* A tile's icon, square. */
static int icon_size(const tile *app) { return px(app->sentence[0] ? (narrow() ? 64 : 56) : row(app) ? 22 : 36); }

/* A row: its icon, its name, and at its right end what it is or is doing. */
static void draw_row(const tile *app, int lit) {
  const int x = app->x, y = app->y, right = x + app->width - px(6), icon = icon_size(app);
  ui_fill(&frame, x, y, app->width, app->height, lit ? UI_RAISED : UI_BACKGROUND);
  char status[160];
  uint32_t colour;
  status_of(app, status, sizeof(status), &colour);
  if (app->link[0]) snprintf(status, sizeof(status), "↗");
  if (app->icon.pixels != NULL) ui_icon_draw(&frame, x + px(6), y + (app->height - icon) / 2, &app->icon);
  const int left = app->link[0] ? x + px(6) : x + px(6) + icon + px(8);
  const int after = ui_text(&frame, left, y + px(4), px(15), app->name, app->state == ABSENT ? UI_QUIET : UI_ACCENT, right - left);
  /* A long one (why it failed) begins after the name, cut at the row's end. */
  const int room = right - after - px(8), width = ui_text_width(px(12), status);
  if (room > 0) ui_text(&frame, width < room ? right - width : after + px(8), y + px(6), px(12), status, colour, width < room ? 0 : room);
  if (app->state == FETCHING && app->size > 0)
    ui_fill(&frame, x, y + app->height - px(2), (int)(app->width * (app->came / app->size)), px(2), UI_ACCENT);
}

static void draw_tile(int index) {
  const tile *app = &tiles[index];
  if (app->hidden) return;
  const int x = app->x, y = app->y, width = app->width, height = app->height, pad = px(10);
  const int lit = index == selected || index == hovered;
  if (row(app)) {
    draw_row(app, lit);
    if (index == selected) ui_border(&frame, x, y, width, height, px(1) > 0 ? px(1) : 1, UI_ACCENT);
    return;
  }
  ui_fill(&frame, x, y, width, height, lit ? UI_RAISED : UI_BACKGROUND);
  ui_border(&frame, x, y, width, height, px(1) > 0 ? px(1) : 1, index == selected ? UI_ACCENT : UI_QUIET);
  char status[160];
  uint32_t colour;
  status_of(app, status, sizeof(status), &colour);
  /* A link's text is the page's, as long as the page made it: in lines. */
  if (app->link[0] && !app->sentence[0]) {
    paragraph(x + pad, y + pad, width - 2 * pad, px(14), app->name, UI_ACCENT, 1);
    ui_text(&frame, x + pad, y + height - pad - px(14), px(12), status, colour, width - 2 * pad);
    return;
  }
  const int icon = icon_size(app), left = x + pad + icon + pad;
  if (app->icon.pixels != NULL) {
    ui_icon_draw(&frame, x + pad, y + (height - icon) / 2, &app->icon);
  } else {
    /* Until its icon is read, and where it has none: its first letter. */
    char letter[2] = {(char)toupper((unsigned char)app->name[0]), 0};
    ui_border(&frame, x + pad, y + (height - icon) / 2, icon, icon, px(1) > 0 ? px(1) : 1, UI_QUIET);
    ui_text(&frame, x + pad + (icon - ui_text_width(px(20), letter)) / 2, y + (height - icon) / 2 + px(6), px(20), letter, UI_SOFT, 0);
  }
  ui_text(&frame, left, y + pad, px(16), app->name, app->state == ABSENT ? UI_QUIET : UI_ACCENT, x + width - pad - left);
  if (app->sentence[0]) {
    ui_text(&frame, x + width - pad - ui_text_width(px(16), "↗"), y + pad, px(16), "↗", UI_QUIET, 0);
    paragraph(left, y + pad + px(24), x + width - pad - left, px(13), app->sentence, UI_SOFT, 1);
    return;
  }
  /* What it is, and its size: on a small phone, where both do not fit, the size alone. */
  const char *size_alone = strrchr(status, ','), *said = status;
  if (app->state == READY && size_alone != NULL && ui_text_width(px(12), status) > x + width - pad - left) said = size_alone + 2;
  ui_text(&frame, left, y + pad + px(24), px(12), said, colour, x + width - pad - left);
  if (app->state == FETCHING && app->size > 0) {
    const int bar = px(3), full = width - 2 * pad;
    ui_fill(&frame, x + pad, y + height - bar - px(3), full, bar, UI_SUNKEN);
    ui_fill(&frame, x + pad, y + height - bar - px(3), (int)(full * (app->came / app->size)), bar, UI_ACCENT);
  }
}

/* What the system holds now (/proc/memory): its programs, its files, the kernel's memory. */
static int read_facts(void) {
  char line[128], text[160];
  unsigned long long files = 0, kernel = 0, programs = 0, value;
  FILE *file = fopen("/proc/memory", "r");
  if (file == NULL) return 0;
  while (fgets(line, sizeof(line), file) != NULL) {
    if (sscanf(line, "files %llu", &value) == 1) files = value;
    else if (sscanf(line, "kernel %llu", &value) == 1) kernel = value;
    else if (line[0] >= '0' && line[0] <= '9') ++programs;
  }
  fclose(file);
  snprintf(text, sizeof(text), "Running in this tab now: %llu programs, %.0f MB of files, %.0f MB of kernel memory.",
           programs, files / 1e6, kernel / 1e6);
  if (strcmp(text, facts) == 0) return 0;
  snprintf(facts, sizeof(facts), "%s", text);
  return 1;
}

static const char *lead = "A small computer, running in this page. Nothing is installed on your device and no server runs "
                          "it: the page's files are the whole system.";
static const char *pick(void) {
  static char typed[LINE];
  if (!wanted[0]) return keys_seen ? "Type to find something, Enter opens it. It is fetched once, in the size it says." : "Pick something, or type its name. It is fetched once, in the size it says, then starts.";
  snprintf(typed, sizeof(typed), "> %s%s", wanted, tiles[selected].hidden ? "  (nothing has it; Escape shows everything)" : "");
  return typed;
}
static const char *hint(void) {
  return keys_seen ? "Keys: arrows and Enter; letters find, Backspace and Escape take them back. ` then a key reaches the windows: ` shows which."
                   : "Tap or click a tile. The bar at the top leads to what is open.";
}

static void draw_facts(void) {
  const int margin = px(narrow() ? 14 : 28), width = (int)frame.width - 2 * margin;
  ui_fill(&frame, 0, facts_top, (int)frame.width, hint_top - facts_top, UI_BACKGROUND);
  paragraph(margin, facts_top, width, px(13), facts, UI_QUIET, 1);
}

static int group_x[MAX_GROUPS];

/* The name and what this is: on a wide screen beside each other. The y after them. */
static int top(int draw) {
  const int margin = px(narrow() ? 14 : 28), left = narrow() ? margin : margin + px(100), width = (int)frame.width - margin - left;
  const int text_width = width < px(760) ? width : px(760);
  if (draw) ui_text(&frame, margin, margin, px(34), "DOLLY", UI_ACCENT, 0);
  int y = paragraph(left, narrow() ? margin + px(48) : margin, text_width, px(16), lead, UI_TEXT, draw);
  y = paragraph(left, y + px(4), text_width, px(16), pick(), wanted[0] ? UI_ACCENT : UI_SOFT, draw);
  return y;
}

/* The group's tiles in `columns` from (x, y), each `height` tall: the y after them. */
static int place(int group, int x, int y, int width, int columns, int height, int gap) {
  const int tile_width = (width - gap * (columns - 1)) / columns;
  int at = 0;
  for (int i = 0; i < tile_count; ++i) {
    if (tiles[i].group != group || tiles[i].hidden) continue;
    tiles[i].x = x + at % columns * (tile_width + gap), tiles[i].y = y + at / columns * (height + gap);
    tiles[i].width = tile_width, tiles[i].height = height;
    ++at;
  }
  return y + (at + columns - 1) / columns * (height + gap);
}

/* The height of a workspace's tile WIDTH wide, whose sentence takes the lines it takes (draw_tile), and
 * the icon's at least. */
static int sentence_height(const tile *app, int width) {
  const int pad = px(10), left = 2 * pad + icon_size(app), text = paragraph(left, pad + px(24), width - pad - left, px(13), app->sentence, 0, 0);
  return (text > pad + icon_size(app) ? text : pad + icon_size(app)) + pad;
}

/* Where everything is, for the window's width: the page's height. */
static int layout(void) {
  const int margin = px(narrow() ? 14 : 28), gap = px(narrow() ? 8 : 12), width = (int)frame.width - 2 * margin;
  int y = top(0) + px(6);
  /* The lists' columns, each group under the shortest so far. */
  int columns = (width + px(24)) / px(270 + 24), bottom[4];
  if (columns > 4) columns = 4;
  if (columns < 1) columns = 1;
  const int column_width = (width - px(24) * (columns - 1)) / columns;
  int lists = 0; /* the lists have begun: their columns' tops are set */
  for (int group = 0; group < group_count; ++group) {
    const tile *first = NULL;
    for (int i = tile_count - 1; i >= 0; --i)
      if (tiles[i].group == group && !tiles[i].hidden) first = &tiles[i];
    group_y[group] = -1;
    if (first == NULL) continue;
    if (row(first)) {
      if (!lists)
        for (int i = 0; i < columns; ++i) bottom[i] = y;
      lists = 1;
      int shortest = 0;
      for (int i = 1; i < columns; ++i)
        if (bottom[i] < bottom[shortest]) shortest = i;
      group_x[group] = margin + shortest * (column_width + px(24)), group_y[group] = bottom[shortest] + px(12);
      bottom[shortest] = place(group, group_x[group], bottom[shortest] + px(32), column_width, 1, px(26), 0);
      for (int i = 0; i < columns; ++i)
        if (bottom[i] > y) y = bottom[i];
      continue;
    }
    group_x[group] = margin, group_y[group] = y + px(12);
    const int large = first->sentence[0] != 0, across = narrow() && large ? 1 : 2;
    int height = px(first->link[0] ? 76 : 60);
    for (int i = 0; large && i < tile_count; ++i) {
      const int needs = tiles[i].group == group && !tiles[i].hidden ? sentence_height(&tiles[i], (width - gap * (across - 1)) / across) : 0;
      if (needs > height) height = needs;
    }
    y = place(group, margin, y + px(36), width, across, height, gap);
  }
  facts_top = y + px(12);
  hint_top = paragraph(margin, facts_top, width, px(13), facts, 0, 0) + px(4);
  return paragraph(margin, hint_top, width, px(13), hint(), 0, 0) + margin;
}

static void write_state(void) {
  static const char *const states[] = {"ready", "fetching", "open", "failed", "absent"};
  mkdir("/tmp/landing", 0755);
  FILE *file = fopen("/tmp/landing/home.new", "w");
  if (file == NULL) return;
  for (int i = 0; i < tile_count; ++i) {
    if (tiles[i].hidden) continue;
    fprintf(file, "%s %d %d %d %d %s%s%s\n", states[tiles[i].state], tiles[i].x, tiles[i].y - frame.scroll, tiles[i].width, tiles[i].height,
            tiles[i].name, tiles[i].state == FAILED ? "\t" : "", tiles[i].state == FAILED ? tiles[i].note : "");
  }
  fclose(file);
  rename("/tmp/landing/home.new", "/tmp/landing/home");
}

/* Everything, laid out and drawn. */
static void draw(void) {
  const int margin = px(narrow() ? 14 : 28), width = (int)frame.width - 2 * margin;
  ui_rows(&frame, (uint32_t)layout());
  ui_fill(&frame, 0, 0, (int)frame.width, (int)frame.rows, UI_BACKGROUND);
  top(1);
  for (int group = 0; group < group_count; ++group) {
    if (group_y[group] < 0) continue;
    char name[48];
    snprintf(name, sizeof(name), "%s", groups[group]);
    for (char *at = name; *at; ++at) *at = (char)toupper((unsigned char)*at);
    ui_text(&frame, group_x[group], group_y[group], px(13), name, UI_QUIET, 0);
  }
  for (int i = 0; i < tile_count; ++i) draw_tile(i);
  draw_facts();
  paragraph(margin, hint_top, width, px(13), hint(), UI_QUIET, 1);
  ui_show(&frame);
  write_state();
}

static void show_tile(int index) {
  if (index < 0) return;
  draw_tile(index);
  ui_show(&frame);
  write_state();
}

/* A top within the page. */
static int page_top(int top) {
  const int most = (int)frame.rows - (int)frame.height;
  return top > most ? most : top < 0 ? 0 : top;
}

/* The page's top shown: past an end by at most half the window, as a finger pulls it (scroll.c). */
static void scroll_to(int wanted) {
  const int most = (int)frame.rows - (int)frame.height, pull = (int)frame.height / 2;
  if (wanted > most + pull) wanted = most + pull;
  if (wanted < -pull) wanted = -pull;
  if (wanted == frame.scroll) return;
  ui_scroll(&frame, wanted);
  ui_show(&frame);
  write_state();
}

/* ---- What a tile does. ---- */

static void fail(tile *app, const char *why) {
  app->state = FAILED;
  snprintf(app->note, sizeof(app->note), "%s", why);
}

/* TEXT's last line with something on it, into INTO; 0 where it has none. */
static int last_line(const char *text, char *into, size_t room) {
  const char *end = text + strlen(text);
  while (end > text && (end[-1] == '\n' || end[-1] == '\r' || end[-1] == ' ')) --end;
  const char *line = end;
  while (line > text && line[-1] != '\n' && line[-1] != '\r') --line;
  snprintf(into, room, "%.*s", (int)(end - line), line);
  return end > line;
}

static void log_path(const tile *app, char *path, size_t room) { snprintf(path, room, "/tmp/landing/log/%s", app->package); }

static void run(int index) {
  tile *app = &tiles[index];
  char *argv[] = {"/bin/sh", "-c", app->command, NULL}, size[32], scale[8], log[96];
  /* The room a window has here, in the screen's pixels, and the screen's scale, whole, for a command
   * that sizes its own (an X server's screen, its toolkit's scale): a phone's screen, or two thirds
   * of a wide one, where it opens framed over home. */
  const unsigned share = narrow() ? 3 : 2;
  snprintf(size, sizeof(size), "%ux%u", frame.width * share / 3, frame.height * share / 3);
  snprintf(scale, sizeof(scale), "%u", frame.scale < 1500 ? 1 : (frame.scale + 500) / 1000);
  setenv("CHER_SIZE", size, 1);
  setenv("CHER_SCALE", scale, 1);
  /* A window's program opens its windows in cher's space, which SDL's driver does only where it is
   * named; a page program draws the page itself. */
  if (app->title[0]) setenv(DOLLY_ARETHA_SPACE_VARIABLE, DOLLY_ARETHA_ROOT, 1);
  else unsetenv(DOLLY_ARETHA_SPACE_VARIABLE);
  if (app->title[0]) app->window = cher_window_open(app->title, app->name, 0);
  mkdir("/tmp/landing", 0755);
  mkdir("/tmp/landing/log", 0755);
  log_path(app, log, sizeof(log));
  app->pid = start(argv, NULL, log);
  if (app->pid < 0) {
    fail(app, "it did not start");
    if (app->window) cher_window_closed(app->window);
    app->window = 0;
  } else {
    app->state = OPEN;
  }
  show_tile(index);
}

static void fetch(int index) {
  tile *app = &tiles[index];
  if (fetching >= 0) {
    if (fetching != index) fail(app, "one at a time: another is being fetched"), show_tile(index);
    return;
  }
  /* amy install --progress and the packages, a word each. */
  char packages[sizeof(app->install)], *argv[20] = {"/bin/amy", "install", "--progress"};
  int count = 3;
  snprintf(packages, sizeof(packages), "%s", app->install);
  for (char *word = strtok(packages, " "); word != NULL && count < 19; word = strtok(NULL, " ")) argv[count++] = word;
  argv[count] = NULL;
  fetch_pid = start(argv, &fetch_fd, NULL);
  if (fetch_pid < 0) return fail(app, "amy did not start"), show_tile(index);
  fetching = index, fetch_length = fetch_scanned = 0, fetch_error[0] = 0;
  app->state = FETCHING, app->came = app->size = 0, app->note[0] = 0;
  show_tile(index);
}

static void activate(int index) {
  tile *app = &tiles[index];
  if (app->link[0]) {
    char *argv[] = {"/usr/bin/href", app->link, NULL};
    start(argv, NULL, NULL);
  } else if (app->state == OPEN && app->title[0]) {
    cher_window_show(app->window);
  } else if (app->state == READY || app->state == FAILED) {
    app->state = READY;
    if (installed(app)) run(index);
    else fetch(index);
  }
}

/* amy's first error, from its lines read whole since the last call: a line not of a step it took
 * (fetching, a package installed, the variables it sets). Its errors come before what it prints
 * of its steps on its output, which it writes as it exits. */
static void find_error(void) {
  for (char *at = fetch_text + fetch_scanned, *end; (end = strpbrk(at, "\r\n")) != NULL; at = end + 1) {
    const int length = (int)(end - at);
    fetch_scanned = (size_t)(end + 1 - fetch_text);
    if (fetch_error[0] || length < 6 || strncmp(at, "amy: ", 5) != 0 || strncmp(at, "amy: fetching ", 14) == 0) continue;
    char line[LINE];
    snprintf(line, sizeof(line), "%.*s", length, at);
    if (strstr(line, " installed: ") == NULL && strstr(line, "it sets environment") == NULL) snprintf(fetch_error, sizeof(fetch_error), "%s", line + 5);
  }
}

/* amy's words so far: the megabytes of the package coming, or its last line. */
static void fetch_progress(void) {
  tile *app = &tiles[fetching];
  find_error();
  char *line = fetch_text + fetch_length;
  while (line > fetch_text && line[-1] != '\r' && line[-1] != '\n') --line;
  /* The last whole line, where the newest is still empty. */
  if (*line == 0 && line > fetch_text) {
    char *end = line - 1;
    while (end > fetch_text && (end[-1] == '\r' || end[-1] == '\n')) --end;
    line = end;
    while (line > fetch_text && line[-1] != '\r' && line[-1] != '\n') --line;
  }
  double came, size;
  const char *megabytes = strrchr(line, ':');
  if (megabytes != NULL && sscanf(megabytes, ": %lf/%lf MB", &came, &size) == 2) app->came = came, app->size = size;
  else if (strncmp(line, "dollyfile: INSTALL ", 19) == 0) {
    /* The engine puts a package's files in place: its recipe's name, after the last "Dollyfile-". */
    const char *recipe = line + 19, *name = strstr(recipe, "Dollyfile-");
    for (const char *next = name; next != NULL; next = strstr(next + 10, "Dollyfile-")) name = next;
    app->size = 0;
    if (name != NULL) snprintf(app->note, sizeof(app->note), "installing %.*s", (int)strcspn(name + 10, " \r\n"), name + 10);
  } else if (strncmp(line, "amy: ", 5) == 0) {
    app->size = 0;
    snprintf(app->note, sizeof(app->note), "%.*s", (int)strcspn(line + 5, "\r\n"), line + 5);
  }
  /* Kept short: what has been read matters only from its last line on. */
  if (fetch_length > sizeof(fetch_text) / 2) {
    const size_t kept = strlen(line);
    memmove(fetch_text, line, kept + 1);
    fetch_length = kept, fetch_scanned = 0;
  }
  show_tile(fetching);
}

static void fetch_ended(void) {
  const int index = fetching;
  tile *app = &tiles[index];
  int status = fetch_status;
  close(fetch_fd);
  if (status == -1 && waitpid(fetch_pid, &status, 0) != fetch_pid) status = -1;
  fetch_fd = -1, fetching = -1, fetch_pid = 0, fetch_status = -1;
  app->size = 0;
  if (WIFEXITED(status) && WEXITSTATUS(status) == 0 && installed(app)) {
    app->state = READY;
    run(index);
  } else {
    /* Why, in amy's words: its first error, else its last line where that is not a step it was at. */
    char why[LINE];
    app->state = FAILED;
    find_error();
    if (fetch_error[0]) snprintf(app->note, sizeof(app->note), "%s", fetch_error);
    else if (last_line(fetch_text, why, sizeof(why)) && strncmp(why, "dollyfile: INSTALL ", 19) != 0 && strstr(why, " MB") == NULL)
      snprintf(app->note, sizeof(app->note), "%s", strncmp(why, "amy: ", 5) == 0 ? why + 5 : why);
    else if (app->note[0] == 0 || strncmp(app->note, "installing ", 11) == 0)
      snprintf(app->note, sizeof(app->note), "not fetched (amy %d)", WIFEXITED(status) ? WEXITSTATUS(status) : -1);
    show_tile(index);
  }
}

/* Whether href's list, as far as it came, has the link. */
static int listed(const char *link) {
  const size_t length = strlen(link);
  for (const char *line = links_text; *line; line += strcspn(line, "\n"), line += *line == '\n')
    if (strncmp(line, link, length) == 0 && line[length] == '\t') return 1;
  return 0;
}

/* The page's links, as href lists them: a workspace the page has no link to goes; the others are a
 * tile each in a last group, the demo videos first. */
static void links_ended(void) {
  if (links_fd >= 0) close(links_fd);
  links_fd = -1;
  for (int i = tile_count - 1; i >= 0; --i) {
    if (!tiles[i].sentence[0] || listed(tiles[i].link)) continue;
    memmove(&tiles[i], &tiles[i + 1], (size_t)(--tile_count - i) * sizeof(tile));
    selected -= selected > i, fetching -= fetching > i, icons_read -= icons_read > i;
  }
  if (group_count == MAX_GROUPS) return;
  snprintf(groups[group_count], sizeof(groups[0]), "More");
  for (int pass = 0; pass < 2; ++pass) {
    for (char *line = links_text; *line && tile_count < MAX_TILES;) {
      const size_t length = strcspn(line, "\n"), name = strcspn(line, "\t\n");
      const int videos = name == 6 && strncmp(line, "videos", 6) == 0;
      if (line[name] == '\t' && name < sizeof(tiles[0].link) && videos == (pass == 0)) {
        line[name] = 0;
        const int workspace = tile_of(line) != NULL;
        line[name] = '\t', line += workspace ? length + (line[length] == '\n') : 0;
        if (workspace) continue;
        tile *made = &tiles[tile_count++];
        *made = (tile){0};
        snprintf(made->link, sizeof(made->link), "%.*s", (int)name, line);
        snprintf(made->name, sizeof(made->name), "%.*s", (int)(length - name - 1), line + name + 1);
        made->group = group_count, made->icon_read = 1;
      }
      line += length + (line[length] == '\n');
    }
  }
  ++group_count;
  if (sized) draw();
}

/* The programs that ended: a window's workspace is left for home, a tile is ready again. */
static void reap(void) {
  int status;
  for (pid_t pid; (pid = waitpid(-1, &status, WNOHANG)) > 0;) {
    if (pid == fetch_pid) fetch_status = status;
    for (int i = 0; i < tile_count; ++i) {
      tile *app = &tiles[i];
      if (app->pid != pid || app->state != OPEN) continue;
      if (app->window) cher_window_closed(app->window);
      app->pid = 0, app->window = 0, app->state = READY;
      /* An error's end, not a visitor's close (or a kill): why, in the program's last line. */
      const int signal = WIFSIGNALED(status) ? WTERMSIG(status) : 0;
      if ((WIFEXITED(status) && WEXITSTATUS(status) != 0) || (signal && signal != SIGTERM && signal != SIGKILL && signal != SIGHUP && signal != SIGINT)) {
        char path[96], text[4096] = "", why[LINE];
        log_path(app, path, sizeof(path));
        FILE *log = fopen(path, "r");
        if (log != NULL) {
          /* Its last bytes are enough. */
          if (fseek(log, -(long)(sizeof(text) - 1), SEEK_END) != 0) rewind(log);
          text[fread(text, 1, sizeof(text) - 1, log)] = 0;
          fclose(log);
        }
        if (!last_line(text, why, sizeof(why))) {
          if (signal) snprintf(why, sizeof(why), "it ended by signal %d", signal);
          else snprintf(why, sizeof(why), "it ended with status %d", WEXITSTATUS(status));
        }
        fail(app, why);
      }
      show_tile(i);
    }
  }
}

static int page_taken(void) {
  for (int i = 0; i < tile_count; ++i)
    if (tiles[i].state == OPEN && !tiles[i].title[0] && !tiles[i].link[0]) return 1;
  return 0;
}

/* An icon all in black, made for paper (Rust's), in the text's colour instead. */
static void light_icon(ui_icon *icon) {
  const int count = icon->pixels == NULL ? 0 : icon->size * icon->size;
  for (int i = 0; i < count; ++i)
    if (icon->pixels[i] >> 24 > 32 && (icon->pixels[i] & 0xc0c0c0) != 0) return;
  for (int i = 0; i < count; ++i) icon->pixels[i] = (icon->pixels[i] & 0xff000000) | (UI_TEXT & 0xffffff);
}

/* The next tile's icon, read at the size it is drawn; 0 once every one is. */
static int read_icon(void) {
  for (; icons_read < tile_count; ++icons_read) {
    tile *app = &tiles[icons_read];
    if (app->icon_read) continue;
    static const char *const places[] = {"landing/icons/%s.svg", "landing/icons/%s.png", "amy-categories/icons/%s.png", "amy-categories/icons/%s.svg"};
    app->icon_read = 1;
    for (int place = 0; place < 4 && app->icon.pixels == NULL; ++place) {
      char name[96], path[128];
      snprintf(name, sizeof(name), places[place], app->package);
      snprintf(path, sizeof(path), "/usr/share/%s", name);
      if (access(path, R_OK) == 0) app->icon = ui_icon_read(path, icon_size(app));
    }
    light_icon(&app->icon);
    if (app->icon.pixels != NULL) show_tile(icons_read);
    return 1;
  }
  return 0;
}

/* ---- Input. ---- */

static long long now_ms(void) {
  struct timespec now;
  clock_gettime(CLOCK_MONOTONIC, &now);
  return (long long)now.tv_sec * 1000 + now.tv_nsec / 1000000;
}

static int tile_at(int x, int y) {
  y += frame.scroll;
  for (int i = 0; i < tile_count; ++i)
    if (!tiles[i].hidden && x >= tiles[i].x && x < tiles[i].x + tiles[i].width && y >= tiles[i].y && y < tiles[i].y + tiles[i].height) return i;
  return -1;
}

static void select_tile(int index) {
  if (index < 0 || index >= tile_count || index == selected) return;
  const int before = selected;
  selected = index;
  draw_tile(before);
  show_tile(index);
  if (tiles[index].y < frame.scroll) scroll_to(page_top(tiles[index].y - px(14)));
  else if (tiles[index].y + tiles[index].height > frame.scroll + (int)frame.height) scroll_to(page_top(tiles[index].y + tiles[index].height + px(14) - (int)frame.height));
}

/* The tile beside the selected one: the nearest whose middle lies that way. */
static void move(int dx, int dy) {
  const tile *from = &tiles[selected];
  const int fx = from->x + from->width / 2, fy = from->y + from->height / 2;
  int best = -1;
  long best_distance = 0;
  for (int i = 0; i < tile_count; ++i) {
    const int x = tiles[i].x + tiles[i].width / 2, y = tiles[i].y + tiles[i].height / 2;
    if (i == selected || tiles[i].hidden || (dx && (x - fx) * dx <= 0) || (dy && (y - fy) * dy <= 0)) continue;
    const long distance = labs((long)(x - fx)) + 4 * labs((long)(y - fy));
    if (best < 0 || distance < best_distance) best = i, best_distance = distance;
  }
  select_tile(best);
}

/* Whether TEXT has a word that begins as WANTED, whichever the case. */
static int begins_word(const char *text, const char *word) {
  for (const char *at = text; *at; ++at)
    if ((at == text || !isalnum((unsigned char)at[-1])) && strncasecmp(at, word, strlen(word)) == 0) return 1;
  return 0;
}

/* The tiles that have what was typed: in their name, their group's or what they are. The selected one
 * is the first whose name begins so, else the first. */
static void find(void) {
  int first = -1, named = -1;
  for (int i = 0; i < tile_count; ++i) {
    tile *app = &tiles[i];
    app->hidden = wanted[0] && !begins_word(app->name, wanted) && !begins_word(app->about, wanted) && !begins_word(app->sentence, wanted) &&
                  !begins_word(groups[app->group], wanted);
    if (!app->hidden && first < 0) first = i;
    if (!app->hidden && named < 0 && strncasecmp(app->name, wanted, strlen(wanted)) == 0) named = i;
  }
  hovered = -1;
  if (wanted[0] && (named >= 0 || first >= 0)) selected = named >= 0 ? named : first;
  draw();
  scroll_to(0);
}

static void key(const tina_record *record) {
  char name[32];
  snprintf(name, sizeof(name), "%.*s", record->key_length < 31 ? record->key_length : 31, (const char *)record->data);
  if (record->modifiers & (DOLLY_ARETHA_CONTROL | DOLLY_ARETHA_ALT | DOLLY_ARETHA_META)) return;
  if (!keys_seen) keys_seen = 1, draw();
  if (strcmp(name, "ArrowLeft") == 0) move(-1, 0);
  else if (strcmp(name, "ArrowRight") == 0) move(1, 0);
  else if (strcmp(name, "ArrowUp") == 0) move(0, -1);
  else if (strcmp(name, "ArrowDown") == 0) move(0, 1);
  else if (strcmp(name, "Enter") == 0 || (strcmp(name, " ") == 0 && !wanted[0])) {
    if (tiles[selected].hidden) return;
    activate(selected);
    if (wanted[0]) wanted[0] = 0, find();
  }
  else if (strcmp(name, "Escape") == 0 && wanted[0]) wanted[0] = 0, find();
  else if (strcmp(name, "Backspace") == 0 && wanted[0]) wanted[strlen(wanted) - 1] = 0, find();
  else if (name[1] == 0 && isprint((unsigned char)name[0]) && name[0] != '`' && strlen(wanted) < sizeof(wanted) - 1)
    wanted[strlen(wanted) + 1] = 0, wanted[strlen(wanted)] = name[0], find();
}

/* The tile the page's address names (LANDING/#python; the route leaves the name in this file). Anyone
 * can write an address, so the name only picks among the tiles: another does nothing. */
static void open_asked(void) {
  char name[64] = "";
  FILE *asked = fopen("/tmp/opened-with", "r");
  if (asked == NULL) return;
  if (fgets(name, sizeof(name), asked) == NULL) name[0] = 0;
  fclose(asked);
  unlink("/tmp/opened-with");
  const tile *app = tile_of(name);
  if (app == NULL || app->link[0]) return;
  select_tile((int)(app - tiles));
  activate((int)(app - tiles));
}

int main(void) {
  cher_names_clear();
  read_workspaces();
  read_list("/usr/share/landing/first");
  read_list("/usr/share/amy-categories/categories");
  read_apps();
  read_about();
  selected = (int)(tile_of("terminal") - tiles);
  if (tina_window_open(&frame.window, "home", frame.width, frame.height) != 0) return perror("home: new window"), 1;
  tina_window_command(&frame.window, "fill 1");
  if (ui_font_open() != 0) fputs("home: no font: the tiles go without words\n", stderr);
  char *list[] = {"/usr/bin/href", NULL};
  if (start(list, &links_fd, NULL) < 0) links_fd = -1, links_ended();
  read_facts();
  int pressed = -1, wait = -1, asked = 0;
  for (;;) {
    struct pollfd ready[3] = {{.fd = frame.window.events, .events = POLLIN}, {.fd = fetch_fd, .events = POLLIN}, {.fd = links_fd, .events = POLLIN}};
    /* The first frame waits a moment for the screen's size and scale, which cher sends a full
     * window; once it is shown the icons are read, one a turn, while nothing else asks. */
    const int scrolling = scroll_want != NO_SCROLL || scroll.down || wait >= 0;
    const int polled = poll(ready, 3, !sized ? 100 : scroll_want != NO_SCROLL ? (frame_owed ? 4 : 0) : icons_read < tile_count && !scrolling ? 0 : wait >= 0 && wait < 250 ? wait : 250);
    if (!sized && polled <= 0) sized = 1, ui_resize(&frame, frame.width, frame.height), draw();
    if (sized && polled <= 0 && !scrolling) read_icon();
    if (ready[1].revents) {
      const ssize_t got = read(fetch_fd, fetch_text + fetch_length, sizeof(fetch_text) - 1 - fetch_length);
      if (got > 0) fetch_length += (size_t)got, fetch_text[fetch_length] = 0, fetch_progress();
      else if (got == 0 || errno != EAGAIN) fetch_ended();
    }
    if (ready[2].revents) {
      const ssize_t got = read(links_fd, links_text + links_length, sizeof(links_text) - 1 - links_length);
      if (got > 0) links_length += (size_t)got, links_text[links_length] = 0;
      else if (got == 0 || errno != EAGAIN) links_ended();
    }
    reap();
    if (sized && !asked) asked = 1, open_asked();
    /* What the scroll does by itself (after a finger lifts): its turn. */
    if (sized && scroll_step(&scroll, (int)frame.rows - (int)frame.height, now_ms(), &wait)) scroll_want = scroll.top;
    /* The scroll asked for, once cher has shown the last (FRAME), or 50 ms on where it says nothing. */
    if (scroll_want != NO_SCROLL && (!frame_owed || now_ms() - owed_since > 50)) {
      scroll_to(scroll_want);
      scroll_want = NO_SCROLL, frame_owed = 1, owed_since = now_ms();
    }
    /* Nothing is drawn under an application that has the page: cher then has nothing to show. The
     * facts once a second: each read is the kernel's, which a scroll's turns should not wait for. */
    if (sized && !page_taken() && now_ms() - facts_at >= 1000 && (facts_at = now_ms(), read_facts())) draw_facts(), ui_show(&frame);
    if (!ready[0].revents) continue;
    tina_record records[32];
    const int got = tina_window_read(&frame.window, records, 32);
    if (got < 0) break;
    for (int i = 0; i < got; ++i) {
      const tina_record *record = &records[i];      if (record->type == DOLLY_ARETHA_RESIZE && record->x > 0 && record->y > 0) {
        const int before = frame.scroll;
        /* Icons are read again at the new scale's size. */
        if (record->a > 0 && record->a != frame.scale) {
          for (int at = 0; at < tile_count; ++at) {
            free(tiles[at].icon.pixels);
            tiles[at].icon = (ui_icon){0, NULL};
            tiles[at].icon_read = tiles[at].link[0] && !tiles[at].sentence[0];
          }
          icons_read = 0;
          frame.scale = record->a;
        }
        sized = 1;
        ui_resize(&frame, (uint32_t)record->x, (uint32_t)record->y);
        draw();
        scroll_to(before);
      } else if (record->type == DOLLY_ARETHA_FRAME) {
        frame_owed = 0;
      } else if (record->type == DOLLY_ARETHA_KEY && record->action != DOLLY_ARETHA_RELEASE) {
        key(record);
      } else if (record->type == DOLLY_ARETHA_SCROLL) {
        /* Lines and pages as so many pixels; a pixel's are thousandths. */
        const int unit = record->action == 0 ? 1 : record->action == 1 ? px(40) : (int)frame.height;
        scroll_want = page_top((scroll_want != NO_SCROLL ? scroll_want : frame.scroll) + (int)((long long)record->y * unit / 1000));
      } else if (record->type == DOLLY_ARETHA_POINTER && record->action == DOLLY_ARETHA_PRESS) {
        pressed = tile_at(record->x, record->y);
        scroll.slack = px(6), scroll.unit = (int)frame.scale;
        scroll_press(&scroll, record->y, frame.scroll, now_ms());
      } else if (record->type == DOLLY_ARETHA_POINTER && record->action == DOLLY_ARETHA_MOVE) {
        /* A press that moves far is a scroll, not a tap: a finger's drag, or the mouse's. */
        if (scroll_move(&scroll, record->y, now_ms())) scroll_want = scroll.top;
        const int over = scroll.dragging ? -1 : tile_at(record->x, record->y);
        if (over != hovered && !scroll.down) {
          const int before = hovered;
          hovered = over;
          if (before >= 0) draw_tile(before);
          if (over >= 0) draw_tile(over);
          ui_show(&frame);
        }
      } else if (record->type == DOLLY_ARETHA_POINTER && record->action == DOLLY_ARETHA_RELEASE) {
        const int over = tile_at(record->x, record->y);
        if (scroll_release(&scroll, now_ms()) && pressed >= 0 && pressed == over) select_tile(over), activate(over);
        /* The page may move by itself from now (a flick's glide): its first step at once. */
        pressed = -1, wait = 0;
      }
    }
  }
  return 0;
}
