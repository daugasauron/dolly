/* home: the front page, a window as large as the screen under cher's bar. What it shows is a list
 * (/usr/share/landing/list, made of the front page's HTML by page-list.mjs): a few words, then groups of
 * tiles, each a picture, a name and what it is. A tap, a click or Enter opens one. What runs in a window of
 * cher's (/usr/share/cher/apps) runs here: packages the session lacks are fetched first (amy install, which
 * has nena enable the host modules they need), showing how much has come. Everything else, a whole system
 * or a program that takes the page, is one of the page's links (href), which the page opens in a window of its own.
 * Typing shows only what has a word that begins so. A tile's program writes its output to
 * /tmp/landing/log/PACKAGE; one that fails says why on its tile, in the last line written. The tiles are in
 * /tmp/landing/home for anyone, a line each: its state (ready, fetching, open, failed, absent), where it is in
 * the window (X Y WIDTH HEIGHT) and its name, then a tab and why it failed where it did. Usage: home */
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
#include "page.h"
#include "picture.h"
#include "scroll.h"
#include "ui.h"

extern char **environ;

enum { MAX_TILES = 128, MAX_GROUPS = 24, MAX_WORDS = 8, NARROW = 748, WIDEST = 1360, LINE = 512 };
enum { READY, FETCHING, OPEN, FAILED, ABSENT };
/* How a group's tiles look: START and CARDS have a large picture, TILES an icon, FOOT is links in a row. */
enum { START, CARDS, TILES, FOOT };

typedef struct {
  char link[40], package[48], image[48], name[96], words[200]; /* as the list has them; no link, package or image: "" */
  char install[160], command[256], note[160];
  char title[48]; /* its command opens a window of cher's, whose title begins so; none: it takes the page */
  int group, listed; /* listed: the page has its link */
  int state, window; /* its window's handle (cherctl.h), 0 for none */
  pid_t pid;
  double came, size; /* megabytes of the package being fetched */
  int x, y, width, height; /* where it is in the page */
  int large; /* a card over two columns */
  picture shown;
  int hidden; /* it has not what was typed */
} tile;

typedef struct {
  char name[48], note[160];
  int kind, y; /* y: where its name is, -1 where it shows nothing */
} group;

static ui_frame frame = {.width = 800, .height = 600, .scale = 1000};
static tile tiles[MAX_TILES];
static group groups[MAX_GROUPS];
static struct { char text[240]; int quiet; } words[MAX_WORDS]; /* under the name */
static int tile_count, group_count, word_count, selected, hovered = -1, facts_top, facts_bottom, pictures_read;
static int keys_seen; /* a key came: the selected tile is marked */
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
static char fetch_text[LINE], links_text[16384], fetch_error[160];
static size_t fetch_length, links_length, fetch_scanned;

static int narrow(void) { return (int)frame.width * 1000 < NARROW * (int)frame.scale; }
static int px(int css) { return ui_px(&frame, css); }
static int line(void) { return px(1) > 0 ? px(1) : 1; }
static int margin(void) {
  const int side = px(narrow() ? 16 : 24), spare = ((int)frame.width - px(WIDEST)) / 2;
  return spare > side ? spare : side;
}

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
  if (!package[0]) return NULL;
  for (int i = 0; i < tile_count; ++i)
    if (strcmp(tiles[i].package, package) == 0) return &tiles[i];
  return NULL;
}

/* What the page shows: page-list.mjs says how a line reads. */
static void read_list(void) {
  static const char *const kinds[] = {"start ", "cards ", "tiles "};
  char line[LINE];
  FILE *file = fopen("/usr/share/landing/list", "r");
  if (file == NULL) return perror("home: /usr/share/landing/list");
  while (fgets(line, sizeof(line), file) != NULL) {
    line[strcspn(line, "\n")] = 0;
    char *text = strchr(line, ' ');
    if (text == NULL) continue;
    ++text;
    const int quiet = strncmp(line, "quiet ", 6) == 0, foot = strncmp(line, "foot ", 5) == 0;
    if ((quiet || strncmp(line, "lead ", 5) == 0) && word_count < MAX_WORDS) {
      words[word_count].quiet = quiet;
      snprintf(words[word_count++].text, sizeof(words[0].text), "%s", text);
    }
    for (int kind = START; kind <= TILES; ++kind)
      if (strncmp(line, kinds[kind], 6) == 0 && group_count < MAX_GROUPS - 1) {
        groups[group_count].kind = kind;
        snprintf(groups[group_count++].name, sizeof(groups[0].name), "%s", text);
      }
    if (foot && group_count > 0 && group_count < MAX_GROUPS && groups[group_count - 1].kind != FOOT) groups[group_count++].kind = FOOT;
    if (strncmp(line, "note ", 5) == 0 && group_count > 0) snprintf(groups[group_count - 1].note, sizeof(groups[0].note), "%s", text);
    if ((!foot && strncmp(line, "tile ", 5) != 0) || group_count == 0 || tile_count == MAX_TILES) continue;
    tile *made = &tiles[tile_count++];
    made->group = group_count - 1, made->state = ABSENT;
    char *at = field(text, made->link, sizeof(made->link));
    if (!foot) at = field(field(at, made->package, sizeof(made->package)), made->image, sizeof(made->image));
    at = field(at, made->name, sizeof(made->name));
    if (!foot) field(at, made->words, sizeof(made->words));
    if (strcmp(made->package, "-") == 0) made->package[0] = 0;
    if (strcmp(made->image, "-") == 0) made->image[0] = 0;
  }
  fclose(file);
}

/* How each runs on cher: PACKAGE|INSTALL|MEGABYTES|window TITLE or page|COMMAND, INSTALL the
 * packages amy installs first (- for none). */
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
    if (strncmp(kind, "window ", 7) == 0) snprintf(app->title, sizeof(app->title), "%s", kind + 7);
    app->state = READY;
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
  const int advance = size * 7 / 5;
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

/* Whether it opens here, in this system: a window of cher's, or a program that takes the page where the page has no window for it. */
static int here(const tile *app) { return app->command[0] && (app->title[0] || !app->listed); }

/* What a tile says of itself where it is not as it was: 0 where its words stand. */
static int status_of(const tile *app, char *text, size_t room, uint32_t *colour) {
  *colour = UI_ACCENT;
  if (app->state == FETCHING && app->size > 0) snprintf(text, room, "%.1f of %.1f MB", app->came, app->size);
  else if (app->state == FETCHING) snprintf(text, room, "%s", app->note[0] ? app->note : "fetching");
  else if (app->state == OPEN) snprintf(text, room, "open");
  else if (app->state == FAILED) snprintf(text, room, "%s", app->note), *colour = UI_ALERT;
  else return 0;
  return 1;
}

/* Where a tile's picture and its words are, and how high it is for its width: its look, in one place. */
typedef struct { int picture_x, picture_y, picture_width, picture_height, x, y, width, name_size, size, height; } look;
static look look_of(const tile *app) {
  const int kind = groups[app->group].kind, beside = kind == START && narrow(), edge = line();
  look at = {.picture_x = edge, .picture_y = edge, .x = px(10), .name_size = px(kind == CARDS && app->large && !narrow() ? 21 : 17), .size = px(15)};
  if (kind == FOOT) return (look){.name_size = px(17), .size = px(17), .width = app->width, .y = px(10), .height = px(44)};
  if (kind == TILES) {
    at.picture_width = at.picture_height = px(40);
    at.picture_x = px(10), at.x = px(10 + 40 + 10), at.y = px(12), at.size = px(14);
  } else {
    at.picture_width = beside ? app->width * 38 / 100 : app->width - 2 * edge;
    at.picture_height = at.picture_width * 5 / 8;
    if (beside) at.x += at.picture_width, at.y = px(8);
    else at.y = edge + at.picture_height + px(8);
  }
  at.width = app->width - at.x - px(8);
  const int text = paragraph(0, paragraph(0, at.y, at.width, at.name_size, app->name, 0, 0) + px(3), at.width, at.size, app->words, 0, 0) + px(9);
  const int least = kind == TILES ? px(68) : beside ? at.picture_height + 2 * edge : 0;
  at.height = text > least ? text : least;
  if (kind == TILES) at.picture_y = (at.height - at.picture_height) / 2;
  return at;
}

static void draw_tile(int index) {
  const tile *app = &tiles[index];
  if (app->hidden || !app->height) return;
  const int x = app->x, y = app->y, width = app->width, height = app->height;
  const int kind = groups[app->group].kind, lit = index == hovered || (keys_seen && index == selected);
  const look at = look_of(app);
  ui_fill(&frame, x, y, width, height, lit && kind != FOOT ? UI_RAISED : UI_BACKGROUND);
  if (kind == FOOT) {
    const int after = ui_text(&frame, x, y + at.y, at.size, app->name, lit ? UI_ACCENT : UI_TEXT, 0);
    ui_fill(&frame, x, y + at.y + at.size + px(5), after - x, line(), UI_ACCENT);
    return;
  }
  ui_border(&frame, x, y, width, height, line(), lit ? UI_ACCENT : UI_QUIET);
  if (app->shown.pixels != NULL && app->shown.width == at.picture_width && app->shown.height == at.picture_height) {
    picture_draw(&frame, x + at.picture_x, y + at.picture_y, &app->shown);
  } else if (kind != TILES) {
    ui_fill(&frame, x + at.picture_x, y + at.picture_y, at.picture_width, at.picture_height, UI_SUNKEN);
  } else {
    /* Until its icon is read, and where it has none: its first letter. */
    char letter[2] = {(char)toupper((unsigned char)app->name[0]), 0};
    ui_border(&frame, x + at.picture_x, y + at.picture_y, at.picture_width, at.picture_height, line(), UI_QUIET);
    ui_text(&frame, x + at.picture_x + (at.picture_width - ui_text_width(px(22), letter)) / 2, y + at.picture_y + px(7), px(22), letter, UI_ACCENT, 0);
  }
  const int below = paragraph(x + at.x, y + at.y, at.width, at.name_size, app->name, UI_ACCENT, 1) + px(3);
  char status[160];
  uint32_t colour;
  if (!status_of(app, status, sizeof(status), &colour)) paragraph(x + at.x, below, at.width, at.size, app->words, UI_SOFT, 1);
  else ui_text(&frame, x + at.x, below, at.size, status, colour, at.width);
  if (app->state == FETCHING && app->size > 0) ui_fill(&frame, x, y + height - px(3), (int)(width * (app->came / app->size)), px(3), UI_ACCENT);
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

/* The line that says what the page is: a program, and what runs beside it; what was typed in its place. */
static void draw_facts(void) {
  char typed[LINE];
  snprintf(typed, sizeof(typed), "> %s%s", wanted, tiles[selected].hidden ? "  (nothing has it; Escape shows everything)" : "");
  ui_fill(&frame, 0, facts_top, (int)frame.width, facts_bottom - facts_top, UI_BACKGROUND);
  paragraph(margin(), facts_top, (int)frame.width - 2 * margin(), px(wanted[0] ? 17 : 15), wanted[0] ? typed : facts, wanted[0] ? UI_ACCENT : UI_QUIET, 1);
}

/* The name and what this is: the y after them. */
static int top(int draw) {
  const int left = margin(), width = (int)frame.width - 2 * left, text = width < px(780) ? width : px(780);
  int y = px(narrow() ? 24 : 34);
  if (draw) ui_text(&frame, left, y, px(44), "DOLLY", UI_ACCENT, 0);
  y += px(44 + 18);
  for (int i = 0; i < word_count; ++i) y = paragraph(left, y, text, px(17), words[i].text, words[i].quiet ? UI_SOFT : UI_TEXT, draw) + px(12);
  facts_top = y;
  facts_bottom = y + px(narrow() ? 46 : 26);
  return facts_bottom;
}

/* The group's tiles in rows from Y on, in COLUMNS (a large one takes two, or a phone's whole width), each row as high as its highest. */
static int place(int group, int y, int columns, int gap) {
  const int left = margin(), width = (int)frame.width - 2 * left, column = (width - gap * (columns - 1)) / columns;
  int at = 0, high = 0, begun = 0;
  for (int i = 0; i <= tile_count; ++i) {
    tile *app = &tiles[i];
    if (i < tile_count && (app->group != group || app->hidden)) continue;
    const int span = i < tile_count && app->large ? 2 : 1;
    if (i == tile_count || at + span > columns) {
      for (int j = begun; j < i; ++j)
        if (tiles[j].group == group && !tiles[j].hidden) tiles[j].height = high;
      if (at > 0) y += high + gap;
      at = high = 0, begun = i;
      if (i == tile_count) break;
    }
    app->x = left + at * (column + gap), app->y = y, app->width = column * span + gap * (span - 1);
    /* The last column ends where the page's others do. */
    if (at + span == columns) app->width = left + width - app->x;
    const int height = look_of(app).height;
    if (height > high) high = height;
    at += span;
  }
  return y;
}

/* The links at the page's end, one after the other. */
static int place_links(int group, int y) {
  const int left = margin(), end = (int)frame.width - left;
  int x = left;
  for (int i = 0; i < tile_count; ++i) {
    tile *app = &tiles[i];
    if (app->group != group || app->hidden) continue;
    app->width = ui_text_width(px(17), app->name), app->height = px(44);
    if (x > left && x + app->width > end) x = left, y += app->height;
    app->x = x, app->y = y;
    x += app->width + px(28);
  }
  return y + px(44);
}

/* Where everything is, for the window's width: the page's height. */
static int layout(void) {
  const int width = (int)frame.width - 2 * margin();
  int y = top(0);
  for (int g = 0; g < group_count; ++g) {
    int count = 0, seen = 0;
    for (int i = 0; i < tile_count; ++i) count += tiles[i].group == g && !tiles[i].hidden;
    groups[g].y = -1;
    if (count == 0) continue;
    const int kind = groups[g].kind;
    /* 2 to 5 large cards, as their number asks, so that no row of four has a hole. */
    const int large = kind != CARDS ? 0 : count < 3 ? count : 2 + (4 - (count + 2) % 4) % 4;
    for (int i = 0; i < tile_count; ++i)
      if (tiles[i].group == g && !tiles[i].hidden) tiles[i].large = seen++ < large;
    y += px(kind == FOOT ? 22 : 24);
    groups[g].y = y;
    if (kind == FOOT) { y = place_links(g, y); continue; }
    y += px(28);
    if (groups[g].note[0]) y = paragraph(margin(), y, width, px(15), groups[g].note, 0, 0) + px(8);
    const int across = kind == START ? (narrow() ? 1 : 4) : kind == CARDS ? (narrow() ? 2 : 4) : width / px(narrow() ? 150 : 238);
    y = place(g, y, across > 0 ? across : 1, px(narrow() ? 10 : kind == TILES ? 9 : 15));
  }
  return y + px(40);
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
  ui_rows(&frame, (uint32_t)layout());
  ui_fill(&frame, 0, 0, (int)frame.width, (int)frame.rows, UI_BACKGROUND);
  top(1);
  for (int g = 0; g < group_count; ++g) {
    if (groups[g].y < 0) continue;
    char name[48];
    snprintf(name, sizeof(name), "%s", groups[g].name);
    for (char *at = name; *at; ++at) *at = (char)toupper((unsigned char)*at);
    ui_text(&frame, margin(), groups[g].y, px(15), name, UI_SOFT, 0);
    if (groups[g].note[0]) paragraph(margin(), groups[g].y + px(28), (int)frame.width - 2 * margin(), px(15), groups[g].note, UI_SOFT, 1);
    if (groups[g].kind == FOOT) ui_fill(&frame, margin(), groups[g].y - px(10), (int)frame.width - 2 * margin(), line(), UI_QUIET);
  }
  for (int i = 0; i < tile_count; ++i) draw_tile(i);
  draw_facts();
  pictures_read = 0;
  page_show(&frame);
  write_state();
}

static void show_tile(int index) {
  if (index < 0) return;
  draw_tile(index);
  page_show(&frame);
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
  page_scroll(&frame, wanted);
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
  if (!here(app)) {
    if (!app->listed) return;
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

/* The page's links, as href lists them: a tile that neither runs here nor has a link goes, and a link the
 * list does not name joins the last ones. */
static void links_ended(void) {
  if (links_fd >= 0) close(links_fd);
  links_fd = -1;
  for (int i = tile_count - 1; i >= 0; --i) {
    tiles[i].listed = listed(tiles[i].link);
    if (tiles[i].listed || tiles[i].command[0]) {
      if (tiles[i].state == ABSENT) tiles[i].state = READY;
      continue;
    }
    memmove(&tiles[i], &tiles[i + 1], (size_t)(--tile_count - i) * sizeof(tile));
    selected -= selected > i, fetching -= fetching > i;
  }
  for (char *line = links_text; *line; line += strcspn(line, "\n"), line += *line == '\n') {
    tile made = {.group = group_count - 1, .listed = 1};
    snprintf(made.link, sizeof(made.link), "%.*s", (int)strcspn(line, "\t\n"), line);
    const char *name = line + strcspn(line, "\t\n");
    snprintf(made.name, sizeof(made.name), "%.*s", (int)strcspn(name + (*name == '\t'), "\n"), name + (*name == '\t'));
    int known = groups[made.group].kind != FOOT || tile_count == MAX_TILES;
    for (int i = 0; i < tile_count; ++i) known |= strcmp(tiles[i].link, made.link) == 0;
    if (!known) tiles[tile_count++] = made;
  }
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
    if (tiles[i].state == OPEN && !tiles[i].title[0]) return 1;
  return 0;
}

/* The next tile's picture, read at the size it is drawn; 0 once every one is. */
static int read_picture(void) {
  for (; pictures_read < tile_count; ++pictures_read) {
    tile *app = &tiles[pictures_read];
    if (!app->image[0] || app->hidden) continue;
    const look at = look_of(app);
    if (app->shown.width == at.picture_width && app->shown.height == at.picture_height) continue;
    char path[128];
    snprintf(path, sizeof(path), "/usr/share/landing/pictures/%s", app->image);
    free(app->shown.pixels);
    app->shown = picture_read(path, at.picture_width, at.picture_height);
    show_tile(pictures_read++);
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
    app->hidden = wanted[0] && !begins_word(app->name, wanted) && !begins_word(app->words, wanted) &&
                  !begins_word(groups[app->group].name, wanted);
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
  if (app == NULL || !app->command[0]) return;
  select_tile((int)(app - tiles));
  activate((int)(app - tiles));
}

int main(void) {
  cher_names_clear();
  read_list();
  read_apps();
  if (page_open(&frame, "home") != 0) return perror("home: new window"), 1;
  if (ui_font_open() != 0) fputs("home: no font: the tiles go without words\n", stderr);
  char *list[] = {"/usr/bin/href", NULL};
  if (start(list, &links_fd, NULL) < 0) links_fd = -1, links_ended();
  read_facts();
  int pressed = -1, wait = -1, asked = 0;
  int ahead = 1; /* the card may lack a part of the page */
  for (;;) {
    struct pollfd ready[3] = {{.fd = page_events(), .events = POLLIN}, {.fd = fetch_fd, .events = POLLIN}, {.fd = links_fd, .events = POLLIN}};
    /* The first frame waits a moment for the screen's size and scale, which cher sends a full
     * window; once it is shown the pictures are read, one a turn, while nothing else asks. */
    const int scrolling = scroll_want != NO_SCROLL || scroll.down || wait >= 0;
    const int polled = poll(ready, 3, !sized ? 100 : scroll_want != NO_SCROLL ? (frame_owed ? 4 : 0) : (ahead || pictures_read < tile_count) && !scrolling ? 0 : wait >= 0 && wait < 250 ? wait : 250);
    if (!sized && polled <= 0) sized = 1, page_resize(&frame, frame.width, frame.height), draw();
    if (sized && polled <= 0 && !scrolling && !read_picture()) ahead = page_ahead(&frame);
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
    if (sized && !page_taken() && now_ms() - facts_at >= 1000 && (facts_at = now_ms(), read_facts())) draw_facts(), page_show(&frame);
    if (!ready[0].revents) continue;
    tina_record records[32];
    const int got = page_read(records, 32);
    if (got < 0) break;
    for (int i = 0; i < got; ++i) {
      const tina_record *record = &records[i];      if (record->type == DOLLY_ARETHA_RESIZE && record->x > 0 && record->y > 0) {
        const int before = frame.scroll;
        if (record->a > 0) frame.scale = record->a;
        sized = 1;
        page_resize(&frame, (uint32_t)record->x, (uint32_t)record->y);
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
        if (keys_seen) keys_seen = 0, show_tile(selected);
        pressed = tile_at(record->x, record->y);
        scroll.slack = px(6), scroll.unit = (int)frame.scale;
        scroll_press(&scroll, record->y, frame.scroll, now_ms());
      } else if (record->type == DOLLY_ARETHA_POINTER && record->action == DOLLY_ARETHA_MOVE) {
        /* A press that moves far is a scroll, not a tap: a finger's drag, or the mouse's. */
        if (scroll_move(&scroll, record->y, now_ms())) scroll_want = scroll.top;
        const int over = scroll.dragging ? -1 : tile_at(record->x, record->y);
        if (over != hovered && (!scroll.down || scroll.dragging)) { /* a finger that scrolls lights nothing */
          const int before = hovered;
          hovered = over;
          if (before >= 0) draw_tile(before);
          if (over >= 0) draw_tile(over);
          page_show(&frame);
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
