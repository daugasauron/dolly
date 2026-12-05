// What cyndi.zig leaves to C: ImGuiIO, ImGuiPlatformIO and ImGui's internal
// state, which Zig's translation of cimgui.h cannot hold (they point at
// ImGuiContext, an opaque type there), SIGPIPE, and the editor, a multiline
// field whose callback grows its buffer, indents a new line as the one before
// it (four more after a colon), types four spaces for Tab, and moves the
// cursor or inserts text when the program asks; its text is drawn coloured.
#define CIMGUI_DEFINE_ENUMS_AND_STRUCTS
#include "cimgui.h"
#include <dolly/clipboard.h>
#include <float.h>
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

// Python in the palette's colours: keywords in the accent, builtins and
// decorators in its darker shade, literals in the alert's, comments quiet.
#define RGB(r, g, b) ((ImU32)(r) | (ImU32)(g) << 8 | (ImU32)(b) << 16 | 0xff000000u)
enum { PLAIN, KEYWORD, BUILTIN, LITERAL, COMMENT };
static const ImU32 colours[] = {
  [PLAIN] = RGB(0xe8, 0xe3, 0xd7), [KEYWORD] = RGB(0xf2, 0xd4, 0x5c), [BUILTIN] = RGB(0xc4, 0xab, 0x4b),
  [LITERAL] = RGB(0xe9, 0x87, 0x73), [COMMENT] = RGB(0x77, 0x73, 0x6c),
};
static const char *const keywords[] = {
  "False", "None", "True", "and", "as", "assert", "async", "await", "break", "class", "continue", "def", "del",
  "elif", "else", "except", "finally", "for", "from", "global", "if", "import", "in", "is", "lambda",
  "nonlocal", "not", "or", "pass", "raise", "return", "try", "while", "with", "yield", NULL,
};
static const char *const builtins[] = {
  "abs", "all", "any", "ascii", "bin", "bool", "breakpoint", "bytearray", "bytes", "callable", "chr",
  "classmethod", "compile", "complex", "delattr", "dict", "dir", "divmod", "enumerate", "eval", "exec",
  "filter", "float", "format", "frozenset", "getattr", "globals", "hasattr", "hash", "help", "hex", "id",
  "input", "int", "isinstance", "issubclass", "iter", "len", "list", "locals", "map", "max", "memoryview",
  "min", "next", "object", "oct", "open", "ord", "pow", "print", "property", "range", "repr", "reversed",
  "round", "set", "setattr", "slice", "sorted", "staticmethod", "str", "sum", "super", "tuple", "type",
  "vars", "zip", "Exception", "self", "show", NULL,
};

static int among(const char *const *words, const char *begin, const char *end) {
  for (; *words; words++)
    if (strlen(*words) == (size_t)(end - begin) && memcmp(*words, begin, end - begin) == 0) return 1;
  return 0;
}

static int name_start(unsigned char c) { return c == '_' || (c | 32) - 'a' < 26u || c >= 0x80; }
static int name_part(unsigned char c) { return name_start(c) || c - '0' < 10u; }

// Where a line's text goes: the draw list (none above the visible lines,
// which are scanned for their strings alone), the x of the next token, its y.
typedef struct { ImDrawList *list; ImFont *font; float size, x, y; } Pen;

static void put(Pen *pen, const char *begin, const char *end, int kind) {
  if (!pen->list || begin == end) return;
  ImDrawList_AddText_Vec2(pen->list, (ImVec2_c){pen->x, pen->y}, colours[kind], begin, end);
  pen->x += ImFont_CalcTextSizeA(pen->font, pen->size, FLT_MAX, 0, begin, end, NULL).x;
}

// The three quotes that close a triple-quoted string, or NULL.
static const char *closing(const char *p, const char *end, char quote) {
  for (; end - p >= 3; p++) {
    if (*p == '\\') p++;
    else if (p[0] == quote && p[1] == quote && p[2] == quote) return p;
  }
  return NULL;
}

// One line, from inside a triple-quoted string when quote is its quote;
// the quote the next line starts inside, or 0.
static char line(Pen *pen, const char *p, const char *end, char quote) {
  const char *first = p;
  while (first < end && (*first == ' ' || *first == '\t')) first++;
  while (p < end || quote) {
    const char *token = p;
    if (quote) {
      const char *close = closing(p, end, quote);
      if (!close) return put(pen, p, end, LITERAL), quote;
      put(pen, p, close + 3, LITERAL);
      p = close + 3;
      quote = 0;
      continue;
    }
    const char *mark = p;
    while (mark < end && mark - p < 2 && strchr("rRbBuUfF", *mark)) mark++;
    if (mark < end && (*mark == '\'' || *mark == '"')) {
      if (end - mark >= 3 && mark[1] == *mark && mark[2] == *mark) {
        p = mark + 3;
        quote = *mark;
        put(pen, token, p, LITERAL);
        continue;
      }
      for (p = mark + 1; p < end && *p != *mark; p++) if (*p == '\\') p++;
      p = p < end ? p + 1 : end;
      put(pen, token, p, LITERAL);
    } else if (*p == '#') {
      put(pen, p, end, COMMENT);
      return 0;
    } else if (*p == '@' && p == first) {
      for (p++; p < end && (name_part(*p) || *p == '.'); p++) {}
      put(pen, token, p, BUILTIN);
    } else if ((unsigned char)*p - '0' < 10u) {
      for (p++; p < end && (name_part(*p) || *p == '.' || ((*p == '+' || *p == '-') && (p[-1] | 32) == 'e')); p++) {}
      put(pen, token, p, LITERAL);
    } else if (name_start(*p)) {
      while (p < end && name_part(*p)) p++;
      put(pen, token, p, among(keywords, token, p) ? KEYWORD : among(builtins, token, p) ? BUILTIN : PLAIN);
    } else {
      for (p++; p < end && !name_start(*p) && (unsigned char)*p - '0' >= 10u && !strchr("#'\"@", *p); p++) {}
      put(pen, token, p, PLAIN);
    }
  }
  return 0;
}

// The field's visible lines, where ImGui would draw them: in the window it
// makes for the field (named for its ID), past the frame's padding, scrolled
// as it is, and sideways only while it is edited.
static void highlight(ImGuiID id) {
  char name[256];
  snprintf(name, sizeof name, "%s/##file_%08X", igGetCurrentWindow()->Name, id);
  ImGuiWindow *field = igFindWindowByName(name);
  if (!field) return;
  const ImGuiContext *g = igGetCurrentContext();
  const ImVec2_c padding = igGetStyle()->FramePadding;
  const float size = igGetFontSize();
  const float sideways = editor.active && g->InputTextState.ID == id ? g->InputTextState.Scroll.x : 0;
  const int first = (int)(field->Scroll.y / size) - 1, last = (int)((field->Scroll.y + field->Size.y) / size) + 1;
  Pen pen = {NULL, igGetFont(), size, 0, 0};
  ImDrawList_PushClipRect(field->DrawList, field->InnerClipRect.Min, field->InnerClipRect.Max, true);
  const char *p = editor.text, *end = editor.text + editor.length;
  char quote = 0;
  for (int number = 0; number <= last; number++) {
    const char *eol = memchr(p, '\n', end - p);
    if (!eol) eol = end;
    pen.list = number >= first ? field->DrawList : NULL;
    pen.x = field->Pos.x + padding.x - sideways;
    pen.y = field->Pos.y + padding.y - field->Scroll.y + number * size;
    quote = line(&pen, p, eol, quote);
    if (eol == end) break;
    p = eol + 1;
  }
  ImDrawList_PopClipRect(field->DrawList);
}

// The field, filling width by height; whether its text changed.
bool cyndi_editor(float width, float height) {
  if (!editor.text && !grow(0)) return false;
  // The field takes the buffer back while it is not being edited.
  if (editor.insert && !editor.active) insert_now();
  editor.active = 0;
  // The field draws no text: highlight() draws it, coloured.
  igPushStyleColor_U32(ImGuiCol_Text, 0);
  const bool changed = igInputTextMultiline("##file", editor.text, editor.capacity, (ImVec2_c){width, height},
      ImGuiInputTextFlags_AllowTabInput | ImGuiInputTextFlags_CallbackResize | ImGuiInputTextFlags_CallbackCharFilter |
      ImGuiInputTextFlags_CallbackAlways, callback, NULL);
  igPopStyleColor(1);
  editor.length = (int)strlen(editor.text);
  highlight(igGetItemID());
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
