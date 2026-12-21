/* home: the landing's first window, the whole screen under the bar. A tile for each thing a
 * visitor may open (/usr/share/landing/apps), by a tap, a click or its key. A tile whose package the
 * session lacks fetches it first (amy install, which has nena enable the host modules it needs),
 * showing how much has come; then its command runs: a window on a workspace of its own, which the
 * bar's tab and the tile lead back to, or a program that takes the page until it quits. Below, the
 * page's links (href), each offered by the page itself, and what the system holds right now
 * (/proc/memory). Its tiles are in /tmp/landing/home for anyone, a line each: its state (ready,
 * fetching, open, failed), where it is in the window (X Y WIDTH HEIGHT) and its name.
 * Usage: home */
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

#include "ui.h"

extern char **environ;

enum { MAX_TILES = 48, NARROW = 700, LINE = 512 };
enum { READY, FETCHING, OPEN, FAILED };

typedef struct {
  char key[8], name[96], what[96], package[48], command[256], link[40], note[160];
  char title[48]; /* its command opens a window of cher's, whose title begins so; none: it takes the page */
  int megabytes;
  int state, workspace;
  pid_t pid;
  double came, size; /* megabytes of the package being fetched */
  int x, y, width, height; /* where it was drawn, in the content */
} tile;

static ui_frame frame = {.width = 800, .height = 600, .scale = 1000};
static tile tiles[MAX_TILES];
static int tile_count, app_count, selected, hovered = -1, scroll, content_height;
static int keys_seen; /* a key came: the hints name keys */
static int sized; /* the screen's size is known, or was waited for: frames are drawn */
static char facts[160];
/* The one fetch at a time: amy's pid and its output. */
static pid_t fetch_pid;
static int fetch_fd = -1, fetching = -1, links_fd = -1;
static char fetch_text[LINE], links_text[4096];
static size_t fetch_length, links_length;

static int narrow(void) { return (int)frame.width * 1000 < NARROW * (int)frame.scale; }
static int px(int css) { return ui_px(&frame, css); }
static void write_state(void);

/* A field of a `|` separated line, copied; the rest of the line after it. */
static char *field(char *at, char *into, size_t room) {
  const size_t length = strcspn(at, "|\n");
  snprintf(into, room, "%.*s", (int)length, at);
  return at[length] == '|' ? at + length + 1 : at + length;
}

/* The tiles file: KEY|NAME|WHAT|PACKAGE|MEGABYTES|window TITLE or page|COMMAND, `-` for no package. */
static void read_apps(void) {
  char line[LINE], number[16], kind[64];
  FILE *file = fopen("/usr/share/landing/apps", "r");
  if (file == NULL) return perror("home: /usr/share/landing/apps");
  while (tile_count < MAX_TILES / 2 && fgets(line, sizeof(line), file) != NULL) {
    if (line[0] == '#' || line[0] == '\n') continue;
    tile *made = &tiles[tile_count++];
    char *at = field(line, made->key, sizeof(made->key));
    at = field(at, made->name, sizeof(made->name));
    at = field(at, made->what, sizeof(made->what));
    at = field(at, made->package, sizeof(made->package));
    at = field(at, number, sizeof(number));
    at = field(at, kind, sizeof(kind));
    field(at, made->command, sizeof(made->command));
    made->megabytes = atoi(number);
    if (strncmp(kind, "window ", 7) == 0) snprintf(made->title, sizeof(made->title), "%s", kind + 7);
  }
  fclose(file);
  app_count = tile_count;
}

static int installed(const tile *app) {
  char path[128];
  if (strcmp(app->package, "-") == 0) return 1;
  snprintf(path, sizeof(path), "/etc/dolly/files/%s", app->package);
  return access(path, F_OK) == 0;
}

/* A program with its output on a pipe, whose read end is returned in *OUTPUT (or none). */
static pid_t start(char *const argv[], int *output) {
  posix_spawn_file_actions_t actions;
  posix_spawn_file_actions_init(&actions);
  int ends[2] = {-1, -1};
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

/* ---- Drawing: the content from its top, moved up by `scroll`. ---- */

/* TEXT in lines of at most `width`, from (x, y); the y after the last. With `draw` 0, only measured. */
static int paragraph(int x, int y, int width, int size, const char *text, uint32_t colour, int draw) {
  char line[LINE] = "";
  const int advance = size + size / 2;
  for (const char *at = text; *at;) {
    const size_t word = strcspn(at, " ");
    char tried[LINE];
    snprintf(tried, sizeof(tried), "%s%s%.*s", line, line[0] ? " " : "", (int)word, at);
    if (line[0] && ui_text_width(size, tried) > width) {
      if (draw) ui_text(&frame, x, y - scroll, size, line, colour, 0);
      y += advance;
      snprintf(line, sizeof(line), "%.*s", (int)word, at);
    } else {
      snprintf(line, sizeof(line), "%s", tried);
    }
    at += word;
    while (*at == ' ') ++at;
  }
  if (line[0]) {
    if (draw) ui_text(&frame, x, y - scroll, size, line, colour, 0);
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
  else if (app->link[0]) snprintf(text, room, "a new tab ↗");
  else if (installed(app)) snprintf(text, room, "ready");
  else snprintf(text, room, "fetches %d MB once", app->megabytes);
}

static void draw_tile(int index) {
  const tile *app = &tiles[index];
  const int x = app->x, y = app->y - scroll, width = app->width, height = app->height, pad = px(12);
  const int lit = index == selected || index == hovered;
  ui_fill(&frame, x, y, width, height, lit ? UI_RAISED : UI_BACKGROUND);
  ui_border(&frame, x, y, width, height, px(1) > 0 ? px(1) : 1, index == selected ? UI_ACCENT : UI_QUIET);
  int name_x = x + pad;
  if (app->key[0] && keys_seen) {
    const int box = px(22);
    ui_fill(&frame, name_x, y + pad, box, box, UI_ACCENT);
    ui_text(&frame, name_x + (box - ui_text_width(px(15), app->key)) / 2, y + pad + px(3), px(15), app->key, UI_INK, 0);
    name_x += box + px(8);
  }
  char status[160];
  uint32_t colour;
  status_of(app, status, sizeof(status), &colour);
  const int foot = y + height - pad - px(15);
  ui_text(&frame, x + pad, foot, px(13), status, colour, width - 2 * pad);
  /* A link's text is the page's, as long as the page made it: in lines. */
  if (app->link[0]) {
    paragraph(x + pad, app->y + pad, width - 2 * pad, px(15), app->name, UI_ACCENT, 1);
    return;
  }
  ui_text(&frame, name_x, y + pad, px(20), app->name, UI_ACCENT, x + width - pad - name_x);
  paragraph(x + pad, app->y + pad + px(32), width - 2 * pad, px(13), app->what, UI_SOFT, 1);
  if (app->state == FETCHING && app->size > 0) {
    const int bar = px(3), full = width - 2 * pad;
    ui_fill(&frame, x + pad, y + height - bar - px(4), full, bar, UI_SUNKEN);
    ui_fill(&frame, x + pad, y + height - bar - px(4), (int)(full * (app->came / app->size)), bar, UI_ACCENT);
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

static int facts_top;

static void draw_facts(void) {
  const int margin = px(narrow() ? 14 : 28), width = (int)frame.width - 2 * margin;
  const int bottom = paragraph(margin, facts_top, width, px(13), facts, UI_QUIET, 0);
  ui_fill(&frame, 0, facts_top - scroll, (int)frame.width, bottom - facts_top, UI_BACKGROUND);
  paragraph(margin, facts_top, width, px(13), facts, UI_QUIET, 1);
}

/* Everything, laid out for the frame's width: the words, the tiles in columns, the links, the facts. */
static void draw(void) {
  const int margin = px(narrow() ? 14 : 28), gap = px(narrow() ? 10 : 14), width = (int)frame.width - 2 * margin;
  ui_fill(&frame, 0, 0, (int)frame.width, (int)frame.height, UI_BACKGROUND);
  int y = margin;
  ui_text(&frame, margin, y - scroll, px(34), "DOLLY", UI_ACCENT, 0);
  y += px(48);
  y = paragraph(margin, y, width < px(760) ? width : px(760), px(16),
                "A small computer, running in this page. Nothing is installed on your device and no server runs "
                "it: the page's files are the whole system.", UI_TEXT, 1);
  y = paragraph(margin, y + px(4), width < px(760) ? width : px(760), px(16),
                "Pick something. It is fetched once, then starts.", UI_SOFT, 1) + px(14);
  int columns = (width + gap) / (px(narrow() ? 150 : 220) + gap);
  if (columns < 1) columns = 1;
  if (columns > 4) columns = 4;
  const int tile_width = (width - gap * (columns - 1)) / columns, tile_height = px(narrow() ? 136 : 118);
  for (int i = 0; i < app_count; ++i) {
    tiles[i].x = margin + i % columns * (tile_width + gap), tiles[i].y = y + i / columns * (tile_height + gap);
    tiles[i].width = tile_width, tiles[i].height = tile_height;
    draw_tile(i);
  }
  y += (app_count + columns - 1) / columns * (tile_height + gap) + px(10);
  if (tile_count > app_count) {
    ui_text(&frame, margin, y - scroll, px(13), "MORE", UI_QUIET, 0);
    y += px(24);
    const int link_height = px(92);
    for (int i = app_count; i < tile_count; ++i) {
      const int at = i - app_count;
      tiles[i].x = margin + at % columns * (tile_width + gap), tiles[i].y = y + at / columns * (link_height + gap);
      tiles[i].width = tile_width, tiles[i].height = link_height;
      draw_tile(i);
    }
    y += (tile_count - app_count + columns - 1) / columns * (link_height + gap) + px(10);
  }
  facts_top = y;
  draw_facts();
  y = paragraph(margin, y, width, px(13), facts, UI_QUIET, 0) + px(4);
  y = paragraph(margin, y, width, px(13),
                keys_seen ? "Keys: a tile's letter opens it; arrows and Enter too. ` then a key reaches the windows: ` shows which."
                          : "Tap or click a tile. The bar at the top leads to what is open.", UI_QUIET, 1);
  content_height = y + margin;
  ui_show(&frame);
  write_state();
}

static void write_state(void) {
  static const char *const states[] = {"ready", "fetching", "open", "failed"};
  mkdir("/tmp/landing", 0755);
  FILE *file = fopen("/tmp/landing/home.new", "w");
  if (file == NULL) return;
  for (int i = 0; i < tile_count; ++i)
    fprintf(file, "%s %d %d %d %d %s\n", states[tiles[i].state], tiles[i].x, tiles[i].y - scroll, tiles[i].width, tiles[i].height, tiles[i].name);
  fclose(file);
  rename("/tmp/landing/home.new", "/tmp/landing/home");
}

static void show_tile(int index) {
  if (index < 0) return;
  draw_tile(index);
  ui_show(&frame);
  write_state();
}

/* ---- What a tile does. ---- */

static void write_tabs(void) {
  mkdir("/tmp/landing", 0755);
  FILE *file = fopen("/tmp/landing/tabs", "w");
  if (file == NULL) return;
  for (int i = 0; i < app_count; ++i)
    if (tiles[i].workspace > 0) fprintf(file, "%d %s\n", tiles[i].workspace, tiles[i].name);
  fclose(file);
}

static void go(int workspace) {
  char command[32];
  snprintf(command, sizeof(command), "workspace %d", workspace);
  ui_cher_tell(command);
}

/* The workspace shown, and the tile's window to open there whichever workspace is shown by then. */
static void go_for(const tile *app) {
  char command[128];
  snprintf(command, sizeof(command), "place %s %d\nworkspace %d", app->title, app->workspace, app->workspace);
  ui_cher_tell(command);
}

/* The lowest workspace above home's that neither a tile nor a window has. */
static int free_workspace(void) {
  ui_cher cher;
  ui_cher_read(&cher);
  for (int number = 2;; ++number) {
    int taken = 0;
    for (int i = 0; i < app_count; ++i) taken |= tiles[i].workspace == number;
    for (int i = 0; i < cher.count; ++i) taken |= cher.spaces[i] == number;
    if (!taken) return number;
  }
}

static void fail(tile *app, const char *why) {
  app->state = FAILED;
  snprintf(app->note, sizeof(app->note), "%s", why);
}

static void run(int index) {
  tile *app = &tiles[index];
  char *argv[] = {"/bin/sh", "-c", app->command, NULL};
  if (app->title[0]) {
    app->workspace = free_workspace();
    write_tabs();
    go_for(app);
  }
  app->pid = start(argv, NULL);
  if (app->pid < 0) {
    fail(app, "it did not start");
    app->workspace = 0;
    write_tabs();
    go(1);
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
  char *argv[] = {"/bin/amy", "install", "--progress", app->package, NULL};
  fetch_pid = start(argv, &fetch_fd);
  if (fetch_pid < 0) return fail(app, "amy did not start"), show_tile(index);
  fetching = index, fetch_length = 0;
  app->state = FETCHING, app->came = app->size = 0, app->note[0] = 0;
  show_tile(index);
}

static void activate(int index) {
  tile *app = &tiles[index];
  if (app->link[0]) {
    char *argv[] = {"/usr/bin/href", app->link, NULL};
    start(argv, NULL);
  } else if (app->state == OPEN && app->title[0]) {
    go(app->workspace);
  } else if (app->state == READY || app->state == FAILED) {
    app->state = READY;
    if (installed(app)) run(index);
    else fetch(index);
  }
}

/* amy's words so far: the megabytes of the package coming, or its last line. */
static void fetch_progress(void) {
  tile *app = &tiles[fetching];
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
    fetch_length = kept;
  }
  show_tile(fetching);
}

static void fetch_ended(void) {
  const int index = fetching;
  tile *app = &tiles[index];
  int status = 0;
  close(fetch_fd);
  waitpid(fetch_pid, &status, 0);
  fetch_fd = -1, fetching = -1;
  app->size = 0;
  if (WIFEXITED(status) && WEXITSTATUS(status) == 0 && installed(app)) {
    app->state = READY;
    run(index);
  } else {
    app->state = FAILED;
    if (app->note[0] == 0) snprintf(app->note, sizeof(app->note), "it could not be fetched");
    show_tile(index);
  }
}

/* The page's links, as href lists them: a tile each, the demo videos first. */
static void links_ended(void) {
  close(links_fd);
  links_fd = -1;
  for (int pass = 0; pass < 2; ++pass) {
    for (char *line = links_text; *line && tile_count < MAX_TILES;) {
      const size_t length = strcspn(line, "\n"), name = strcspn(line, "\t\n");
      const int videos = name == 6 && strncmp(line, "videos", 6) == 0;
      if (line[name] == '\t' && name < sizeof(tiles[0].link) && videos == (pass == 0)) {
        tile *made = &tiles[tile_count++];
        snprintf(made->link, sizeof(made->link), "%.*s", (int)name, line);
        snprintf(made->name, sizeof(made->name), "%.*s", (int)(length - name - 1), line + name + 1);
      }
      line += length + (line[length] == '\n');
    }
  }
  if (sized) draw();
}

/* The programs that ended: a window's workspace is left for home, a tile is ready again. */
static void reap(void) {
  int status;
  for (pid_t pid; (pid = waitpid(-1, &status, WNOHANG)) > 0;) {
    for (int i = 0; i < app_count; ++i) {
      tile *app = &tiles[i];
      if (app->pid != pid || app->state != OPEN) continue;
      const int workspace = app->workspace;
      app->pid = 0, app->workspace = 0, app->state = READY;
      if (workspace > 0) {
        ui_cher cher;
        ui_cher_read(&cher);
        write_tabs();
        if (cher.shown == workspace) go(1);
      }
      show_tile(i);
    }
  }
}

static int page_taken(void) {
  for (int i = 0; i < app_count; ++i)
    if (tiles[i].state == OPEN && !tiles[i].title[0]) return 1;
  return 0;
}

/* ---- Input. ---- */

static int tile_at(int x, int y) {
  y += scroll;
  for (int i = 0; i < tile_count; ++i)
    if (x >= tiles[i].x && x < tiles[i].x + tiles[i].width && y >= tiles[i].y && y < tiles[i].y + tiles[i].height) return i;
  return -1;
}

static void scroll_to(int wanted) {
  const int most = content_height > (int)frame.height ? content_height - (int)frame.height : 0;
  if (wanted > most) wanted = most;
  if (wanted < 0) wanted = 0;
  if (wanted == scroll) return;
  scroll = wanted;
  draw();
}

static void select_tile(int index) {
  if (index < 0 || index >= tile_count || index == selected) return;
  const int before = selected;
  selected = index;
  if (tiles[index].y < scroll) scroll_to(tiles[index].y - px(14));
  else if (tiles[index].y + tiles[index].height > scroll + (int)frame.height) scroll_to(tiles[index].y + tiles[index].height + px(14) - (int)frame.height);
  draw_tile(before);
  show_tile(index);
}

/* The tile beside the selected one: the nearest whose middle lies that way. */
static void move(int dx, int dy) {
  const tile *from = &tiles[selected];
  const int fx = from->x + from->width / 2, fy = from->y + from->height / 2;
  int best = -1;
  long best_distance = 0;
  for (int i = 0; i < tile_count; ++i) {
    const int x = tiles[i].x + tiles[i].width / 2, y = tiles[i].y + tiles[i].height / 2;
    if (i == selected || (dx && ((x - fx) * dx <= 0 || y != fy)) || (dy && (y - fy) * dy <= 0)) continue;
    const long distance = labs((long)(x - fx)) + 4 * labs((long)(y - fy));
    if (best < 0 || distance < best_distance) best = i, best_distance = distance;
  }
  select_tile(best);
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
  else if (strcmp(name, "Enter") == 0 || strcmp(name, " ") == 0) activate(selected);
  else
    for (int i = 0; i < app_count; ++i)
      if (strcmp(tiles[i].key, name) == 0) select_tile(i), activate(i);
}

int main(void) {
  read_apps();
  if (tina_window_open(&frame.window, "home", frame.width, frame.height) != 0) return perror("home: new window"), 1;
  tina_window_command(&frame.window, "fill 1");
  if (ui_font_open() != 0) fputs("home: no font: the tiles go without words\n", stderr);
  char *list[] = {"/usr/bin/href", NULL};
  if (start(list, &links_fd) < 0) links_fd = -1;
  read_facts();
  int pressed = -1, down = 0, press_y = 0, press_scroll = 0, dragging = 0;
  for (;;) {
    struct pollfd ready[3] = {{.fd = frame.window.events, .events = POLLIN}, {.fd = fetch_fd, .events = POLLIN}, {.fd = links_fd, .events = POLLIN}};
    /* The first frame waits a moment for the screen's size and scale, which cher sends a full window. */
    const int polled = poll(ready, 3, sized ? 250 : 100);
    if (!sized && polled <= 0) sized = 1, ui_resize(&frame, frame.width, frame.height), draw();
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
    /* Nothing is drawn under an application that has the page: cher then has nothing to show. */
    if (sized && !page_taken() && read_facts()) draw_facts(), ui_show(&frame);
    if (!ready[0].revents) continue;
    tina_record records[32];
    const int got = tina_window_read(&frame.window, records, 32);
    if (got < 0) break;
    for (int i = 0; i < got; ++i) {
      const tina_record *record = &records[i];
      if (record->type == DOLLY_ARETHA_RESIZE && record->x > 0 && record->y > 0) {
        if (record->a > 0) frame.scale = record->a;
        sized = 1;
        ui_resize(&frame, (uint32_t)record->x, (uint32_t)record->y);
        draw();
        scroll_to(scroll);
      } else if (record->type == DOLLY_ARETHA_KEY && record->action != DOLLY_ARETHA_RELEASE) {
        key(record);
      } else if (record->type == DOLLY_ARETHA_SCROLL) {
        /* Lines and pages as so many pixels; a pixel's are thousandths. */
        const int unit = record->action == 0 ? 1 : record->action == 1 ? px(40) : (int)frame.height;
        scroll_to(scroll + (int)((long long)record->y * unit / 1000));
      } else if (record->type == DOLLY_ARETHA_POINTER && record->action == DOLLY_ARETHA_PRESS) {
        pressed = tile_at(record->x, record->y), down = 1, press_y = record->y, press_scroll = scroll, dragging = 0;
      } else if (record->type == DOLLY_ARETHA_POINTER && record->action == DOLLY_ARETHA_MOVE) {
        /* A press that moves far is a scroll, not a tap: a finger's drag, or the mouse's. */
        if (down && abs(record->y - press_y) > px(10)) dragging = 1;
        if (dragging) scroll_to(press_scroll + press_y - record->y);
        const int over = dragging ? -1 : tile_at(record->x, record->y);
        if (over != hovered && !down) {
          const int before = hovered;
          hovered = over;
          if (before >= 0) draw_tile(before);
          if (over >= 0) draw_tile(over);
          ui_show(&frame);
        }
      } else if (record->type == DOLLY_ARETHA_POINTER && record->action == DOLLY_ARETHA_RELEASE) {
        const int over = tile_at(record->x, record->y);
        if (!dragging && pressed >= 0 && pressed == over) select_tile(over), activate(over);
        pressed = -1, down = 0, dragging = 0;
      }
    }
  }
  return 0;
}
