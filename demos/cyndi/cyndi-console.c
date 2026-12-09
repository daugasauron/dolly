// cyndi's console: a shell on a pseudo-terminal under the transcript. Its screen is Ghostty's
// terminal (libghostty-vt, as Dolly's own terminal's, programs/ghostty/display.c) drawn with
// ImGui a run of cells at a time; its keys go through Ghostty's encoder, which follows the
// modes the program set (a TUI's kitty keyboard protocol, application cursor keys). A drag
// selects as Ghostty's gestures do and copies the selection when it ends.
#define CIMGUI_DEFINE_ENUMS_AND_STRUCTS
#include "cimgui.h"
#include <SDL.h>
#include <errno.h>
#include <fcntl.h>
#include <ghostty/vt.h>
#include <math.h>
#include <pty.h>
#include <signal.h>
#include <spawn.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

static struct {
  GhosttyTerminal terminal;
  GhosttyKeyEncoder encoder;
  GhosttyKeyEvent event;
  GhosttyFormatter selected;
  GhosttySelectionGesture gesture;
  GhosttySelectionGestureEvent press, drag, release;
  int master;
  pid_t shell;
  uint16_t cols, rows;
  bool focused;
  // Bytes for the shell that its terminal's input (4 KiB) has not taken yet.
  char *unsent;
  size_t waiting, capacity;
} console = {.master = -1};

// cyndi's palette (cyndi.zig): the screen's default colours and the cursor's.
static const GhosttyColorRgb background = {0x26, 0x26, 0x26}, foreground = {0xe8, 0xe3, 0xd7},
                             cursor = {0xf2, 0xd4, 0x5c};
static GhosttyColorRgb palette[256];

static void flush(void) {
  size_t taken = 0;
  while (console.master >= 0 && taken < console.waiting) {
    const ssize_t written = write(console.master, console.unsent + taken, console.waiting - taken);
    if (written <= 0) break;
    taken += (size_t)written;
  }
  console.waiting -= taken;
  if (taken) memmove(console.unsent, console.unsent + taken, console.waiting);
}

// Bytes for the shell, in order: what its input does not take now goes at the next frame, so
// a long paste arrives whole.
static void send(const void *bytes, size_t length) {
  if (console.master < 0) return;
  if (console.waiting + length > console.capacity) {
    const size_t capacity = (console.waiting + length) * 2;
    char *grown = realloc(console.unsent, capacity);
    if (!grown) return;
    console.unsent = grown, console.capacity = capacity;
  }
  memcpy(console.unsent + console.waiting, bytes, length);
  console.waiting += length;
  flush();
}

// The terminal's own answers to the program (cursor position, device attributes, modes).
static void reply(GhosttyTerminal terminal, void *userdata, const uint8_t *data, size_t length) {
  (void)terminal, (void)userdata;
  send(data, length);
}

static bool create(void) {
  if (ghostty_terminal_new(NULL, &console.terminal, 80, 24) != GHOSTTY_SUCCESS ||
      ghostty_key_encoder_new(NULL, &console.encoder) != GHOSTTY_SUCCESS ||
      ghostty_key_event_new(NULL, &console.event) != GHOSTTY_SUCCESS ||
      ghostty_formatter_terminal_new(NULL, &console.selected, console.terminal) != GHOSTTY_SUCCESS ||
      ghostty_selection_gesture_new(NULL, &console.gesture) != GHOSTTY_SUCCESS ||
      ghostty_selection_gesture_event_new(NULL, &console.press, GHOSTTY_SELECTION_GESTURE_EVENT_TYPE_PRESS) != GHOSTTY_SUCCESS ||
      ghostty_selection_gesture_event_new(NULL, &console.drag, GHOSTTY_SELECTION_GESTURE_EVENT_TYPE_DRAG) != GHOSTTY_SUCCESS ||
      ghostty_selection_gesture_event_new(NULL, &console.release, GHOSTTY_SELECTION_GESTURE_EVENT_TYPE_RELEASE) != GHOSTTY_SUCCESS)
    return false;
  // The text Ghostty copies: wrapped lines joined, trailing spaces trimmed.
  ghostty_formatter_set(console.selected, GHOSTTY_FORMATTER_OPT_UNWRAP, &(bool){true});
  ghostty_color_palette_default(palette);
  ghostty_terminal_set(console.terminal, GHOSTTY_TERMINAL_OPT_COLOR_FOREGROUND, &foreground);
  ghostty_terminal_set(console.terminal, GHOSTTY_TERMINAL_OPT_COLOR_BACKGROUND, &background);
  ghostty_terminal_set(console.terminal, GHOSTTY_TERMINAL_OPT_COLOR_CURSOR, &cursor);
  ghostty_terminal_set(console.terminal, GHOSTTY_TERMINAL_OPT_WRITE_PTY, (const void *)reply);
  return true;
}

// Starts the shell ($SHELL, else slop) in cyndi's folder, with TERM and CYNDI_SOCKET, where
// the cyndi command finds this cyndi. False when it cannot.
bool cyndi_console_start(const char *socket) {
  if (console.master >= 0) return true;
  if (!console.terminal && !create()) return false;
  struct winsize size = {console.rows ? console.rows : 24, console.cols ? console.cols : 80, 0, 0};
  int slave;
  if (openpty(&console.master, &slave, NULL, NULL, &size) != 0) return false;
  // The shell holds the slave as 0, 1 and 2 only.
  fcntl(console.master, F_SETFD, FD_CLOEXEC);
  fcntl(slave, F_SETFD, FD_CLOEXEC);
  setenv("TERM", "xterm-256color", 1);
  setenv("CYNDI_SOCKET", socket, 1);
  posix_spawn_file_actions_t actions;
  posix_spawn_file_actions_init(&actions);
  for (int descriptor = 0; descriptor <= 2; descriptor++) posix_spawn_file_actions_adddup2(&actions, slave, descriptor);
  char *shell = getenv("SHELL") ? getenv("SHELL") : "/bin/slop", *arguments[] = {shell, NULL};
  const int failed = posix_spawnp(&console.shell, shell, &actions, NULL, arguments, environ);
  posix_spawn_file_actions_destroy(&actions);
  close(slave);
  if (failed) {
    close(console.master);
    console.master = -1;
    return false;
  }
  fcntl(console.master, F_SETFL, O_NONBLOCK);
  return true;
}

bool cyndi_console_running(void) { return console.master >= 0; }

// Ends the shell: closing the master is its hangup.
void cyndi_console_stop(void) {
  if (console.master < 0) return;
  close(console.master);
  console.master = -1;
  console.waiting = 0;
  waitpid(console.shell, NULL, 0);
  console.shell = 0;
}

// What the shell wrote, into the screen; whether it changed. Its end ends the console.
bool cyndi_console_poll(void) {
  static unsigned char bytes[65536];
  bool changed = false;
  flush();
  while (console.master >= 0) {
    const ssize_t count = read(console.master, bytes, sizeof bytes);
    if (count < 0 && errno == EINTR) continue;
    if (count < 0 && errno == EAGAIN) break;
    changed = true;
    if (count > 0) {
      ghostty_terminal_vt_write(console.terminal, bytes, (size_t)count);
    } else {
      cyndi_console_stop();
      static const char ended[] = "\r\n[the shell ended: the console button starts another]\r\n";
      ghostty_terminal_vt_write(console.terminal, (const uint8_t *)ended, sizeof ended - 1);
    }
  }
  return changed;
}

static GhosttyColorRgb colour(const GhosttyStyleColor *value, GhosttyColorRgb otherwise) {
  if (value->tag == GHOSTTY_STYLE_COLOR_RGB) return value->value.rgb;
  if (value->tag == GHOSTTY_STYLE_COLOR_PALETTE) return palette[value->value.palette];
  return otherwise;
}

static ImU32 rgba(GhosttyColorRgb rgb) { return (ImU32)rgb.r | (ImU32)rgb.g << 8 | (ImU32)rgb.b << 16 | 0xff000000u; }

static int utf8(uint32_t codepoint, char *out) {
  if (codepoint < 0x80) return out[0] = (char)codepoint, 1;
  if (codepoint < 0x800) return out[0] = (char)(0xc0 | codepoint >> 6), out[1] = (char)(0x80 | (codepoint & 0x3f)), 2;
  if (codepoint < 0x10000) {
    out[0] = (char)(0xe0 | codepoint >> 12), out[1] = (char)(0x80 | (codepoint >> 6 & 0x3f));
    return out[2] = (char)(0x80 | (codepoint & 0x3f)), 3;
  }
  out[0] = (char)(0xf0 | codepoint >> 18), out[1] = (char)(0x80 | (codepoint >> 12 & 0x3f));
  return out[2] = (char)(0x80 | (codepoint >> 6 & 0x3f)), out[3] = (char)(0x80 | (codepoint & 0x3f)), 4;
}

// The selection's text, as Ghostty copies it, to the clipboard (the page's, clipboard@0).
static void copy(void) {
  GhosttySelection selection;
  size_t length = 0;
  if (ghostty_terminal_get(console.terminal, GHOSTTY_TERMINAL_DATA_SELECTION, &selection) != GHOSTTY_SUCCESS ||
      ghostty_formatter_set(console.selected, GHOSTTY_FORMATTER_OPT_SELECTION, &selection) != GHOSTTY_SUCCESS) return;
  ghostty_formatter_format_buf(console.selected, NULL, 0, &length);
  char *text = malloc(length + 1);
  if (text && length > 0 && ghostty_formatter_format_buf(console.selected, (uint8_t *)text, length, &length) == GHOSTTY_SUCCESS) {
    text[length] = 0;
    igSetClipboardText(text);
  }
  free(text);
}

// The screen's button pressed, dragged or released: a selection as Ghostty's gestures make it
// (a drag, a double click's word, a triple click's line: presses half a second and four pixels
// apart at most), copied when the button is released. Positions are in 64ths of a pixel, for
// the gesture's whole-pixel cells.
static void select_cells(ImVec2_c origin, float cell_width, float cell_height) {
  const ImGuiIO *io = igGetIO_Nil();
  const bool pressed = igIsItemActivated(), released = igIsItemDeactivated();
  const bool dragged = !pressed && igIsItemActive() && (io->MouseDelta.x != 0 || io->MouseDelta.y != 0);
  if (!pressed && !dragged && !released) return;
  const float column = (io->MousePos.x - origin.x) / cell_width, row = (io->MousePos.y - origin.y) / cell_height;
  const GhosttyPoint point = {.tag = GHOSTTY_POINT_TAG_VIEWPORT, .value = {.coordinate = {
                                  .x = column < 0 ? 0 : column >= console.cols ? console.cols - 1u : (uint16_t)column,
                                  .y = row < 0 ? 0 : row >= console.rows ? console.rows - 1u : (uint32_t)row}}};
  const GhosttySurfacePosition position = {(io->MousePos.x - origin.x) * 64, (io->MousePos.y - origin.y) * 64};
  GhosttyGridRef ref = {0};
  if (ghostty_terminal_grid_ref(console.terminal, point, &ref) != GHOSTTY_SUCCESS) return;
  GhosttySelection selection = {0};
  if (released) {
    ghostty_selection_gesture_event_set(console.release, GHOSTTY_SELECTION_GESTURE_EVENT_OPT_REF, &ref);
    ghostty_selection_gesture_event(console.gesture, console.terminal, console.release, NULL);
    copy();
    return;
  }
  GhosttySelectionGestureEvent event = pressed ? console.press : console.drag;
  ghostty_selection_gesture_event_set(event, GHOSTTY_SELECTION_GESTURE_EVENT_OPT_REF, &ref);
  ghostty_selection_gesture_event_set(event, GHOSTTY_SELECTION_GESTURE_EVENT_OPT_POSITION, &position);
  if (pressed) {
    const uint64_t now = SDL_GetTicks64() * 1000000, interval = 500000000;
    const double distance = 4 * 64;
    ghostty_selection_gesture_event_set(event, GHOSTTY_SELECTION_GESTURE_EVENT_OPT_TIME_NS, &now);
    ghostty_selection_gesture_event_set(event, GHOSTTY_SELECTION_GESTURE_EVENT_OPT_REPEAT_INTERVAL_NS, &interval);
    ghostty_selection_gesture_event_set(event, GHOSTTY_SELECTION_GESTURE_EVENT_OPT_REPEAT_DISTANCE, &distance);
    ghostty_terminal_set(console.terminal, GHOSTTY_TERMINAL_OPT_SELECTION, NULL);
  } else {
    const GhosttySelectionGestureGeometry geometry = {console.cols, (uint32_t)(cell_width * 64), 0,
                                                      (uint32_t)(console.rows * cell_height * 64)};
    ghostty_selection_gesture_event_set(event, GHOSTTY_SELECTION_GESTURE_EVENT_OPT_GEOMETRY, &geometry);
  }
  if (ghostty_selection_gesture_event(console.gesture, console.terminal, event, &selection) == GHOSTTY_SUCCESS)
    ghostty_terminal_set(console.terminal, GHOSTTY_TERMINAL_OPT_SELECTION, &selection);
}

// A column's left edge, on a whole pixel: cells' backgrounds meet with no seam.
static float edge(ImVec2_c origin, float cell_width, int column) { return roundf(origin.x + column * cell_width); }

// The screen in the current window, width by height: it takes as many cells as fit, a click
// gives it the keys, a drag selects and copies, and the wheel scrolls its history. A cell is
// as wide as the font's advance, unrounded, as ImGui lays out each run of text.
void cyndi_console_draw(float width, float height) {
  if (!console.terminal) return;
  const ImVec2_c origin = igGetCursorScreenPos();
  const float cell_width = ImFontBaked_GetCharAdvance(igGetFontBaked(), 'M'), cell_height = igGetTextLineHeight();
  const uint16_t cols = (uint16_t)(width / cell_width > 1 ? width / cell_width : 1);
  const uint16_t rows = (uint16_t)(height / cell_height > 1 ? height / cell_height : 1);
  if (cols != console.cols || rows != console.rows) {
    console.cols = cols, console.rows = rows;
    ghostty_terminal_resize(console.terminal, cols, rows, (uint32_t)cell_width, (uint32_t)cell_height);
    const struct winsize size = {rows, cols, 0, 0};
    if (console.master >= 0) ioctl(console.master, TIOCSWINSZ, &size);
  }
  igInvisibleButton("##console", (ImVec2_c){width, height}, 0);
  console.focused = igIsItemFocused();
  select_cells(origin, cell_width, cell_height);
  const float wheel = igGetIO_Nil()->MouseWheel;
  if (igIsItemHovered(0) && wheel != 0) {
    GhosttyTerminalScrollViewport scroll = {.tag = GHOSTTY_TERMINAL_SCROLL_VIEWPORT_DELTA};
    scroll.value.delta = (intptr_t)(-3 * wheel);
    ghostty_terminal_scroll_viewport(console.terminal, scroll);
  }
  GhosttySelection selection;
  const bool selecting = ghostty_terminal_get(console.terminal, GHOSTTY_TERMINAL_DATA_SELECTION, &selection) == GHOSTTY_SUCCESS;
  ImDrawList *list = igGetWindowDrawList();
  char run[1024];
  for (uint16_t row = 0; row < rows; row++) {
    const float y = origin.y + row * cell_height;
    // Cells of one colour drawn as one string: the font is monospaced.
    int length = 0;
    uint16_t first = 0;
    GhosttyColorRgb ink = foreground;
    for (uint16_t column = 0; column <= cols; column++) {
      GhosttyGridRef ref = {0};
      GhosttyCell cell = 0;
      GhosttyStyle style = {0};
      bool text = false;
      uint32_t codepoint = 0;
      const GhosttyPoint point = {.tag = GHOSTTY_POINT_TAG_VIEWPORT, .value = {.coordinate = {.x = column, .y = row}}};
      const bool known = column < cols && ghostty_terminal_grid_ref(console.terminal, point, &ref) == GHOSTTY_SUCCESS &&
                         ghostty_grid_ref_cell(&ref, &cell) == GHOSTTY_SUCCESS &&
                         ghostty_grid_ref_style(&ref, &style) == GHOSTTY_SUCCESS;
      GhosttyColorRgb fg = foreground, bg = background;
      if (known) {
        fg = colour(&style.fg_color, foreground);
        bg = colour(&style.bg_color, background);
        GhosttyCellContentTag content = GHOSTTY_CELL_CONTENT_CODEPOINT;
        ghostty_cell_get(cell, GHOSTTY_CELL_DATA_CONTENT_TAG, &content);
        // An erased cell keeps its background in the cell.
        if (content == GHOSTTY_CELL_CONTENT_BG_COLOR_RGB) ghostty_cell_get(cell, GHOSTTY_CELL_DATA_COLOR_RGB, &bg);
        if (content == GHOSTTY_CELL_CONTENT_BG_COLOR_PALETTE) {
          GhosttyColorPaletteIndex index = 0;
          ghostty_cell_get(cell, GHOSTTY_CELL_DATA_COLOR_PALETTE, &index);
          bg = palette[index];
        }
        if (style.flags & GHOSTTY_STYLE_FLAG_INVERSE) {
          const GhosttyColorRgb swapped = fg;
          fg = bg, bg = swapped;
        }
        bool selected = false;
        if (selecting) ghostty_terminal_selection_contains(console.terminal, &selection, point, &selected);
        // Selected cells in the cursor's colour, as Dolly's terminal draws them.
        if (selected) fg = background, bg = cursor;
        if (style.flags & GHOSTTY_STYLE_FLAG_FAINT)
          fg = (GhosttyColorRgb){(fg.r + background.r) / 2, (fg.g + background.g) / 2, (fg.b + background.b) / 2};
        ghostty_cell_get(cell, GHOSTTY_CELL_DATA_HAS_TEXT, &text);
        if (text && !(style.flags & GHOSTTY_STYLE_FLAG_INVISIBLE)) ghostty_cell_get(cell, GHOSTTY_CELL_DATA_CODEPOINT, &codepoint);
        const float x = edge(origin, cell_width, column), right = edge(origin, cell_width, column + 1);
        if (memcmp(&bg, &background, sizeof bg) != 0)
          ImDrawList_AddRectFilled(list, (ImVec2_c){x, y}, (ImVec2_c){right, y + cell_height}, rgba(bg), 0, 0);
        if (GHOSTTY_STYLE_UNDERLINE(style) != GHOSTTY_SGR_UNDERLINE_NONE)
          ImDrawList_AddLine(list, (ImVec2_c){x, y + cell_height - 1}, (ImVec2_c){right, y + cell_height - 1}, rgba(fg), 1);
      }
      if (length > 0 && (!known || memcmp(&fg, &ink, sizeof fg) != 0 || length + 4 >= (int)sizeof run)) {
        ImDrawList_AddText_Vec2(list, (ImVec2_c){origin.x + first * cell_width, y}, rgba(ink), run, run + length);
        length = 0;
      }
      if (!known) continue;
      if (length == 0) first = column, ink = fg;
      length += utf8(codepoint ? codepoint : ' ', run + length);
    }
  }
  // The cursor, a block when the console has the keys, else its outline.
  bool visible = false, active = false;
  uint16_t x = 0, y = 0;
  ghostty_terminal_get(console.terminal, GHOSTTY_TERMINAL_DATA_CURSOR_VISIBLE, &visible);
  ghostty_terminal_get(console.terminal, GHOSTTY_TERMINAL_DATA_VIEWPORT_ACTIVE, &active);
  ghostty_terminal_get(console.terminal, GHOSTTY_TERMINAL_DATA_CURSOR_X, &x);
  ghostty_terminal_get(console.terminal, GHOSTTY_TERMINAL_DATA_CURSOR_Y, &y);
  if (visible && active && console.master >= 0) {
    const ImVec2_c at = {edge(origin, cell_width, x), origin.y + y * cell_height};
    const ImVec2_c to = {edge(origin, cell_width, x + 1), at.y + cell_height};
    if (console.focused) ImDrawList_AddRectFilled(list, at, to, rgba(cursor) & 0x90ffffffu, 0, 0);
    else ImDrawList_AddRect(list, at, to, rgba(cursor), 0, 1, 0);
  }
}

bool cyndi_console_focused(void) { return console.focused && console.master >= 0; }

static GhosttyKey key_of(SDL_Scancode code) {
  if (code >= SDL_SCANCODE_A && code <= SDL_SCANCODE_Z) return (GhosttyKey)(GHOSTTY_KEY_A + (code - SDL_SCANCODE_A));
  if (code >= SDL_SCANCODE_1 && code <= SDL_SCANCODE_9) return (GhosttyKey)(GHOSTTY_KEY_DIGIT_1 + (code - SDL_SCANCODE_1));
  if (code >= SDL_SCANCODE_F1 && code <= SDL_SCANCODE_F12) return (GhosttyKey)(GHOSTTY_KEY_F1 + (code - SDL_SCANCODE_F1));
  switch (code) {
  case SDL_SCANCODE_0: return GHOSTTY_KEY_DIGIT_0;
  case SDL_SCANCODE_RETURN: case SDL_SCANCODE_KP_ENTER: return GHOSTTY_KEY_ENTER;
  case SDL_SCANCODE_ESCAPE: return GHOSTTY_KEY_ESCAPE;
  case SDL_SCANCODE_BACKSPACE: return GHOSTTY_KEY_BACKSPACE;
  case SDL_SCANCODE_TAB: return GHOSTTY_KEY_TAB;
  case SDL_SCANCODE_SPACE: return GHOSTTY_KEY_SPACE;
  case SDL_SCANCODE_MINUS: return GHOSTTY_KEY_MINUS;
  case SDL_SCANCODE_EQUALS: return GHOSTTY_KEY_EQUAL;
  case SDL_SCANCODE_LEFTBRACKET: return GHOSTTY_KEY_BRACKET_LEFT;
  case SDL_SCANCODE_RIGHTBRACKET: return GHOSTTY_KEY_BRACKET_RIGHT;
  case SDL_SCANCODE_BACKSLASH: return GHOSTTY_KEY_BACKSLASH;
  case SDL_SCANCODE_SEMICOLON: return GHOSTTY_KEY_SEMICOLON;
  case SDL_SCANCODE_APOSTROPHE: return GHOSTTY_KEY_QUOTE;
  case SDL_SCANCODE_GRAVE: return GHOSTTY_KEY_BACKQUOTE;
  case SDL_SCANCODE_COMMA: return GHOSTTY_KEY_COMMA;
  case SDL_SCANCODE_PERIOD: return GHOSTTY_KEY_PERIOD;
  case SDL_SCANCODE_SLASH: return GHOSTTY_KEY_SLASH;
  case SDL_SCANCODE_INSERT: return GHOSTTY_KEY_INSERT;
  case SDL_SCANCODE_DELETE: return GHOSTTY_KEY_DELETE;
  case SDL_SCANCODE_HOME: return GHOSTTY_KEY_HOME;
  case SDL_SCANCODE_END: return GHOSTTY_KEY_END;
  case SDL_SCANCODE_PAGEUP: return GHOSTTY_KEY_PAGE_UP;
  case SDL_SCANCODE_PAGEDOWN: return GHOSTTY_KEY_PAGE_DOWN;
  case SDL_SCANCODE_UP: return GHOSTTY_KEY_ARROW_UP;
  case SDL_SCANCODE_DOWN: return GHOSTTY_KEY_ARROW_DOWN;
  case SDL_SCANCODE_LEFT: return GHOSTTY_KEY_ARROW_LEFT;
  case SDL_SCANCODE_RIGHT: return GHOSTTY_KEY_ARROW_RIGHT;
  default: return GHOSTTY_KEY_UNIDENTIFIED;
  }
}

typedef struct {
  const char *text;
  size_t length;
} Pasted;

static bool read_pasted(void *userdata, GhosttyString mime, GhosttyWriter writer) {
  (void)mime;
  const Pasted *pasted = userdata;
  return pasted->length == 0 || writer.write(writer.userdata, (const uint8_t *)pasted->text, pasted->length);
}

// Ctrl+Shift+V or Cmd+V: what the page pasted (clipboard@0, as the editor's Ctrl+V), framed as
// the program asked (bracketed paste).
static void paste(void) {
  const char *text = igGetClipboardText();
  if (!text || !*text) return;
  static const uint8_t plain[] = "text/plain";
  const GhosttyString mime = {.ptr = plain, .len = sizeof plain - 1};
  const Pasted pasted = {text, strlen(text)};
  const GhosttyPaste request = {.size = sizeof request, .location = GHOSTTY_CLIPBOARD_LOCATION_STANDARD,
                                .source = GHOSTTY_PASTE_SOURCE_CLIPBOARD, .mimes = &mime, .mimes_len = 1,
                                .reader = {.read = read_pasted, .userdata = (void *)&pasted}, .allow_unsafe = true};
  ghostty_terminal_paste(console.terminal, &request, NULL);
}

static void to_bottom(void) {
  ghostty_terminal_scroll_viewport(console.terminal, (GhosttyTerminalScrollViewport){.tag = GHOSTTY_TERMINAL_SCROLL_VIEWPORT_BOTTOM});
}

// An event for the console while it has the keys (true: taken). Text goes as typed; a chord or
// a key that types nothing goes through Ghostty's encoder.
bool cyndi_console_key(const SDL_Event *event) {
  if (!cyndi_console_focused()) return false;
  if (event->type == SDL_TEXTINPUT) {
    send(event->text.text, strlen(event->text.text));
    to_bottom();
    return true;
  }
  if (event->type == SDL_KEYUP) return true;
  if (event->type != SDL_KEYDOWN) return false;
  const SDL_Keysym keysym = event->key.keysym;
  const GhosttyKey key = key_of(keysym.scancode);
  const uint32_t unshifted = keysym.sym >= 32 && keysym.sym < 127 ? (uint32_t)keysym.sym : 0;
  const bool chord = keysym.mod & (KMOD_CTRL | KMOD_ALT);
  if (key == GHOSTTY_KEY_V && ((keysym.mod & KMOD_CTRL && keysym.mod & KMOD_SHIFT) || keysym.mod & KMOD_GUI)) {
    paste();
    to_bottom();
    return true;
  }
  if (key == GHOSTTY_KEY_UNIDENTIFIED || (unshifted && !chord)) return true;
  GhosttyMods mods = 0;
  if (keysym.mod & KMOD_SHIFT) mods |= GHOSTTY_MODS_SHIFT;
  if (keysym.mod & KMOD_CTRL) mods |= GHOSTTY_MODS_CTRL;
  if (keysym.mod & KMOD_ALT) mods |= GHOSTTY_MODS_ALT;
  if (keysym.mod & KMOD_GUI) mods |= GHOSTTY_MODS_SUPER;
  char text[2] = {(char)unshifted, 0};
  if ((keysym.mod & KMOD_SHIFT) && unshifted >= 'a' && unshifted <= 'z') text[0] = (char)(unshifted - 32);
  ghostty_key_event_set_action(console.event, event->key.repeat ? GHOSTTY_KEY_ACTION_REPEAT : GHOSTTY_KEY_ACTION_PRESS);
  ghostty_key_event_set_key(console.event, key);
  ghostty_key_event_set_mods(console.event, mods);
  ghostty_key_event_set_consumed_mods(console.event, 0);
  ghostty_key_event_set_composing(console.event, false);
  ghostty_key_event_set_utf8(console.event, (GhosttyString){.ptr = (const uint8_t *)text, .len = unshifted ? 1 : 0});
  ghostty_key_event_set_unshifted_codepoint(console.event, unshifted);
  ghostty_key_encoder_set_from_terminal(console.encoder, console.terminal);
  uint8_t bytes[128];
  size_t written = 0;
  if (ghostty_key_encoder_encode(console.encoder, console.event, bytes, sizeof bytes, &written) == GHOSTTY_SUCCESS)
    send(bytes, written);
  // An Alt chord's text event repeats the key: the encoder sent it.
  SDL_Event next;
  if ((keysym.mod & KMOD_ALT) && unshifted && SDL_PeepEvents(&next, 1, SDL_PEEKEVENT, SDL_TEXTINPUT, SDL_TEXTINPUT) == 1)
    SDL_PeepEvents(&next, 1, SDL_GETEVENT, SDL_TEXTINPUT, SDL_TEXTINPUT);
  to_bottom();
  return true;
}
