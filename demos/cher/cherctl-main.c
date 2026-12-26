/* cherctl: cher's windows from the command line, for a shell, a script or an agent. It lists them,
 * opens a program as /usr/share/cher/apps says, shows and closes a window, writes a window's pixels
 * as a PNG and sends it a click, text or a key (its records, as cher writes them). Usage: usage(). */
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <signal.h>
#include <spawn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>
#include <zlib.h>

#include "cherctl.h"
#include "tina.h"

extern char **environ;

enum { LINE = 512, SHOT = 1280, OPEN_MS = 120000, DRAW_MS = 5000 };

static const char usage[] =
    "usage: cherctl list               the windows: ID WORKSPACE FLAGS X Y WIDTH HEIGHT NAME\n"
    "       cherctl apps               the programs it opens: PACKAGE STATE KIND, STATE installed or the\n"
    "                                  megabytes to fetch, KIND window or page (it takes the whole page)\n"
    "       cherctl needs PACKAGE      the packages the program lacks here, for amy install\n"
    "       cherctl open [--beside TITLE] PACKAGE [FILE|URL]\n"
    "                                  opens the program, on a workspace of its own, or with --beside in\n"
    "                                  the right half of the screen, the window whose title begins with\n"
    "                                  TITLE in the left until it closes; prints its window's ID once it\n"
    "                                  has drawn, after 5 seconds \"ID has drawn nothing yet\", or page\n"
    "       cherctl show ID            the window shown and focused\n"
    "       cherctl close ID           the window asked to close, as its close button does\n"
    "       cherctl look ID FILE.png   its pixels, at most 1280 a side; prints WIDTH HEIGHT\n"
    "       cherctl click ID X Y [2]   a click (2: a double click) at a point of that picture\n"
    "       cherctl type ID TEXT       text typed into it\n"
    "       cherctl key ID KEY         a key as a browser names it, after C- A- S-: Enter, C-s\n";

static int fail(const char *what, const char *why) {
  fprintf(stderr, "cherctl: %s: %s\n", what, why);
  return 1;
}

/* ---- The programs. ---- */

typedef struct {
  char package[48], install[200], kind[64], command[256];
  int megabytes;
} app;

static char *field(char *at, char *into, size_t room) {
  const size_t length = strcspn(at, "|\n");
  snprintf(into, room, "%.*s", (int)length, at);
  return at[length] == '|' ? at + length + 1 : at + length;
}

/* The next program of the list; 0 at its end. A program that takes the page, and is an X client
 * where a server is named (`page x`), opens in an X server's window. */
static int next_app(FILE *file, app *into) {
  char line[LINE], number[16];
  while (fgets(line, sizeof(line), file) != NULL) {
    if (line[0] == '#' || line[0] == '\n') continue;
    char *at = field(line, into->package, sizeof(into->package));
    at = field(at, into->install, sizeof(into->install));
    at = field(at, number, sizeof(number));
    at = field(at, into->kind, sizeof(into->kind));
    field(at, into->command, sizeof(into->command));
    into->megabytes = atoi(number);
    if (strcmp(into->kind, "page x") == 0) {
      char command[sizeof(into->command)];
      snprintf(command, sizeof(command), "/usr/share/cher/run x %.200s", into->command);
      strcpy(into->command, command);
      strcpy(into->kind, "window X");
      strncat(into->install, " xorg-server xdotool", sizeof(into->install) - strlen(into->install) - 1);
      into->megabytes += 12;
    }
    return 1;
  }
  return 0;
}

/* The packages the session lacks, a blank before each, or "" for none. */
static void lacking(const app *of, char *into, size_t room) {
  char path[256];
  into[0] = 0;
  if (strcmp(of->install, "-") == 0) return;
  for (const char *at = of->install; *at;) {
    const size_t length = strcspn(at, " ");
    snprintf(path, sizeof(path), "/etc/dolly/files/%.*s", (int)length, at);
    if (length && access(path, F_OK) != 0) snprintf(into + strlen(into), room - strlen(into), " %.*s", (int)length, at);
    at += length;
    while (*at == ' ') ++at;
  }
}

static int find_app(const char *package, app *into) {
  FILE *file = fopen("/usr/share/cher/apps", "r");
  if (file == NULL) return 0;
  int found = 0;
  while (!found && next_app(file, into)) found = strcmp(into->package, package) == 0;
  fclose(file);
  return found;
}

/* The name people know the program by, in amy's categories ("PACKAGE | NAME"), else its package's. */
static void name_of(const char *package, char *into, size_t room) {
  char line[LINE], listed[64];
  snprintf(into, room, "%s", package);
  FILE *file = fopen("/usr/share/amy-categories/categories", "r");
  if (file == NULL) return;
  while (fgets(line, sizeof(line), file) != NULL) {
    int at = 0;
    if (sscanf(line, "%63s | %n", listed, &at) != 1 || at == 0 || strcmp(listed, package) != 0) continue;
    size_t length = strcspn(line + at, "|\n");
    while (length > 0 && line[at + length - 1] == ' ') --length;
    snprintf(into, room, "%.*s", (int)length, line + at);
    break;
  }
  fclose(file);
}

static int list_apps(void) {
  app each;
  char lacks[240], state[24];
  FILE *file = fopen("/usr/share/cher/apps", "r");
  if (file == NULL) return fail("/usr/share/cher/apps", strerror(errno));
  while (next_app(file, &each)) {
    lacking(&each, lacks, sizeof(lacks));
    snprintf(state, sizeof(state), "%d", each.megabytes);
    printf("%s %s %s\n", each.package, lacks[0] ? state : "installed", strncmp(each.kind, "window ", 7) == 0 ? "window" : "page");
  }
  fclose(file);
  return 0;
}

/* ---- Opening one. ---- */

static const cher_window *window_titled(const cher_state *state, const char *title) {
  for (int i = 0; i < state->window_count; ++i)
    if (strncmp(state->windows[i].title, title, strlen(title)) == 0) return &state->windows[i];
  return NULL;
}

static const cher_window *window_of(const cher_state *state, unsigned long id) {
  for (int i = 0; i < state->window_count; ++i)
    if (state->windows[i].id == id) return &state->windows[i];
  return NULL;
}

/* The neighbour in the left half and the window in the right one, whatever is shown meanwhile. */
static void side_by_side(const char *beside, unsigned long id) {
  cher_state state;
  char command[160];
  cher_read(&state);
  const cher_window *left = window_titled(&state, beside);
  if (left == NULL) return;
  char first[32] = "";
  if (!cher_flag(left, "focused")) snprintf(first, sizeof(first), "window %lu\n", left->id);
  snprintf(command, sizeof(command), "%salign left\nwindow %lu\nalign right", first, id);
  cher_tell(command);
}

/* The neighbour the whole screen again, once nothing else is shown over its workspace; what the
 * person has gone to meanwhile stays shown. */
static void alone_again(const char *beside) {
  cher_state state;
  char command[96], back[24] = "";
  cher_read(&state);
  const cher_window *left = window_titled(&state, beside);
  if (left == NULL || cher_flag(left, "full")) return;
  for (int i = 0; i < state.window_count; ++i)
    if (state.windows[i].workspace == left->workspace && state.windows[i].id != left->id && !cher_flag(&state.windows[i], "minimized")) return;
  if (state.shown != left->workspace) snprintf(back, sizeof(back), "\nworkspace %d", state.shown);
  if (state.shown == left->workspace && cher_flag(left, "focused")) snprintf(command, sizeof(command), "fullscreen");
  else snprintf(command, sizeof(command), "window %lu\nfullscreen%s", left->id, back);
  cher_tell(command);
}

/* The size and scale for a program that sizes its own screen (an X server): the room it gets. */
static void set_room(const cher_state *state, const char *beside) {
  char text[32];
  unsigned scale = 1000;
  FILE *file = fopen("/tmp/cher/scale", "r");
  if (file != NULL) {
    if (fscanf(file, "%u", &scale) != 1) scale = 1000;
    fclose(file);
  }
  snprintf(text, sizeof(text), "%u", scale < 1500 ? 1 : (scale + 500) / 1000);
  setenv("CHER_SCALE", text, 1);
  /* The screen under the bar: as far as the windows reach. */
  int width = 0, height = 0, top = INT_MAX;
  for (int i = 0; i < state->window_count; ++i) {
    const cher_window *window = &state->windows[i];
    if (window->x + window->width > width) width = window->x + window->width;
    if (window->y + window->height > height) height = window->y + window->height;
    if (window->y < top) top = window->y;
  }
  if (width == 0) width = 1024, height = 700, top = 0;
  height -= top;
  /* Half the screen has a frame: cher's title bar and border take 26 points of its height and 2 of its width. */
  if (beside != NULL) width = width / 2 - 2 * (int)scale / 1000, height -= 26 * (int)scale / 1000;
  snprintf(text, sizeof(text), "%dx%d", width, height);
  setenv("CHER_SIZE", text, 1);
}

static void last_line(const char *path, char *into, size_t room) {
  char line[LINE];
  into[0] = 0;
  FILE *file = fopen(path, "r");
  if (file == NULL) return;
  while (fgets(line, sizeof(line), file) != NULL) {
    line[strcspn(line, "\n")] = 0;
    if (line[0]) snprintf(into, room, "%s", line);
  }
  fclose(file);
}

/* The window's own size, from its state line. */
static int size_of(const char *id, int *width, int *height, unsigned long long *surface) {
  char path[64], line[DOLLY_ARETHA_STATE_SIZE + 1], cursor[64];
  int fill;
  snprintf(path, sizeof(path), "/dev/win/%.20s/ctl", id);
  FILE *file = fopen(path, "r");
  const int read = file != NULL && fgets(line, sizeof(line), file) != NULL;
  if (file != NULL) fclose(file);
  return read && sscanf(line, "%*u %d %d %d %63s %llu", width, height, &fill, cursor, surface) == 5 && *width > 0 && *height > 0;
}

/* Whether the window's picture is one colour all over: black, or the ground an X server gave a window whose program has
 * drawn nothing yet; or it is gone. One drawn on the GPU has no pixels here, and has drawn. */
static int is_blank(unsigned long id) {
  char path[64];
  uint32_t row[4096], first = 0;
  int width, height;
  unsigned long long surface;
  snprintf(path, sizeof(path), "%lu", id);
  if (size_of(path, &width, &height, &surface) && surface != 0) return 0;
  snprintf(path, sizeof(path), "/dev/win/%lu/frame", id);
  const int frame = open(path, O_RDONLY);
  if (frame < 0) return 1;
  int blank = 1;
  ssize_t got;
  for (off_t at = 0; blank && (got = pread(frame, row, sizeof(row), at)) >= (ssize_t)sizeof(row[0]); at += got) {
    if (at == 0) first = row[0];
    for (size_t i = 0; blank && i < (size_t)got / sizeof(row[0]); ++i) blank = row[i] == first;
  }
  close(frame);
  return blank;
}

/* The program run and its window looked after until it ends, in a process of its own that outlives
 * `cherctl open`: that reads the window's ID, or why there is none, from this one's output. */
static int look_after(const char *package, const char *beside, const char *file) {
  app of;
  cher_state state;
  char log[96], script[640], text[LINE], name[64];
  if (!find_app(package, &of)) return 1;
  const int windowed = strncmp(of.kind, "window ", 7) == 0;
  cher_read(&state);
  const cher_window *left = beside != NULL ? window_titled(&state, beside) : NULL;
  /* A tall screen, a phone's, has no room for two. */
  if (left == NULL || state.framed || (cher_flag(left, "full") && left->width < left->height)) beside = NULL;
  set_room(&state, beside);
  if (windowed) setenv(DOLLY_ARETHA_SPACE_VARIABLE, DOLLY_ARETHA_ROOT, 1);
  else unsetenv(DOLLY_ARETHA_SPACE_VARIABLE);
  mkdir("/tmp/cher", 0755);
  mkdir("/tmp/cher/log", 0755);
  snprintf(log, sizeof(log), "/tmp/cher/log/%s", package);
  /* One that takes the page is started by cher, whose environment knows nothing of a package installed since. */
  snprintf(script, sizeof(script), "%s%s \"$@\"", windowed ? "" : "path=$PATH; eval \"$(amy env 2> /dev/null)\"; export PATH=\"$path:$PATH\"; ", of.command);
  name_of(package, name, sizeof(name));
  /* An X server's window comes before its client's: the run command says when that is there. */
  const int client = strncmp(of.command, "/usr/share/cher/run x ", 22) == 0;
  char ready[64];
  snprintf(ready, sizeof(ready), "/tmp/cher/ready.%d", (int)getpid());
  unlink(ready);
  setenv("CHER_READY", ready, 1);
  const int handle = windowed ? cher_window_open(of.kind + 7, name, beside != NULL ? left->workspace : 0) : 0;
  char *argv[] = {"/bin/sh", "-c", script, "cherctl", (char *)file, NULL};
  posix_spawn_file_actions_t actions;
  posix_spawn_file_actions_init(&actions);
  posix_spawn_file_actions_addopen(&actions, 1, log, O_WRONLY | O_CREAT | O_TRUNC, 0644);
  posix_spawn_file_actions_adddup2(&actions, 1, 2);
  pid_t pid;
  const int error = posix_spawn(&pid, argv[0], &actions, NULL, argv, environ);
  posix_spawn_file_actions_destroy(&actions);
  if (error) {
    printf("no %s\n", strerror(error));
    if (windowed) cher_window_closed(handle);
    return 1;
  }
  const char *beside_placed = NULL; /* placed already, the neighbour to give the screen back to */
  int status = 0, ended = 0, told = 0, came = 0;
  for (int waited = 0; !ended && !told; waited += 50) {
    usleep(50000);
    ended = waitpid(pid, &status, WNOHANG) == pid;
    if (!windowed) {
      /* A second without an error: it has the page. */
      if (!ended && waited >= 1000) printf("page\n"), told = 1;
      continue;
    }
    if (ended) break;
    cher_read(&state);
    const unsigned long id = cher_window_id(handle, &state);
    if (id > 0) {
      if (beside != NULL) side_by_side(beside, id), beside_placed = beside, beside = NULL;
      if (client && access(ready, F_OK) != 0 && waited < OPEN_MS) continue;
      /* Open is drawn: a program may end after its window came, one that draws on a GPU where there is none. */
      if (came == 0) came = waited;
      const int blank = is_blank(id);
      if (blank && waited - came < DRAW_MS) continue;
      printf("%lu%s\n", id, blank ? " has drawn nothing yet" : ""), told = 1;
    } else if (waited >= OPEN_MS) {
      printf("no window came in %d seconds; it runs on, its output in %s\n", OPEN_MS / 1000, log), told = 1;
    }
  }
  if (!told) {
    last_line(log, text, sizeof(text));
    printf("no it ended with status %d: %s\n", WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status), text);
  }
  fflush(stdout);
  close(1);
  if (!ended) waitpid(pid, &status, 0);
  unlink(ready);
  if (windowed) cher_window_closed(handle);
  if (beside_placed != NULL) {
    /* cher takes the window from its state as it goes. */
    usleep(200000);
    alone_again(beside_placed);
  }
  return 0;
}

/* A program that takes the page is looked after by a child of cher's, not of this process, which ends: the display
 * lets only one that descends from the page's holder take it. The answer comes in a file. */
static void open_over_cher(const char *package, const char *file, char *answer, size_t room) {
  char path[64], command[2 * PATH_MAX];
  snprintf(path, sizeof(path), "/tmp/cher/answer.%d", (int)getpid());
  unlink(path);
  size_t length = (size_t)snprintf(command, sizeof(command), "run cherctl -look-after '%s' ''", package);
  if (file != NULL) {
    length += (size_t)snprintf(command + length, sizeof(command) - length, " '");
    for (; *file && length < sizeof(command) - 128; ++file) length += (size_t)snprintf(command + length, sizeof(command) - length, *file == '\'' ? "'\\''" : "%c", *file);
    length += (size_t)snprintf(command + length, sizeof(command) - length, "'");
  }
  snprintf(command + length, sizeof(command) - length, " < /dev/null > %s 2> /dev/null", path);
  cher_tell(command);
  for (int waited = 0; waited < 30000 && strchr(answer, '\n') == NULL; waited += 50) {
    usleep(50000);
    FILE *said = fopen(path, "r");
    if (said == NULL) continue;
    answer[fread(answer, 1, room - 1, said)] = 0;
    fclose(said);
  }
  unlink(path);
}

static int answered(const char *package, char *answer) {
  answer[strcspn(answer, "\n")] = 0;
  if (answer[0] == 0) return fail(package, "it did not start");
  if (strncmp(answer, "no ", 3) == 0) return fail(package, answer + 3);
  puts(answer);
  return 0;
}

static int open_program(const char *package, const char *beside, const char *file) {
  app of;
  char lacks[240], path[PATH_MAX], answer[LINE] = "";
  if (!find_app(package, &of)) return fail(package, "not a program cherctl opens (cherctl apps lists them)");
  lacking(&of, lacks, sizeof(lacks));
  if (lacks[0]) return fprintf(stderr, "cherctl: %s needs: amy install%s\n", package, lacks), 3;
  /* The program starts in another directory: a file is named whole. */
  if (file != NULL && strstr(file, "://") == NULL) {
    if (realpath(file, path) == NULL) return fail(file, strerror(errno));
    file = path;
  }
  if (strncmp(of.kind, "window ", 7) != 0 && access("/tmp/cher/pid", F_OK) == 0) {
    open_over_cher(package, file, answer, sizeof(answer));
    return answered(package, answer);
  }
  int ends[2];
  if (pipe(ends) != 0) return fail("pipe", strerror(errno));
  posix_spawn_file_actions_t actions;
  posix_spawn_file_actions_init(&actions);
  posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0);
  posix_spawn_file_actions_adddup2(&actions, ends[1], 1);
  posix_spawn_file_actions_addopen(&actions, 2, "/dev/null", O_WRONLY, 0);
  posix_spawn_file_actions_addclose(&actions, ends[0]);
  posix_spawn_file_actions_addclose(&actions, ends[1]);
  char *argv[] = {"/usr/bin/cherctl", "-look-after", (char *)package, beside != NULL ? (char *)beside : "", (char *)file, NULL};
  pid_t pid;
  const int error = posix_spawn(&pid, argv[0], &actions, NULL, argv, environ);
  close(ends[1]);
  if (error) return fail(package, strerror(error));
  size_t length = 0;
  for (ssize_t got; length < sizeof(answer) - 1 && (got = read(ends[0], answer + length, sizeof(answer) - 1 - length)) > 0;) length += (size_t)got;
  answer[length] = 0;
  return answered(package, answer);
}

/* ---- A window's pixels and records. ---- */

static int list(void) {
  cher_state state;
  const char *names[CHER_WINDOWS];
  cher_read(&state);
  cher_names(&state, names);
  for (int i = 0; i < state.window_count; ++i) {
    const cher_window *window = &state.windows[i];
    printf("%lu %d %s %d %d %d %d %s\n", window->id, window->workspace, window->flags, window->x, window->y, window->width, window->height,
           names[i] != NULL ? names[i] : window->title);
  }
  return 0;
}

/* A picture's pixel is this many of the window's, at most SHOT a side. */
static double shrink(int width, int height) {
  const int longest = width > height ? width : height;
  return longest > SHOT ? (double)longest / SHOT : 1;
}

static void chunk(FILE *out, const char *type, const unsigned char *data, uint32_t length) {
  const uint32_t check = (uint32_t)crc32(crc32(0, (const Bytef *)type, 4), data, length);
  const unsigned char size[4] = {length >> 24, length >> 16, length >> 8, length}, end[4] = {check >> 24, check >> 16, check >> 8, check};
  fwrite(size, 1, 4, out), fwrite(type, 1, 4, out), fwrite(data, 1, length, out), fwrite(end, 1, 4, out);
}

static int look(const char *id, const char *path) {
  int width, height;
  unsigned long long surface;
  if (!size_of(id, &width, &height, &surface)) return fail(id, "no such window");
  if (surface != 0) return fail(id, "its pixels are on the GPU, where only cher reads them");
  char name[64];
  snprintf(name, sizeof(name), "/dev/win/%.20s/frame", id);
  const int frame = open(name, O_RDONLY);
  const size_t stride = (size_t)width * 4;
  const double step = shrink(width, height);
  const int across = (int)(width / step), down = (int)(height / step);
  const size_t row = 1 + (size_t)across * 3;
  unsigned char *pixels = malloc(stride * (size_t)height), *rows = malloc(row * (size_t)down);
  uLongf packed = compressBound(row * (size_t)down);
  unsigned char *compressed = malloc(packed);
  if (frame < 0 || pixels == NULL || rows == NULL || compressed == NULL) return fail(id, strerror(errno));
  size_t got = 0;
  for (ssize_t part; got < stride * (size_t)height && (part = pread(frame, pixels + got, stride * (size_t)height - got, (off_t)got)) > 0;) got += (size_t)part;
  close(frame);
  memset(pixels + got, 0, stride * (size_t)height - got);
  /* Each pixel the mean of the window's it stands for. */
  for (int y = 0; y < down; ++y) {
    unsigned char *out = rows + (size_t)y * row;
    *out++ = 0;
    const int top = (int)(y * step), bottom = (int)((y + 1) * step) > top ? (int)((y + 1) * step) : top + 1;
    for (int x = 0; x < across; ++x) {
      const int left = (int)(x * step), right = (int)((x + 1) * step) > left ? (int)((x + 1) * step) : left + 1;
      unsigned sum[3] = {0, 0, 0}, count = 0;
      for (int from_y = top; from_y < bottom && from_y < height; ++from_y)
        for (int from_x = left; from_x < right && from_x < width; ++from_x, ++count)
          for (int c = 0; c < 3; ++c) sum[c] += pixels[(size_t)from_y * stride + (size_t)from_x * 4 + (size_t)c];
      for (int c = 0; c < 3; ++c) *out++ = (unsigned char)(count ? sum[c] / count : 0);
    }
  }
  if (compress2(compressed, &packed, rows, row * (size_t)down, 6) != Z_OK) return fail(id, "zlib could not compress it");
  FILE *out = fopen(path, "wb");
  if (out == NULL) return fail(path, strerror(errno));
  const unsigned char header[13] = {across >> 24, across >> 16, across >> 8, across, down >> 24, down >> 16, down >> 8, down, 8, 2, 0, 0, 0};
  fwrite("\x89PNG\r\n\x1a\n", 1, 8, out);
  chunk(out, "IHDR", header, sizeof(header));
  chunk(out, "IDAT", compressed, (uint32_t)packed);
  chunk(out, "IEND", header, 0);
  if (fclose(out) != 0) return fail(path, strerror(errno));
  printf("%d %d\n", across, down);
  return 0;
}

static int send(const char *id, const tina_record *records, int count) {
  char path[64];
  snprintf(path, sizeof(path), "/dev/win/%.20s/events", id);
  const int events = open(path, O_WRONLY);
  if (events < 0) return fail(id, "no such window");
  int status = 0;
  for (int i = 0; i < count && status == 0; ++i)
    if (write(events, &records[i], sizeof(records[i])) != sizeof(records[i])) status = fail(id, strerror(errno));
  close(events);
  return status;
}

static int click(const char *id, int x, int y, int count) {
  int width, height;
  unsigned long long surface;
  if (!size_of(id, &width, &height, &surface)) return fail(id, "no such window");
  const double step = shrink(width, height);
  tina_record records[5];
  memset(records, 0, sizeof(records));
  for (int i = 0; i < 5; ++i) {
    records[i].type = DOLLY_ARETHA_POINTER, records[i].flags = DOLLY_ARETHA_PRIMARY;
    records[i].action = i == 0 ? DOLLY_ARETHA_MOVE : i % 2 ? DOLLY_ARETHA_PRESS : DOLLY_ARETHA_RELEASE;
    records[i].x = (int32_t)((x + 0.5) * step), records[i].y = (int32_t)((y + 0.5) * step);
  }
  /* A frame apart: a program that reads its events once a frame sees each. */
  for (int i = 0; i < 1 + 2 * count; ++i) {
    if (send(id, &records[i], 1) != 0) return 1;
    usleep(40000);
  }
  return 0;
}

static int stroke(const char *id, const char *key, const char *code, uint32_t action, uint32_t modifiers) {
  tina_record record;
  if (strlen(key) + strlen(code) > sizeof(record.data)) return fail(key, "no such key");
  memset(&record, 0, sizeof(record));
  record.type = DOLLY_ARETHA_KEY, record.action = action, record.modifiers = modifiers;
  record.key_length = (uint16_t)strlen(key), record.code_length = (uint16_t)strlen(code);
  memcpy(record.data, key, strlen(key));
  memcpy(record.data + strlen(key), code, strlen(code));
  const int status = send(id, &record, 1);
  usleep(40000);
  return status;
}

/* A key pressed and let go, its modifiers' keys held about it as a person's are (SDL follows those
 * keys, not the record's word): a browser's name of it, and of its place on a US keyboard. */
static int press(const char *id, const char *key, uint32_t modifiers) {
  static const struct { uint32_t bit; const char *key, *code; } held[] = {
      {DOLLY_ARETHA_CONTROL, "Control", "ControlLeft"}, {DOLLY_ARETHA_ALT, "Alt", "AltLeft"}, {DOLLY_ARETHA_SHIFT, "Shift", "ShiftLeft"}};
  char code[24];
  if (strlen(key) == 1 && ((key[0] | 32) >= 'a' && (key[0] | 32) <= 'z')) snprintf(code, sizeof(code), "Key%c", key[0] & ~32);
  else if (strlen(key) == 1 && key[0] >= '0' && key[0] <= '9') snprintf(code, sizeof(code), "Digit%c", key[0]);
  else snprintf(code, sizeof(code), "%s", strcmp(key, " ") == 0 ? "Space" : key);
  int status = 0;
  for (int i = 0; i < 3; ++i)
    if (modifiers & held[i].bit) status |= stroke(id, held[i].key, held[i].code, DOLLY_ARETHA_PRESS, modifiers);
  status |= stroke(id, key, code, DOLLY_ARETHA_PRESS, modifiers);
  status |= stroke(id, key, code, DOLLY_ARETHA_RELEASE, modifiers);
  for (int i = 2; i >= 0; --i)
    if (modifiers & held[i].bit) status |= stroke(id, held[i].key, held[i].code, DOLLY_ARETHA_RELEASE, 0);
  return status;
}

static int key(const char *id, const char *chord) {
  uint32_t modifiers = 0;
  for (; chord[0] && chord[1] == '-' && chord[2]; chord += 2) {
    if (chord[0] == 'C') modifiers |= DOLLY_ARETHA_CONTROL;
    else if (chord[0] == 'A') modifiers |= DOLLY_ARETHA_ALT;
    else if (chord[0] == 'S') modifiers |= DOLLY_ARETHA_SHIFT;
    else return fail(chord, "not C-, A- or S-");
  }
  return press(id, chord, modifiers);
}

/* Text in records of whole characters; a line's end is Enter. */
static int type(const char *id, const char *text) {
  while (*text) {
    if (*text == '\n') {
      if (press(id, "Enter", 0) != 0) return 1;
      ++text;
      continue;
    }
    tina_record record;
    memset(&record, 0, sizeof(record));
    size_t length = strcspn(text, "\n");
    if (length > sizeof(record.data)) {
      length = sizeof(record.data);
      while (length > 1 && ((unsigned char)text[length] & 0xc0) == 0x80) --length;
    }
    record.type = DOLLY_ARETHA_TEXT, record.text_length = (uint16_t)length;
    memcpy(record.data, text, length);
    if (send(id, &record, 1) != 0) return 1;
    usleep(20000);
    text += length;
  }
  return 0;
}

static int show(const char *id) {
  cher_state state;
  char command[48];
  cher_read(&state);
  const cher_window *window = window_of(&state, strtoul(id, NULL, 10));
  if (window == NULL) return fail(id, "no such window");
  /* The window focused already is minimized by this command, as a taskbar's button does. */
  if (cher_flag(window, "focused") && window->workspace == state.shown && !cher_flag(window, "minimized")) return 0;
  snprintf(command, sizeof(command), "window %lu", window->id);
  cher_tell(command);
  return 0;
}

int main(int argc, char **argv) {
  const char *verb = argc > 1 ? argv[1] : "";
  if (strcmp(verb, "--help") == 0) return fputs(usage, stdout), 0;
  if (strcmp(verb, "list") == 0 && argc == 2) return list();
  if (strcmp(verb, "apps") == 0 && argc == 2) return list_apps();
  if (strcmp(verb, "needs") == 0 && argc == 3) {
    app of;
    char lacks[240];
    if (!find_app(argv[2], &of)) return fail(argv[2], "not a program cherctl opens (cherctl apps lists them)");
    lacking(&of, lacks, sizeof(lacks));
    if (lacks[0]) puts(lacks + 1);
    return 0;
  }
  if (strcmp(verb, "open") == 0 && argc >= 3) {
    const int beside = argc >= 5 && strcmp(argv[2], "--beside") == 0;
    const int at = beside ? 4 : 2;
    if (argc <= at + 2 && argv[at][0] != '-') return open_program(argv[at], beside ? argv[3] : NULL, argv[at + 1]);
  }
  if (strcmp(verb, "-look-after") == 0 && argc >= 4) return look_after(argv[2], argv[3][0] ? argv[3] : NULL, argv[4]);
  if (strcmp(verb, "show") == 0 && argc == 3) return show(argv[2]);
  if (strcmp(verb, "close") == 0 && argc == 3) {
    tina_record record;
    memset(&record, 0, sizeof(record));
    record.type = DOLLY_ARETHA_CLOSE;
    return send(argv[2], &record, 1);
  }
  if (strcmp(verb, "look") == 0 && argc == 4) return look(argv[2], argv[3]);
  if (strcmp(verb, "click") == 0 && (argc == 5 || argc == 6)) return click(argv[2], atoi(argv[3]), atoi(argv[4]), argc == 6 ? 2 : 1);
  if (strcmp(verb, "type") == 0 && argc == 4) return type(argv[2], argv[3]);
  if (strcmp(verb, "key") == 0 && argc == 4) return key(argv[2], argv[3]);
  fputs(usage, stderr);
  return 2;
}
