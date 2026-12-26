/* bar: a line across the screen, the window titled bar that cher keeps on every workspace (at the top,
 * or the bottom with the keys file's `bar bottom`). At its left the leader key and "menu" (for a finger the word alone), which
 * opens the keys panel, and the workspaces that have windows, the shown one lit, and those a program waits on, with its
 * name; then a sentence on the leader until that has been typed once, and the title of the window in
 * use; nothing to press moves as the sentence goes, nor under a finger that is down on the bar; at its right what was just copied, what amy is fetching (enya's /tmp/enya, a file a package), the clock, and a cross
 * that closes the window in use where that has no title bar of its own. cher's state is /tmp/cher/state,
 * read four times a second; a click (a finger's, the nearest within REACH CSS pixels: a fingertip is
 * wider than a number) sends cher the command its key sends (written to /tmp/cher/command, then SIGUSR1
 * to /tmp/cher/pid), so that a click does nothing a key does not. The clock's format is the keys file's
 * `bar-clock FORMAT` line (strftime; "%a %d %b %H:%M" without one). Sizes are CSS pixels times the
 * screen's scale. Usage: bar */
#include <dirent.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>

#include "text.h"
#include "tina.h"

enum { HEIGHT = 24, FINGER_HEIGHT = 44, SIZE = 15, PAD = 10, NARROW = 700, MAX_PLACES = 40, REACH = 24, CLOSE_REACH = 8 };
/* RGBA words, red in the low byte: the terminal's palette. The bar is a step darker than the windows (262626) and their title strips,
 * with a line toward them. */
enum { BACKGROUND = 0xff161616, EDGE = 0xff5a5a5a, FOREGROUND = 0xffd7e3e8, ACCENT = 0xff5cd4f2, QUIET = 0xffa6b1b7 };

static uint32_t width = 640, height = HEIGHT, *pixels;
/* The screen's scale in thousandths (RESIZE's). */
static uint32_t scale = 1000;
static tina_window window;
static char clock_format[128] = "%a %d %b %H:%M", leader[32] = "`", shown[2048];
/* cher's state: the workspaces with windows, the shown one, the window in use and whether it is bare. */
static int spaces[32], space_count, current, bare;
static int at_bottom; /* The keys file's `bar bottom`. */
static char title[256];
/* A window that opened beside the one in use, for its command and to be said. */
static char beside[32], beside_said[80];
/* What waits on a workspace until it is shown, by name; and whether the leader has never been typed. */
static struct { int space; char name[40]; } waits[8];
static int wait_count, unused, fingers, handheld;
/* What amy fetches: the package, and how much of it. */
static char fetching[320]; /* NAME N of M MB, NAME unpacking 3 s, NAME starting 3 s NOTE or NAME opening 3 s, for cher; and as the bar says it. */
static char fetching_said[320];
/* The clipboard as it was, that a copy is said for a while: a drag over text copies without a word. */
enum { COPIED_SECONDS = 3, CLIP_BYTES = 262144 };
static char clip[CLIP_BYTES], news[CLIP_BYTES];
static long clip_length = -1;
static time_t copied_at;
static char copied[64];
/* Where a click goes: each place's command. */
static struct { int left, right; char command[32]; } places[MAX_PLACES];
static int place_count;

static int css(int value) { return (int)((long)value * scale / 1000); }

static void fill(int left, int top, int w, int h, uint32_t colour) {
  for (int y = top; y < top + h && y < (int)height; ++y)
    for (int x = left; x < left + w && x < (int)width; ++x)
      if (x >= 0 && y >= 0) pixels[(size_t)y * width + x] = colour;
}

/* TEXT at x, a place that sends COMMAND where there is one; the x after it. */
static int put(int x, const char *text, uint32_t colour, const char *command) {
  const int size = css(SIZE);
  text_draw(pixels, width, height, x, ((int)height - size) / 2, (float)size, text, colour);
  const int after = x + text_width((float)size, text);
  if (command != NULL && place_count < MAX_PLACES) {
    places[place_count].left = x - css(4), places[place_count].right = after + css(4);
    snprintf(places[place_count++].command, sizeof(places[0].command), "%s", command);
  }
  return after;
}

static void draw(void) {
  fill(0, 0, (int)width, (int)height, BACKGROUND);
  fill(0, at_bottom ? 0 : (int)height - css(1), (int)width, css(1), EDGE);
  place_count = 0;
  const int gap = css(PAD), between = css((int)width < css(NARROW) ? 2 * PAD : PAD), narrow = (int)width < css(NARROW), size = css(SIZE);
  int x = gap;
  if (fingers) {
    /* Its place ends in the middle before the workspaces, and "menu" stays where it is once "tap" is gone: a finger comes back to it. */
    const int word = gap + text_width((float)size, "tap") + size / 2;
    if (unused) put(gap, "tap", FOREGROUND, NULL);
    x = put(word, "menu", unused ? ACCENT : FOREGROUND, "keys") + 2 * gap;
    places[0].left = 0, places[0].right = x - gap;
  } else {
    x = put(x, leader, ACCENT, "keys") + size / 2;
    x = put(x, "menu", FOREGROUND, "keys") + 2 * gap;
  }
  int right = (int)width - gap;
  if (bare && title[0]) {
    right -= text_width((float)size, "\u00d7") + css(6);
    put(right + css(3), "\u00d7", FOREGROUND, "close");
    right -= gap;
  }
  char clock[128];
  const time_t now = time(NULL);
  strftime(clock, sizeof(clock), narrow ? "%H:%M" : clock_format, localtime(&now));
  right -= text_width((float)size, clock);
  put(right, clock, FOREGROUND, NULL);
  for (int i = 0; i < space_count; ++i) {
    char number[64], command[32];
    snprintf(number, sizeof(number), "%d", spaces[i]);
    snprintf(command, sizeof(command), "workspace %d", spaces[i]);
    const int room = right - x - (space_count - 1 - i) * (size + between) - gap;
    for (int j = 0; j < wait_count; ++j) {
      char named[64];
      snprintf(named, sizeof(named), "%d %s", spaces[i], waits[j].name);
      if (waits[j].space == spaces[i] && text_width((float)size, named) < room) snprintf(number, sizeof(number), "%s", named);
    }
    x = put(x, number, spaces[i] == current ? ACCENT : QUIET, command) + between;
  }
  x += gap;
  if (fetching[0]) {
    /* What there is to know before it is there (;), where there is room for it. */
    char *note = strchr(fetching_said, ';');
    if (note != NULL && right - text_width((float)size, fetching_said) - 2 * gap <= x) *note = 0;
    right -= text_width((float)size, fetching_said) + 2 * gap;
    if (right > x) put(right, fetching_said, ACCENT, "run enya");
  }
  if (beside[0]) {
    right -= text_width((float)size, beside_said) + 2 * gap;
    if (right > x) put(right, beside_said, ACCENT, beside);
  }
  if (copied[0]) {
    right -= text_width((float)size, copied) + 2 * gap;
    if (right > x) put(right, copied, ACCENT, NULL);
  }
  if (unused && !fingers && x + text_width((float)size, "press") + text_width((float)size, leader) + text_width((float)size, "for the menu") + size < right - gap) {
    x = put(x, "press", FOREGROUND, "keys") + size / 2;
    x = put(x, leader, ACCENT, "keys") + size / 2;
    x = put(x, "for the menu", FOREGROUND, "keys") + 2 * gap;
  }
  /* The title as far as there is room, whole characters. */
  char cut[sizeof(title)];
  snprintf(cut, sizeof(cut), "%s", title);
  size_t length = strlen(cut);
  while (length > 0 && x + text_width((float)size, cut) > right - gap) {
    do --length; while (length > 0 && ((unsigned char)cut[length] & 0xc0) == 0x80);
    cut[length] = 0;
  }
  if (cut[0]) put(x, cut, QUIET, NULL);
  if (tina_window_rows(&window, 0, height, pixels) != 0) perror("bar: frame");
  tina_window_damage(&window, 0, 0, width, height);
}

/* Its height is its own: a phone's a finger's. */
static uint32_t own_height(void) { return (uint32_t)css(handheld ? FINGER_HEIGHT : HEIGHT); }

static void resize(uint32_t new_width, uint32_t new_height) {
  width = new_width, height = new_height;
  pixels = realloc(pixels, (size_t)width * height * 4);
  if (pixels == NULL) perror("bar"), exit(1);
  tina_window_resize(&window, width, height);
  draw();
}

/* The keys file's leader, bar and bar-clock lines, where there are any. */
static void read_settings(void) {
  char path[512], line[256];
  snprintf(path, sizeof(path), "%s/.config/cher/keys", getenv("HOME") ? getenv("HOME") : "");
  FILE *file = fopen(path, "r");
  if (file == NULL) return;
  while (fgets(line, sizeof(line), file) != NULL) {
    line[strcspn(line, "\n")] = 0;
    if (strncmp(line, "bar-clock ", 10) == 0) snprintf(clock_format, sizeof(clock_format), "%s", line + 10);
    if (strncmp(line, "bar ", 4) == 0) at_bottom = strcmp(line + 4, "bottom") == 0;
    if (strncmp(line, "leader ", 7) == 0) snprintf(leader, sizeof(leader), "%s%s", strncmp(line + 7, "C-", 2) == 0 ? "Ctrl+" : "", line + (strncmp(line + 7, "C-", 2) == 0 ? 9 : 7));
  }
  fclose(file);
}

/* The megabytes that cher's list of programs (cher-apps) says PACKAGE fetches with all it needs, or 0, and
 * those they are unpacked, which amy counts. */
static double listed_megabytes(const char *package, double *unpacked) {
  char line[512], name[128];
  double megabytes = 0, found = 0;
  FILE *file = fopen("/usr/share/cher/apps", "r");
  if (file == NULL) return 0;
  while (!found && fgets(line, sizeof(line), file) != NULL)
    if (sscanf(line, "%127[^|]|%*[^|]|%lf/%lf", name, &megabytes, unpacked) == 3 && strcmp(name, package) == 0) found = megabytes;
  fclose(file);
  return found;
}

/* The program that enya has amy fetch, and how much of all that it needs is here: amy says a package after
 * another, "amy: fetching gtk from URL: 1.2/3.4 MB", each line over the last. What follows the last byte has
 * no measure but the time since the file was last written. */
static void read_fetching(void) {
  fetching[0] = fetching_said[0] = 0;
  DIR *folder = opendir("/tmp/enya");
  if (folder == NULL) return;
  for (struct dirent *entry; (entry = readdir(folder)) != NULL && !fetching[0];) {
    if (entry->d_name[0] == '.' || strstr(entry->d_name, ".failed") != NULL) continue;
    char path[512], line[512], name[128] = "", last[128] = "", note[128] = "";
    snprintf(path, sizeof(path), "/tmp/enya/%s", entry->d_name);
    FILE *file = fopen(path, "r");
    if (file == NULL) continue;
    struct stat written;
    const long since = fstat(fileno(file), &written) == 0 ? (long)(time(NULL) - written.st_mtime) : 0;
    const char *step = NULL;
    double before = 0, got = 0, of = 0;
    size_t length = 0;
    for (int c; (c = getc(file)) != EOF;) {
      if (c != '\r' && c != '\n') {
        if (length + 1 < sizeof(line)) line[length++] = (char)c;
        continue;
      }
      line[length] = 0, length = 0;
      if (strcmp(line, "starting") == 0) step = "starting";
      if (strcmp(line, "opening") == 0) step = "opening";
      if (strcmp(line, "removing") == 0) step = "removing";
      if (strncmp(line, "note ", 5) == 0) snprintf(note, sizeof(note), " %.120s", line + 5);
      double now, all;
      const char *amount = strstr(line, "/: ");
      if (amount == NULL || sscanf(line, "amy: fetching %127s", name) != 1 || sscanf(amount + 3, "%lf/%lf", &now, &all) != 2) continue;
      if (strcmp(name, last) != 0) before += of;
      snprintf(last, sizeof(last), "%s", name);
      got = now, of = all;
    }
    fclose(file);
    /* Its last line is whole: else another package's download has begun. */
    if (step == NULL && length == 0 && of > 0 && got >= of && since > 0) step = "unpacking";
    if (step != NULL) {
      snprintf(fetching, sizeof(fetching), "%.60s %s %ld s%s", entry->d_name, step, since, note);
      if (since < 3) snprintf(fetching_said, sizeof(fetching_said), "%s %.60s", step, entry->d_name);
      else snprintf(fetching_said, sizeof(fetching_said), "%s %.60s, %ld s", step, entry->d_name, since);
      const size_t said = strlen(fetching_said);
      if (note[0]) snprintf(fetching_said + said, sizeof(fetching_said) - said, ";%s", note);
      continue;
    }
    double unpacked = 0;
    const double listed = listed_megabytes(entry->d_name, &unpacked);
    const double total = listed > 0 ? listed : before + of, here = listed > 0 ? listed * (before + got) / unpacked : before + got;
    if (total > 0) snprintf(fetching, sizeof(fetching), "%.60s %.0f of %.0f MB", entry->d_name, here < total ? here : total, total);
    else snprintf(fetching, sizeof(fetching), "%.60s \u2026", entry->d_name);
    /* amy counts what it was given, and is given nothing before the download is whole. */
    if (here < 0.5) snprintf(fetching_said, sizeof(fetching_said), "fetching %.60s", entry->d_name);
    else snprintf(fetching_said, sizeof(fetching_said), "%s", fetching);
  }
  closedir(folder);
}

/* What is fetched, for cher to say on the workspace that waits for it: /tmp/cher/fetching. */
static void pass_on(void) {
  static char passed[sizeof(fetching)];
  if (strcmp(passed, fetching) == 0) return;
  snprintf(passed, sizeof(passed), "%s", fetching);
  FILE *file = fopen("/tmp/cher/fetching.new", "w");
  if (file == NULL) return;
  fprintf(file, "%s\n", fetching);
  fclose(file);
  rename("/tmp/cher/fetching.new", "/tmp/cher/fetching");
}

/* What was copied since the last look, by whatever program. */
static void read_copied(void) {
  const long length = tina_clip_read(news, sizeof(news));
  if (length >= 0 && (length != clip_length || memcmp(news, clip, (size_t)length) != 0)) {
    if (clip_length >= 0 && length > 0) {
      int letters = 0;
      for (long i = 0; i < length; ++i) letters += ((unsigned char)news[i] & 0xc0) != 0x80;
      snprintf(copied, sizeof(copied), letters == 1 ? "clipboard: 1 letter" : "clipboard: %d letters", letters);
      copied_at = time(NULL);
    }
    memcpy(clip, news, (size_t)length);
    clip_length = length;
  }
  if (copied[0] && time(NULL) - copied_at > COPIED_SECONDS) copied[0] = 0;
}

/* cher's state, amy's, the clipboard and the clock, drawn when they changed. */
static void refresh(void) {
  char text[sizeof(shown)] = "", line[512];
  FILE *state = fopen("/tmp/cher/state", "r");
  int phone = 0, held = 0;
  space_count = 0, wait_count = 0, unused = 0, fingers = 0, current = 0, bare = 0, title[0] = 0, beside[0] = beside_said[0] = 0;
  if (state != NULL) {
    while (fgets(line, sizeof(line), state) != NULL) {
      line[strcspn(line, "\n")] = 0;
      char flags[64], id[24];
      int named = 0;
      if (strncmp(line, "workspaces", 10) == 0) {
        char *at = line + 10, *end;
        for (long n; space_count < (int)(sizeof(spaces) / sizeof(*spaces)) && (n = strtol(at, &end, 10), end != at); at = end) spaces[space_count++] = (int)n;
      } else if (strcmp(line, "keys unused") == 0) {
        unused = 1;
      } else if (strcmp(line, "fingers") == 0) {
        fingers = 1;
      } else if (strcmp(line, "handheld") == 0) {
        phone = 1;
      } else if (strcmp(line, "held") == 0) {
        held = 1;
      } else if (wait_count < (int)(sizeof(waits) / sizeof(*waits)) && sscanf(line, "waits %d %39s", &waits[wait_count].space, waits[wait_count].name) == 2) {
        ++wait_count;
      } else if (sscanf(line, "window %23s %*s %63s %*s %*s %*s %*s %n", id, flags, &named) == 2 && named > 0) {
        if (strstr(flags, "beside") != NULL && strstr(flags, "blank") == NULL) {
          snprintf(beside, sizeof(beside), "window %s", id);
          snprintf(beside_said, sizeof(beside_said), "%.60s is open", line + named);
        }
        if (strstr(flags, "focused") == NULL) continue;
        snprintf(title, sizeof(title), "%s", line + named);
        bare = strstr(flags, "full") != NULL && strstr(flags, "desktop") == NULL;
      } else sscanf(line, "shown %d", &current);
    }
    fclose(state);
  }
  if (held) return;
  if (phone != handheld) handheld = phone, resize(width, own_height());
  read_fetching();
  pass_on();
  read_copied();
  char clock[128];
  const time_t now = time(NULL);
  strftime(clock, sizeof(clock), clock_format, localtime(&now));
  int length = snprintf(text, sizeof(text), "%d %d %d %d %s\n%s\n%s\n%s\n%s\n%s\n", current, bare, unused, fingers, title, fetching_said, copied, clock, beside, beside_said);
  for (int i = 0; i < space_count && length < (int)sizeof(text); ++i) length += snprintf(text + length, sizeof(text) - (size_t)length, "%d ", spaces[i]);
  for (int i = 0; i < wait_count && length < (int)sizeof(text); ++i) length += snprintf(text + length, sizeof(text) - (size_t)length, "%s ", waits[i].name);
  if (strcmp(text, shown) == 0) return;
  snprintf(shown, sizeof(shown), "%s", text);
  draw();
}

/* A command to cher, as its key sends it. */
static void tell(const char *command) {
  FILE *file = fopen("/tmp/cher/command", "w");
  if (file == NULL) return;
  fprintf(file, "%s\n", command);
  fclose(file);
  FILE *pid_file = fopen("/tmp/cher/pid", "r");
  int pid = 0;
  if (pid_file != NULL) {
    if (fscanf(pid_file, "%d", &pid) != 1) pid = 0;
    fclose(pid_file);
  }
  if (pid > 0) kill(pid, SIGUSR1);
}

/* A press at x: the place under it, or a finger's (contact above 0) nearest within its reach, which is
 * short for the cross: a tap on the clock beside it closes nothing. */
static void click(int x, int finger) {
  const int reach = finger ? css(REACH) : 0;
  int chosen = -1, nearest = reach + 1;
  for (int i = 0; i < place_count; ++i) {
    const int away = x < places[i].left ? places[i].left - x : x >= places[i].right ? x - places[i].right + 1 : 0;
    if (away > css(CLOSE_REACH) && strcmp(places[i].command, "close") == 0) continue;
    if (away < nearest) chosen = i, nearest = away;
  }
  if (chosen >= 0) tell(places[chosen].command);
}

int main(void) {
  if (tina_window_open(&window, "bar", width, height) != 0) return perror("bar: new window"), 1;
  if (text_open() != 0) fputs("bar: no font: the line goes without text\n", stderr);
  read_settings();
  resize(width, height);
  for (;;) {
    refresh();
    struct pollfd ready = {.fd = window.events, .events = POLLIN};
    if (poll(&ready, 1, 250) <= 0) continue;
    dolly_aretha_record records[16];
    const int got = tina_window_read(&window, records, 16);
    if (got < 0) break;
    for (int i = 0; i < got; ++i) {
      if (records[i].type == DOLLY_ARETHA_CLOSE) return 0;
      /* The width asked. */
      if (records[i].type == DOLLY_ARETHA_RESIZE && records[i].x > 0) {
        if (records[i].a > 0) scale = records[i].a;
        width = (uint32_t)records[i].x;
        resize(width, own_height());
      }
      if (records[i].type == DOLLY_ARETHA_POINTER && records[i].action == DOLLY_ARETHA_PRESS) click(records[i].x, records[i].a > 0);
    }
  }
  return 0;
}
