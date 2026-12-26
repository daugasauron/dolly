/* What was built, tried: a shell on a pseudo-terminal in the panel, in the project's folder, to which the command is typed.
 * Its screen is Ghostty's (libghostty-vt), as Dolly's own terminals'. */
#include <fcntl.h>
#include <ghostty/vt.h>
#include <pty.h>
#include <sys/ioctl.h>
static struct {
  bool open;
  GhosttyTerminal screen;
  GhosttyKeyEncoder encoder;
  GhosttyKeyEvent event;
  int master, columns, rows;
  pid_t shell;
  char typed[420]; /* for the shell, once it asks */
  double heard;
  char *unsent; /* its input holds 4 KiB */
  size_t waiting;
  float wheel;
} trial = {.master = -1};
static const GhosttyColorRgb trial_ground = {0x1c, 0x1c, 0x1c}, trial_ink = {0xe8, 0xe3, 0xd7}, trial_cursor = {0xf2, 0xd4, 0x5c};

static void trial_flush(void) {
  size_t sent = 0;
  for (ssize_t took; sent < trial.waiting && (took = write(trial.master, trial.unsent + sent, trial.waiting - sent)) > 0;) sent += (size_t)took;
  memmove(trial.unsent, trial.unsent + sent, trial.waiting -= sent);
}
static void trial_sends(const void *bytes, size_t length) {
  char *grown = trial.master >= 0 && length ? realloc(trial.unsent, trial.waiting + length) : NULL;
  if (!grown) return;
  memcpy((trial.unsent = grown) + trial.waiting, bytes, length), trial.waiting += length, trial_flush();
}
static void trial_replies(GhosttyTerminal screen, void *data, const uint8_t *bytes, size_t length) { (void)screen, (void)data, trial_sends(bytes, length); }

static void reaps_trial(void) { if (trial.shell > 0 && !trial.open && waitpid(trial.shell, NULL, WNOHANG)) trial.shell = 0; }
static void trial_closes(void) {
  if (!trial.open) return;
  close(trial.master), kill(trial.shell, SIGHUP), ghostty_terminal_free(trial.screen);
  trial.open = false, trial.master = -1, trial.waiting = 0, trial.columns = trial.rows = 0;
}

static void trial_opens(const char *folder, const char *command) {
  char start[700];
  int slave;
  trial_closes();
  if (!trial.encoder && (ghostty_key_encoder_new(NULL, &trial.encoder) != GHOSTTY_SUCCESS || ghostty_key_event_new(NULL, &trial.event) != GHOSTTY_SUCCESS)) return;
  if (ghostty_terminal_new(NULL, &trial.screen, 80, 24) != GHOSTTY_SUCCESS) return;
  ghostty_terminal_set(trial.screen, GHOSTTY_TERMINAL_OPT_COLOR_FOREGROUND, &trial_ink), ghostty_terminal_set(trial.screen, GHOSTTY_TERMINAL_OPT_COLOR_BACKGROUND, &trial_ground);
  ghostty_terminal_set(trial.screen, GHOSTTY_TERMINAL_OPT_WRITE_PTY, (const void *)trial_replies);
  if (openpty(&trial.master, &slave, NULL, NULL, &(struct winsize){24, 80, 0, 0})) { ghostty_terminal_free(trial.screen); return; }
  fcntl(trial.master, F_SETFD, FD_CLOEXEC), fcntl(trial.master, F_SETFL, O_NONBLOCK), fcntl(slave, F_SETFD, FD_CLOEXEC);
  setenv("TERM", "xterm-256color", 1);
  posix_spawn_file_actions_t files;
  posix_spawn_file_actions_init(&files);
  for (int i = 0; i < 3; ++i) posix_spawn_file_actions_adddup2(&files, slave, i);
  snprintf(start, sizeof(start), "cd %s && exec /bin/slop", folder), snprintf(trial.typed, sizeof(trial.typed), "%s\r", command);
  trial.open = true, trial.heard = 0, trial.wheel = 0;
  if (posix_spawnp(&trial.shell, "/bin/slop", &files, NULL, (char *[]){"slop", "-c", start, NULL}, environ)) trial_closes();
  posix_spawn_file_actions_destroy(&files), close(slave);
}

/* What it wrote; closed with its shell. */
static void trial_reads(double now) {
  static unsigned char bytes[65536];
  if (!trial.open) return;
  if (trial.waiting) trial_flush();
  ssize_t got;
  while ((got = read(trial.master, bytes, sizeof(bytes))) > 0) ghostty_terminal_vt_write(trial.screen, bytes, (size_t)got), trial.heard = now;
  if (got == 0 || errno != EAGAIN) { trial_closes(); return; }
  if (*trial.typed && trial.heard > 0 && now - trial.heard > 0.1) trial_sends(trial.typed, strlen(trial.typed)), *trial.typed = 0;
}

static void trial_scrolls(long rows) { ghostty_terminal_scroll_viewport(trial.screen, (GhosttyTerminalScrollViewport){.tag = GHOSTTY_TERMINAL_SCROLL_VIEWPORT_DELTA, .value = {.delta = rows}}); }
static void trial_ends(void) { ghostty_terminal_scroll_viewport(trial.screen, (GhosttyTerminalScrollViewport){.tag = GHOSTTY_TERMINAL_SCROLL_VIEWPORT_BOTTOM}); }
static GhosttyTerminalScrollbar trial_seen(void) {
  GhosttyTerminalScrollbar seen = {0};
  ghostty_terminal_get(trial.screen, GHOSTTY_TERMINAL_DATA_SCROLLBAR, &seen);
  return seen;
}

static uint32_t of_rgb(GhosttyColorRgb c) { return 0xff000000u | (uint32_t)c.b << 16 | (uint32_t)c.g << 8 | c.r; }
static GhosttyColorRgb of_style(const GhosttyStyleColor *is, GhosttyColorRgb otherwise) {
  static GhosttyColorRgb palette[256];
  if (is->tag == GHOSTTY_STYLE_COLOR_RGB) return is->value.rgb;
  if (is->tag != GHOSTTY_STYLE_COLOR_PALETTE) return otherwise;
  if (!palette[7].r) ghostty_color_palette_default(palette);
  return palette[is->value.palette];
}
static int as_utf8(uint32_t c, char *to) {
  if (c < 0x80) return to[0] = (char)c, 1;
  if (c < 0x800) return to[0] = (char)(0xc0 | c >> 6), to[1] = (char)(0x80 | (c & 63)), 2;
  if (c < 0x10000) return to[0] = (char)(0xe0 | c >> 12), to[1] = (char)(0x80 | (c >> 6 & 63)), to[2] = (char)(0x80 | (c & 63)), 3;
  return to[0] = (char)(0xf0 | c >> 18), to[1] = (char)(0x80 | (c >> 12 & 63)), to[2] = (char)(0x80 | (c >> 6 & 63)), to[3] = (char)(0x80 | (c & 63)), 4;
}

/* One cell of what is seen: its letter, 0 for none, and its colours. */
static uint32_t trial_cell(int column, int line, GhosttyColorRgb *ink, GhosttyColorRgb *ground) {
  GhosttyGridRef at = {0};
  GhosttyCell is = 0;
  GhosttyStyle style = {0};
  bool text = false;
  uint32_t letter_ = 0;
  *ink = trial_ink, *ground = trial_ground;
  if (ghostty_terminal_grid_ref(trial.screen, (GhosttyPoint){.tag = GHOSTTY_POINT_TAG_VIEWPORT, .value = {.coordinate = {.x = (uint16_t)column, .y = (uint32_t)line}}}, &at) != GHOSTTY_SUCCESS ||
      ghostty_grid_ref_cell(&at, &is) != GHOSTTY_SUCCESS || ghostty_grid_ref_style(&at, &style) != GHOSTTY_SUCCESS) return 0;
  *ink = of_style(&style.fg_color, trial_ink), *ground = of_style(&style.bg_color, trial_ground);
  if (style.flags & GHOSTTY_STYLE_FLAG_INVERSE) { const GhosttyColorRgb other = *ink; *ink = *ground, *ground = other; }
  ghostty_cell_get(is, GHOSTTY_CELL_DATA_HAS_TEXT, &text);
  if (text && !(style.flags & GHOSTTY_STYLE_FLAG_INVISIBLE)) ghostty_cell_get(is, GHOSTTY_CELL_DATA_CODEPOINT, &letter_);
  return letter_;
}

static void draw_trial(void) {
  const int x = panel.x + px(12), columns = (int)((float)(panel.wide - px(24) - px(12)) / letter);
  if (columns != trial.columns || panel.rows != trial.rows) {
    trial.columns = columns, trial.rows = panel.rows;
    ghostty_terminal_resize(trial.screen, (uint16_t)columns, (uint16_t)panel.rows, (uint32_t)cell, (uint32_t)panel.each);
    ioctl(trial.master, TIOCSWINSZ, &(struct winsize){(unsigned short)panel.rows, (unsigned short)columns, 0, 0});
  }
  whitney_fill(window, panel.x, panel.y, panel.wide, panel.high, GROUND);
  for (int line = 0; line < panel.rows; ++line) {
    char run[1024];
    int length = 0, first = 0;
    const int top = panel.in_y + line * panel.each;
    GhosttyColorRgb with = trial_ink;
    for (int column = 0; column <= columns; ++column) {
      GhosttyColorRgb ink, ground;
      const uint32_t is = column < columns ? trial_cell(column, line, &ink, &ground) : 0;
      if (length && (column == columns || memcmp(&ink, &with, sizeof(ink)) || length > 1000)) run[length] = 0, whitney_text(window, x + (int)((float)first * letter + 0.5f), top + panel.each / 2 + font * 3 / 10, run, of_rgb(with), font), length = 0;
      if (column == columns) break;
      if (memcmp(&ground, &trial_ground, sizeof(ground))) whitney_fill(window, x + (int)((float)column * letter), top, cell, panel.each, of_rgb(ground));
      if (!length && !is) continue;
      if (!length) first = column, with = ink;
      length += as_utf8(is ? is : ' ', run + length);
    }
  }
  bool visible = false, active = false;
  uint16_t column = 0, line = 0;
  ghostty_terminal_get(trial.screen, GHOSTTY_TERMINAL_DATA_CURSOR_VISIBLE, &visible), ghostty_terminal_get(trial.screen, GHOSTTY_TERMINAL_DATA_VIEWPORT_ACTIVE, &active);
  ghostty_terminal_get(trial.screen, GHOSTTY_TERMINAL_DATA_CURSOR_X, &column), ghostty_terminal_get(trial.screen, GHOSTTY_TERMINAL_DATA_CURSOR_Y, &line);
  if (visible && active) veil(x + (int)((float)column * letter), panel.in_y + line * panel.each, cell, panel.each, 0x90000000 | (of_rgb(trial_cursor) & 0xffffff));
  const GhosttyTerminalScrollbar seen = trial_seen();
  draw_bar((float)seen.offset, (float)seen.total);
}

/* What it shows, for the state. */
static void say_trial(FILE *to) {
  for (int line = 0; trial.open && line < trial.rows; ++line) {
    char said[1200];
    int length = 0, end = 0;
    for (int column = 0; column < trial.columns && length < 1100; ++column) {
      GhosttyColorRgb ink, ground;
      const uint32_t is = trial_cell(column, line, &ink, &ground);
      length += as_utf8(is ? is : ' ', said + length);
      if (is && is != ' ') end = length;
    }
    if (end) fprintf(to, "says %.*s\n", end, said);
  }
}

static GhosttyKey trial_key(const char *code_, size_t length) {
  static const struct { const char *name; GhosttyKey key; } named[] = {{"Backspace", GHOSTTY_KEY_BACKSPACE}, {"Enter", GHOSTTY_KEY_ENTER}, {"NumpadEnter", GHOSTTY_KEY_ENTER}, {"Tab", GHOSTTY_KEY_TAB}, {"Escape", GHOSTTY_KEY_ESCAPE}, {"Space", GHOSTTY_KEY_SPACE}, {"Delete", GHOSTTY_KEY_DELETE}, {"Insert", GHOSTTY_KEY_INSERT},
    {"Home", GHOSTTY_KEY_HOME}, {"End", GHOSTTY_KEY_END}, {"PageUp", GHOSTTY_KEY_PAGE_UP}, {"PageDown", GHOSTTY_KEY_PAGE_DOWN}, {"ArrowUp", GHOSTTY_KEY_ARROW_UP}, {"ArrowDown", GHOSTTY_KEY_ARROW_DOWN}, {"ArrowLeft", GHOSTTY_KEY_ARROW_LEFT}, {"ArrowRight", GHOSTTY_KEY_ARROW_RIGHT}};
  if (length == 4 && !memcmp(code_, "Key", 3)) return (GhosttyKey)(GHOSTTY_KEY_A + (code_[3] - 'A'));
  for (size_t i = 0; i < sizeof(named) / sizeof(*named); ++i) if (strlen(named[i].name) == length && !memcmp(named[i].name, code_, length)) return named[i].key;
  return GHOSTTY_KEY_UNIDENTIFIED;
}
/* A key as the program there asks for keys. A phone's have no code: the key's name then. */
static void trial_keyed(const whitney_record *r) {
  const char *name = (const char *)r->data, *code_ = name + r->key_length;
  const bool typed = r->key_length && (r->key_length == 1 || (unsigned char)*name >= 0x80);
  const GhosttyMods held_ = (GhosttyMods)(r->modifiers & 15);
  const GhosttyKey key = trial_key(r->code_length ? code_ : name, r->code_length ? r->code_length : r->key_length);
  uint8_t bytes[128];
  size_t length = 0;
  ghostty_key_event_set_action(trial.event, GHOSTTY_KEY_ACTION_PRESS), ghostty_key_event_set_key(trial.event, key), ghostty_key_event_set_mods(trial.event, held_);
  ghostty_key_event_set_consumed_mods(trial.event, typed ? held_ & GHOSTTY_MODS_SHIFT : 0), ghostty_key_event_set_composing(trial.event, false);
  ghostty_key_event_set_utf8(trial.event, (GhosttyString){.ptr = (const uint8_t *)name, .len = typed ? r->key_length : 0});
  ghostty_key_event_set_unshifted_codepoint(trial.event, key >= GHOSTTY_KEY_A && key < GHOSTTY_KEY_A + 26 ? (uint32_t)('a' + (key - GHOSTTY_KEY_A)) : 0);
  ghostty_key_encoder_set_from_terminal(trial.encoder, trial.screen);
  if (ghostty_key_encoder_encode(trial.encoder, trial.event, bytes, sizeof(bytes), &length) == GHOSTTY_SUCCESS && length) trial_sends(bytes, length), trial_ends();
}
