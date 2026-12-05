// What cyndi.zig leaves to C: ImGuiIO, ImGuiPlatformIO and ImGuiListClipper,
// which Zig's translation of cimgui.h cannot hold (they point at ImGuiContext,
// an opaque type there), SIGPIPE, and the editor, a
// multiline field whose callback grows its buffer, indents a new line as the
// one before it (four more after a colon), types four spaces for Tab, and
// moves the cursor or inserts text when the program asks.
#define CIMGUI_DEFINE_ENUMS_AND_STRUCTS
#include "cimgui.h"
#include <dolly/clipboard.h>
#include <signal.h>
#include <stdlib.h>
#include <string.h>
#include <termios.h>
#include <unistd.h>

void cyndi_io(const char *font, float pixels) {
  // A kernel that ended is a failed write, not the end of cyndi.
  signal(SIGPIPE, SIG_IGN);
  ImGuiIO *io = igGetIO_Nil();
  io->IniFilename = NULL;
  if (access(font, R_OK) == 0) ImFontAtlas_AddFontFromFileTTF(io->Fonts, font, pixels, NULL, NULL);
}

// On the page, without an X server. The terminal's interrupt key is a key
// like the others, Ctrl+C copying, and ImGui's clipboard is the page's
// (clipboard@0): SDL's driver for the page has neither.
static struct termios terminal;
static void restore_terminal(void) { tcsetattr(0, TCSANOW, &terminal); }
static uint64_t clipboard;
static char *pasted;

static const char *page_clipboard(ImGuiContext *context) {
  (void)context;
  const int64_t length = dolly_clipboard_read(clipboard, NULL, 0);
  char *text = length < 0 ? NULL : realloc(pasted, (size_t)length + 1);
  if (!text) return "";
  pasted = text;
  const int64_t read = dolly_clipboard_read(clipboard, pasted, (size_t)length);
  pasted[read < 0 ? 0 : read < length ? read : length] = 0;
  return pasted;
}

static void set_page_clipboard(ImGuiContext *context, const char *text) {
  (void)context;
  const size_t length = strlen(text);
  dolly_clipboard_write(clipboard, text, length < DOLLY_CLIPBOARD_CAPACITY ? length : DOLLY_CLIPBOARD_CAPACITY);
}

void cyndi_page(void) {
  struct termios keys;
  if (isatty(0) && tcgetattr(0, &terminal) == 0) {
    keys = terminal;
    keys.c_lflag &= ~ISIG;
    if (tcsetattr(0, TCSANOW, &keys) == 0) atexit(restore_terminal);
  }
  if (dolly_clipboard_acquire(&clipboard) == 0) {
    ImGuiPlatformIO *platform = igGetPlatformIO_Nil();
    platform->Platform_GetClipboardTextFn = page_clipboard;
    platform->Platform_SetClipboardTextFn = set_page_clipboard;
  }
}

static struct {
  char *text;
  int length, capacity, cursor, active;
  int newline, tab, move; // What the callback does next: indent, spaces, the cursor's move.
  char *insert;           // Text to insert at offset `at`, as one edit.
  int at;
} editor = {.move = -1};

static int grow(int length) {
  if (length + 1 <= editor.capacity) return 1;
  int capacity = editor.capacity ? editor.capacity : 4096;
  while (capacity < length + 1) capacity *= 2;
  char *text = realloc(editor.text, capacity);
  if (!text) return 0;
  editor.text = text;
  editor.capacity = capacity;
  return 1;
}

static int callback(ImGuiInputTextCallbackData *data) {
  if (data->EventFlag == ImGuiInputTextFlags_CallbackResize) {
    if (grow(data->BufTextLen)) data->BufSize = editor.capacity;
    data->Buf = editor.text;
  } else if (data->EventFlag == ImGuiInputTextFlags_CallbackCharFilter) {
    if (data->EventChar == '\n') editor.newline = 1;
    if (data->EventChar == '\t') data->EventChar = ' ', editor.tab = 3;
  } else if (data->EventFlag == ImGuiInputTextFlags_CallbackAlways) {
    editor.active = 1;
    if (editor.newline && data->CursorPos > 0) {
      const char *line = data->Buf + data->CursorPos - 1, *start = line;
      while (start > data->Buf && start[-1] != '\n') start--;
      int indent = 0;
      while (start + indent < line && (start[indent] == ' ' || start[indent] == '\t')) indent++;
      const char *end = line;
      while (end > start && end[-1] == ' ') end--;
      char indentation[256];
      const int count = indent + (end > start && end[-1] == ':' ? 4 : 0);
      if (count > 0 && count < (int)sizeof indentation) {
        memcpy(indentation, start, indent);
        memset(indentation + indent, ' ', count - indent);
        ImGuiInputTextCallbackData_InsertChars(data, data->CursorPos, indentation, indentation + count);
      }
    }
    static const char spaces[] = "   ";
    if (editor.tab) ImGuiInputTextCallbackData_InsertChars(data, data->CursorPos, spaces, spaces + editor.tab);
    editor.newline = editor.tab = 0;
    if (editor.move >= 0 && editor.move <= data->BufTextLen) data->CursorPos = data->SelectionStart = data->SelectionEnd = editor.move;
    editor.move = -1;
    if (editor.insert) {
      const int cursor = data->CursorPos;
      ImGuiInputTextCallbackData_InsertChars(data, editor.at, editor.insert, NULL);
      data->CursorPos = data->SelectionStart = data->SelectionEnd = cursor >= editor.at ? cursor + (int)strlen(editor.insert) : cursor;
      free(editor.insert);
      editor.insert = NULL;
    }
    editor.cursor = data->CursorPos;
  }
  return 0;
}

// An insertion into the text of a field that is not being edited.
static void insert_now(void) {
  const int length = (int)strlen(editor.insert);
  if (grow(editor.length + length)) {
    memmove(editor.text + editor.at + length, editor.text + editor.at, editor.length - editor.at + 1);
    memcpy(editor.text + editor.at, editor.insert, length);
    editor.length += length;
    if (editor.cursor >= editor.at) editor.cursor += length;
  }
  free(editor.insert);
  editor.insert = NULL;
}

// The field, filling width by height; whether its text changed.
bool cyndi_editor(float width, float height) {
  if (!editor.text && !grow(0)) return false;
  // The field takes the buffer back while it is not being edited.
  if (editor.insert && !editor.active) insert_now();
  editor.active = 0;
  const bool changed = igInputTextMultiline("##file", editor.text, editor.capacity, (ImVec2_c){width, height},
      ImGuiInputTextFlags_AllowTabInput | ImGuiInputTextFlags_CallbackResize | ImGuiInputTextFlags_CallbackCharFilter |
      ImGuiInputTextFlags_CallbackAlways, callback, NULL);
  editor.length = (int)strlen(editor.text);
  return changed;
}

bool cyndi_editor_load(const char *text, size_t length) {
  if (!grow((int)length)) return false;
  memcpy(editor.text, text, length);
  editor.text[length] = 0;
  editor.length = (int)length;
  return true;
}

const char *cyndi_editor_text(void) { return editor.text ? editor.text : ""; }
size_t cyndi_editor_length(void) { return (size_t)editor.length; }
// Where the cursor is, or goes on the next frame: keys may come faster than frames.
size_t cyndi_editor_cursor(void) { return (size_t)(editor.move >= 0 ? editor.move : editor.cursor); }

// Moves the cursor of the field being edited; of another, the next run's place.
void cyndi_editor_move(size_t offset) {
  if (editor.active) editor.move = (int)offset;
  else editor.cursor = (int)offset;
}

// Inserts text at offset on the next frame: as an edit of the active field,
// else in its buffer.
void cyndi_editor_insert(size_t offset, const char *text) {
  free(editor.insert);
  editor.insert = strdup(text);
  editor.at = (int)offset;
}

// Whether ImGui holds input it has not taken: it takes a key a frame, so a
// burst of keys takes frames of its own.
bool cyndi_input_queued(void) { return igGetCurrentContext()->InputEventsQueue.Size > 0; }

// The rows of a table's list that its scrolled view shows, a range a step.
static ImGuiListClipper *clipper;

void cyndi_clip_begin(int count) {
  clipper = ImGuiListClipper_ImGuiListClipper();
  ImGuiListClipper_Begin(clipper, count, -1);
}

bool cyndi_clip_step(int *first, int *last) {
  if (ImGuiListClipper_Step(clipper)) {
    *first = clipper->DisplayStart;
    *last = clipper->DisplayEnd;
    return true;
  }
  ImGuiListClipper_destroy(clipper);
  return false;
}
