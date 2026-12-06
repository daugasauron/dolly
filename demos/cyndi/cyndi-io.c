// What cyndi.zig leaves to C: ImGuiIO, ImGuiPlatformIO and ImGui's internal
// state, which Zig's translation of cimgui.h cannot hold (they point at
// ImGuiContext, an opaque type there), SIGPIPE, and the editor, a multiline
// field whose callback grows its buffer, indents a new line as the one before
// it (four more after a colon), types four spaces for Tab, and moves the
// cursor or inserts text when the program asks; its text is drawn coloured, and
// vim's keys edit it when vim is on.
#define CIMGUI_DEFINE_ENUMS_AND_STRUCTS
#include "cimgui.h"
#include <SDL.h>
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
  char *whole;            // Text to replace the field's while it is edited.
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

static int blank(char c) { return c == ' ' || c == '\t'; }

// The indentation of the line after the one from start to end: its own, four more after a colon.
static int indentation(const char *start, const char *end, char out[256]) {
  int indent = 0;
  while (start + indent < end && blank(start[indent])) indent++;
  while (end > start && end[-1] == ' ') end--;
  const int count = indent + (end > start && end[-1] == ':' ? 4 : 0);
  if (count >= 256) return 0;
  memcpy(out, start, indent);
  memset(out + indent, ' ', count - indent);
  return count;
}

static void vim_run(ImGuiInputTextCallbackData *data);

static int callback(ImGuiInputTextCallbackData *data) {
  if (data->EventFlag == ImGuiInputTextFlags_CallbackResize) {
    if (grow(data->BufTextLen)) data->BufSize = editor.capacity;
    data->Buf = editor.text;
  } else if (data->EventFlag == ImGuiInputTextFlags_CallbackCharFilter) {
    if (data->EventChar == '\n') editor.newline = 1;
    if (data->EventChar == '\t') data->EventChar = ' ', editor.tab = 3;
  } else if (data->EventFlag == ImGuiInputTextFlags_CallbackAlways) {
    editor.active = 1;
    if (editor.whole) {
      const int cursor = data->CursorPos;
      ImGuiInputTextCallbackData_DeleteChars(data, 0, data->BufTextLen);
      ImGuiInputTextCallbackData_InsertChars(data, 0, editor.whole, NULL);
      data->CursorPos = data->SelectionStart = data->SelectionEnd = cursor < data->BufTextLen ? cursor : data->BufTextLen;
      free(editor.whole);
      editor.whole = NULL;
    }
    if (editor.newline && data->CursorPos > 0) {
      const char *line = data->Buf + data->CursorPos - 1, *start = line;
      while (start > data->Buf && start[-1] != '\n') start--;
      char indent[256];
      const int count = indentation(start, line, indent);
      if (count > 0) ImGuiInputTextCallbackData_InsertChars(data, data->CursorPos, indent, indent + count);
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
    vim_run(data);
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

// Vim's keys, a few (README.md lists them), while the toolbar's vim is on. A key that normal or
// ":" mode takes waits for the field's next callback, which acts on it once ImGui has taken the
// keys before it; no event is taken meanwhile (cyndi_vim_busy), so the keys after it go where the
// mode it leaves sends them. u and Ctrl-R undo and redo vim's changes, from a list of its own.
enum { VIM_OFF, VIM_NORMAL, VIM_INSERT, VIM_COMMAND, VIM_VISUAL };
typedef struct { int at, cursor; char *before, *after; } Change;
static struct {
  int mode, save, repeating;
  char queued[64], keys[32], command[64], last[32];
  char *typed;        // what the last insert typed, for "."
  int insert_at;      // where it began
  int anchor;         // visual mode's other end
  int visual_lines;   // whether it selects whole lines (V)
  char *put;          // the register
  int lines;          // whether it holds whole lines
  char *before;       // the text before the change being made, and its cursor
  int before_cursor;
  Change *changes;
  int count, done;
} vim;

static int line_start(const char *b, int at) {
  while (at > 0 && b[at - 1] != '\n') at--;
  return at;
}
static int line_end(const char *b, int length, int at) {
  while (at < length && b[at] != '\n') at++;
  return at;
}
static int nonblank(const char *b, int length, int at) {
  while (at < length && blank(b[at])) at++;
  return at;
}
static int back(const char *b, int at) {
  do at--; while (at > 0 && ((unsigned char)b[at] & 0xc0) == 0x80);
  return at;
}
static int forth(const char *b, int length, int at) {
  do at++; while (at < length && ((unsigned char)b[at] & 0xc0) == 0x80);
  return at;
}
// What a word is made of: 0 a blank or a line end, 1 a name's characters, 2 the others.
static int kind(const char *b, int length, int at) {
  if (at >= length || blank(b[at]) || b[at] == '\n') return 0;
  return name_part((unsigned char)b[at]) ? 1 : 2;
}
static int empty_line(const char *b, int at) { return b[at] == '\n' && at > 0 && b[at - 1] == '\n'; }
static int word(const char *b, int length, int at) {
  const int was = kind(b, length, at);
  if (was) while (kind(b, length, at) == was) at++;
  while (at < length && !kind(b, length, at) && !empty_line(b, at)) at++;
  return at;
}
static int word_back(const char *b, int length, int at) {
  if (at > 0) at--;
  while (at > 0 && !kind(b, length, at) && !empty_line(b, at)) at--;
  const int was = kind(b, length, at);
  if (was) while (at > 0 && kind(b, length, at - 1) == was) at--;
  return at;
}
static int last_of_word(const char *b, int length, int at) {
  const int was = kind(b, length, at);
  if (was) while (kind(b, length, at + 1) == was) at++;
  return at;
}
static int word_end(const char *b, int length, int at) {
  if (at < length) at++;
  while (at < length && !kind(b, length, at)) at++;
  return last_of_word(b, length, at);
}
// The start of line number (from 1), or of the last line.
static int line_number(const char *b, int length, int number) {
  int at = 0;
  for (int n = 1; n < number; n++) {
    const int end = line_end(b, length, at);
    if (end >= length) break;
    at = end + 1;
  }
  return at;
}

static void replace(ImGuiInputTextCallbackData *data, int at, int length, const char *text, int size) {
  if (length > 0) ImGuiInputTextCallbackData_DeleteChars(data, at, length);
  if (size > 0) ImGuiInputTextCallbackData_InsertChars(data, at, text, text + size);
}

static void forget(void) {
  for (int n = 0; n < vim.count; n++) free(vim.changes[n].before), free(vim.changes[n].after);
  vim.count = vim.done = 0;
  free(vim.before);
  vim.before = NULL;
}
// A change begins: the text before it, kept until it ends.
static void changing(ImGuiInputTextCallbackData *data) {
  if (vim.before) return;
  vim.before = strndup(data->Buf, data->BufTextLen);
  vim.before_cursor = data->CursorPos;
}
// It ends: what it replaced, kept for u (the redone changes go).
static void changed(ImGuiInputTextCallbackData *data) {
  char *was = vim.before;
  if (!was) return;
  vim.before = NULL;
  const char *now = data->Buf;
  const int old = (int)strlen(was), new = data->BufTextLen;
  int prefix = 0, suffix = 0;
  while (prefix < old && prefix < new && was[prefix] == now[prefix]) prefix++;
  while (suffix < old - prefix && suffix < new - prefix && was[old - 1 - suffix] == now[new - 1 - suffix]) suffix++;
  if (prefix < old || prefix < new) {
    for (int n = vim.done; n < vim.count; n++) free(vim.changes[n].before), free(vim.changes[n].after);
    vim.count = vim.done;
    Change *changes = realloc(vim.changes, (vim.count + 1) * sizeof *changes);
    if (changes) {
      vim.changes = changes;
      changes[vim.count] = (Change){prefix, vim.before_cursor, strndup(was + prefix, old - suffix - prefix),
                                    strndup(now + prefix, new - suffix - prefix)};
      vim.done = ++vim.count;
    }
  }
  free(was);
}
static void undo(ImGuiInputTextCallbackData *data, int redo) {
  if (redo ? vim.done == vim.count : vim.done == 0) return;
  const Change *change = &vim.changes[redo ? vim.done : vim.done - 1];
  const char *gone = redo ? change->before : change->after, *restored = redo ? change->after : change->before;
  const int size = (int)strlen(gone);
  // Text an edit outside vim moved is not vim's to undo.
  if (change->at + size > data->BufTextLen || memcmp(data->Buf + change->at, gone, size) != 0) {
    forget();
    return;
  }
  replace(data, change->at, size, restored, (int)strlen(restored));
  data->CursorPos = redo ? change->at : change->cursor;
  vim.done += redo ? 1 : -1;
}

static void yank(const char *b, int from, int to, int lines) {
  free(vim.put);
  vim.put = malloc(to - from + 2);
  if (!vim.put) return;
  memcpy(vim.put, b + from, to - from);
  // Whole lines end with their line end, the last one too.
  vim.put[to - from] = 0;
  if (lines && (to == from || b[to - 1] != '\n')) strcat(vim.put, "\n");
  vim.lines = lines;
}

static void insert_mode(ImGuiInputTextCallbackData *data, int at) {
  data->CursorPos = vim.insert_at = at;
  vim.mode = VIM_INSERT;
}

// > or <: the lines from from to to four spaces in or out (an empty line stays empty).
static void shift(ImGuiInputTextCallbackData *data, char op, int from, int to) {
  changing(data);
  const int first = line_start(data->Buf, from);
  int at = first;
  do {
    const char *b = data->Buf;
    const int end = line_end(b, data->BufTextLen, at);
    int spaces = 0;
    while (op == '<' && spaces < 4 && at + spaces < end && b[at + spaces] == ' ') spaces++;
    if (op == '>' && end > at) replace(data, at, 0, "    ", 4), to += 4;
    if (spaces) replace(data, at, spaces, "", 0), to -= spaces;
    const int next = line_end(data->Buf, data->BufTextLen, at);
    if (next >= data->BufTextLen) break;
    at = next + 1;
  } while (at < to);
  data->CursorPos = nonblank(data->Buf, data->BufTextLen, first);
  changed(data);
}

// d, c, y, > or < from from to to, whole lines or not.
static void operate(ImGuiInputTextCallbackData *data, char op, int from, int to, int lines) {
  if (op == '>' || op == '<') {
    shift(data, op, from, to);
    return;
  }
  const char *b = data->Buf;
  const int length = data->BufTextLen;
  yank(b, from, to, lines);
  if (op == 'y') {
    if (!lines) data->CursorPos = from;
    return;
  }
  changing(data);
  if (op == 'c' && lines) {
    // The lines' text goes; their first indentation and their last line end stay.
    from = nonblank(b, length, from);
    if (to > from && b[to - 1] == '\n') to--;
  } else if (lines && to == length && from > 0 && b[length - 1] != '\n') {
    from--; // The last line goes with the line end before it.
  }
  replace(data, from, to - from, "", 0);
  if (op == 'c') {
    insert_mode(data, from);
    return;
  }
  data->CursorPos = lines ? nonblank(data->Buf, data->BufTextLen, line_start(data->Buf, from)) : from;
  changed(data);
}

// p or P, count times.
static void paste(ImGuiInputTextCallbackData *data, int after, int count) {
  if (!vim.put) return;
  const char *b = data->Buf;
  const int length = data->BufTextLen, at = data->CursorPos, size = (int)strlen(vim.put);
  char *text = malloc((size_t)size * count + 2), *p = text;
  if (!text) return;
  int where, last = 0;
  if (vim.lines) {
    where = after ? line_end(b, length, at) : line_start(b, at);
    // After a last line with no line end: one before the lines, none after them.
    last = after && where == length;
    if (last) *p++ = '\n';
    else if (after) where++;
    for (int n = 0; n < count; n++, p += size) memcpy(p, vim.put, size);
    if (last) p--;
  } else {
    where = after && at < line_end(b, length, at) ? forth(b, length, at) : at;
    for (int n = 0; n < count; n++, p += size) memcpy(p, vim.put, size);
  }
  changing(data);
  replace(data, where, 0, text, (int)(p - text));
  data->CursorPos = vim.lines ? nonblank(data->Buf, data->BufTextLen, where + last) : where + (int)(p - text) - 1;
  changed(data);
  free(text);
}

// i a I A o O.
static void insert(ImGuiInputTextCallbackData *data, char key) {
  const char *b = data->Buf;
  const int length = data->BufTextLen, start = line_start(b, data->CursorPos), stop = line_end(b, length, start);
  int at = data->CursorPos;
  changing(data);
  if (key == 'a' && at < stop) at = forth(b, length, at);
  if (key == 'A') at = stop;
  if (key == 'I') at = nonblank(b, length, start);
  if (key == 'o' || key == 'O') {
    char text[258];
    int size;
    if (key == 'o') {
      text[0] = '\n';
      size = 1 + indentation(b + start, b + stop, text + 1);
      at = stop;
    } else {
      size = nonblank(b, length, start) - start;
      if (size > 256) size = 0;
      memcpy(text, b + start, size);
      text[size++] = '\n';
      at = start;
    }
    replace(data, at, 0, text, size);
    at += key == 'o' ? size : size - 1;
  }
  insert_mode(data, at);
}

static void escape(ImGuiInputTextCallbackData *data) {
  const int at = data->CursorPos;
  if (!vim.repeating) {
    free(vim.typed);
    vim.typed = at >= vim.insert_at ? strndup(data->Buf + vim.insert_at, at - vim.insert_at) : NULL;
  }
  changed(data);
  vim.mode = VIM_NORMAL;
  if (at > line_start(data->Buf, at)) data->CursorPos = back(data->Buf, at);
}

static int number(const char **keys) {
  int n = 0;
  while ((**keys >= '1' && **keys <= '9') || (n && **keys == '0')) n = n * 10 + *(*keys)++ - '0';
  return n;
}

// A normal command's keys: [count] [d|c|y [count]] motion, or one of the others. 0 while they
// need more keys, else 1.
static int normal(ImGuiInputTextCallbackData *data, const char *keys) {
  const char *k = keys;
  int count = number(&k);
  char op = 0;
  if (*k && strchr("dcy<>", *k)) {
    op = *k++;
    const int more = number(&k);
    if (more) count = (count ? count : 1) * more;
  }
  if (!*k || (*k == 'g' && !k[1])) return 0;
  const char key = *k == 'g' ? (k[1] == 'g' ? 'g' : 0) : *k;
  const int n = count ? count : 1;
  const char *b = data->Buf;
  const int length = data->BufTextLen, at = data->CursorPos, start = line_start(b, at);
  // Whole lines: dd cc yy, j k G gg.
  if (op && key == op) {
    const int last = line_end(b, length, line_number(b + start, length - start, n) + start);
    operate(data, op, start, last < length ? last + 1 : last, 1);
  } else if (key && strchr("jkGg", key)) {
    int target;
    if (key == 'G' || key == 'g') {
      target = count || key == 'g' ? line_number(b, length, n) : line_start(b, length && b[length - 1] == '\n' ? length - 1 : length);
    } else {
      target = start;
      for (int m = 0; m < n; m++) {
        const int next = key == 'j' ? line_end(b, length, target) + 1 : line_start(b, target > 0 ? target - 1 : 0);
        if (key == 'j' && next > length) break;
        if (key == 'k' && target == 0) break;
        target = next;
      }
    }
    if (op) {
      const int from = target < start ? target : start, to = line_end(b, length, target > at ? target : at);
      operate(data, op, from, to < length ? to + 1 : to, 1);
    } else if (key == 'j' || key == 'k') {
      const int column = at - start, stop = line_end(b, length, target);
      data->CursorPos = target + column < stop ? target + column : stop;
    } else {
      data->CursorPos = nonblank(b, length, target);
    }
  } else if (key && strchr("hlwbe0$", key)) {
    // cw on a word changes to its end, as ce from inside it.
    const int ce = key == 'w' && op == 'c' && kind(b, length, at);
    int target = at, inclusive = ce || key == 'e';
    for (int m = 0; m < n; m++) {
      if (key == 'h' && target > line_start(b, target)) target = back(b, target);
      if (key == 'l' && target < line_end(b, length, target)) target = forth(b, length, target);
      if (key == 'w' && !ce) target = word(b, length, target);
      if (key == 'b') target = word_back(b, length, target);
      if (key == 'e' || ce) target = ce && !m ? last_of_word(b, length, target) : word_end(b, length, target);
      if (key == '0') target = start;
      if (key == '$') target = line_end(b, length, m && target < length ? target + 1 : target);
    }
    if (op) {
      const int from = target < at ? target : at, stop = line_end(b, length, at);
      int to = target < at ? at : target + (inclusive && target < length);
      // dw stops at its line's end.
      if (key == 'w' && !ce && to > stop) to = stop;
      operate(data, op, from, to, 0);
    } else {
      data->CursorPos = target;
    }
  } else if (op) {
    return 1;
  } else if (key == 'x') {
    int to = at;
    for (int m = 0; m < n && to < line_end(b, length, at); m++) to = forth(b, length, to);
    if (to > at) operate(data, 'd', at, to, 0);
  } else if (key == 'p' || key == 'P') {
    paste(data, key == 'p', n);
  } else if (key == 'u' || key == 18) {
    for (int m = 0; m < n; m++) undo(data, key == 18);
    return 1;
  } else if (key && strchr("iaIAoO", key)) {
    insert(data, key);
  } else if (key == '.' && vim.last[0] && !vim.repeating) {
    vim.repeating = 1;
    normal(data, vim.last);
    if (vim.mode == VIM_INSERT) {
      const int size = vim.typed ? (int)strlen(vim.typed) : 0;
      replace(data, data->CursorPos, 0, vim.typed, size);
      data->CursorPos += size;
      escape(data);
    }
    vim.repeating = 0;
    return 1;
  } else if (key == ':') {
    vim.mode = VIM_COMMAND;
    vim.command[0] = 0;
    return 1;
  } else if (key == 'v' || key == 'V') {
    vim.mode = VIM_VISUAL;
    vim.visual_lines = key == 'V';
    vim.anchor = at;
    return 1;
  } else {
    return 1;
  }
  // What changed the text, "." does again.
  if (!vim.repeating && ((op && op != 'y') || (key && strchr("xpPiaIAoO", key)))) snprintf(vim.last, sizeof vim.last, "%s", keys);
  return 1;
}

static void command(char key) {
  const size_t n = strlen(vim.command);
  if (key == '\r') vim.save |= strcmp(vim.command, "w") == 0;
  if (key == 27 || key == '\r' || (key == '\b' && n == 0)) vim.mode = VIM_NORMAL;
  else if (key == '\b') vim.command[n - 1] = 0;
  else if (n + 1 < sizeof vim.command) vim.command[n] = key, vim.command[n + 1] = 0;
}

// Visual mode's selection: from the anchor to the cursor, the cursor's character too, or their
// whole lines.
static void selection(const ImGuiInputTextCallbackData *data, int *from, int *to) {
  const char *b = data->Buf;
  const int length = data->BufTextLen, at = data->CursorPos;
  const int low = vim.anchor < at ? vim.anchor : at, high = vim.anchor < at ? at : vim.anchor;
  const int end = line_end(b, length, high);
  *from = vim.visual_lines ? line_start(b, low) : low;
  *to = vim.visual_lines ? (end < length ? end + 1 : end) : high < length ? forth(b, length, high) : high;
}

// A key on the selection: d x y c > < and p act on it (p puts the register in its place), o goes
// to its other end, v and V change its kind or leave, as Escape does. 0 for the others: motions.
static int visual(ImGuiInputTextCallbackData *data, char key) {
  if (!strchr("dxycp<>ovV\x1b", key)) return 0;
  int from, to;
  selection(data, &from, &to);
  if (key == 'o') {
    const int at = data->CursorPos;
    data->CursorPos = vim.anchor;
    vim.anchor = at;
    return 1;
  }
  const int lines = vim.visual_lines;
  vim.visual_lines = key == 'V';
  if ((key == 'v' && !lines) || (key == 'V' && lines) || !strchr("vV", key)) vim.mode = VIM_NORMAL;
  if (key == 'p' && vim.put) {
    // A line selection keeps its line end for text that is not lines.
    if (lines && !vim.lines && to > from && data->Buf[to - 1] == '\n') to--;
    changing(data);
    replace(data, from, to - from, vim.put, (int)strlen(vim.put));
    data->CursorPos = from;
    changed(data);
  } else if (!strchr("opvV\x1b", key)) {
    operate(data, key == 'x' ? 'd' : key, from, to, lines);
  }
  return 1;
}

// The keys vim took, once ImGui has taken those before them.
static void vim_keys(ImGuiInputTextCallbackData *data) {
  for (const char *key = vim.queued; *key; key++) {
    if (vim.mode == VIM_INSERT) {
      // Text typed in the same event as the i before it.
      const int size = *key == 27 ? 0 : (int)strcspn(key, "\x1b");
      replace(data, data->CursorPos, 0, key, size);
      data->CursorPos += size;
      key += size;
      if (*key == 27) escape(data);
      if (!*key) break;
    } else if (vim.mode == VIM_COMMAND) {
      command(*key);
    } else if (vim.mode == VIM_VISUAL && !vim.keys[0] && visual(data, *key)) {
    } else if (*key == 27 || (vim.mode == VIM_VISUAL && !strchr("0123456789hjklwbe$Gg", *key))) {
      vim.keys[0] = 0;
    } else {
      const size_t n = strlen(vim.keys);
      if (n + 1 < sizeof vim.keys) vim.keys[n] = *key, vim.keys[n + 1] = 0;
      if (normal(data, vim.keys)) vim.keys[0] = 0;
    }
  }
  vim.queued[0] = 0;
  // Normal mode's cursor is on a character: the last of its line at most.
  const int at = data->CursorPos;
  if (vim.mode != VIM_INSERT && at > line_start(data->Buf, at) && at == line_end(data->Buf, data->BufTextLen, at))
    data->CursorPos = back(data->Buf, at);
  data->SelectionStart = data->SelectionEnd = data->CursorPos;
}

static void vim_run(ImGuiInputTextCallbackData *data) {
  if (vim.queued[0] && igGetCurrentContext()->InputEventsQueue.Size == 0) vim_keys(data);
  // Visual mode's selection, set each frame (a click moves the cursor): ImGui draws it.
  if (vim.mode == VIM_VISUAL) {
    int from, to;
    selection(data, &from, &to);
    data->SelectionStart = from;
    data->SelectionEnd = to;
  }
}

static void queue(const char *keys) {
  const size_t n = strlen(vim.queued);
  if (n + strlen(keys) < sizeof vim.queued) strcpy(vim.queued + n, keys);
}

// Whether vim takes an event: in normal and ":" modes the field's keys but for its moves and
// chords, in insert mode Escape. Escape never reaches the field, where it would undo every
// edit since it was clicked, vim on or off.
bool cyndi_vim_key(const SDL_Event *event) {
  if (!editor.active) return false;
  const int typing = vim.mode == VIM_OFF || vim.mode == VIM_INSERT;
  if (event->type == SDL_TEXTINPUT) {
    if (typing) return false;
    queue(event->text.text);
    return true;
  }
  if (event->type != SDL_KEYDOWN) return false;
  const SDL_Keycode key = event->key.keysym.sym;
  const int modifiers = event->key.keysym.mod;
  if (key == SDLK_ESCAPE) {
    if (vim.mode != VIM_OFF) queue("\x1b");
    return true;
  }
  if (typing || (modifiers & (KMOD_ALT | KMOD_GUI))) return false;
  if (modifiers & KMOD_CTRL) {
    if (key == SDLK_r) queue("\x12");
    return key == SDLK_r;
  }
  switch (key) {
  case SDLK_RETURN: case SDLK_KP_ENTER: queue(vim.mode == VIM_COMMAND ? "\r" : "j"); return true;
  case SDLK_BACKSPACE: queue(vim.mode == VIM_COMMAND ? "\b" : "h"); return true;
  case SDLK_DELETE: if (vim.mode == VIM_NORMAL) queue("x"); return true;
  case SDLK_LEFT: case SDLK_RIGHT: case SDLK_UP: case SDLK_DOWN:
  case SDLK_HOME: case SDLK_END: case SDLK_PAGEUP: case SDLK_PAGEDOWN: return false;
  }
  // The modifiers go on to ImGui; the keys that type, as text.
  return key < SDLK_LCTRL || key > SDLK_RGUI;
}

bool cyndi_vim_busy(void) { return vim.queued[0] != 0; }

void cyndi_vim_toggle(void) {
  forget();
  vim.mode = vim.mode == VIM_OFF ? VIM_NORMAL : VIM_OFF;
  vim.keys[0] = vim.queued[0] = 0;
}

// The mode for the status line, the keys of a command begun after it; "" with vim off.
const char *cyndi_vim_mode(void) {
  static char line[80];
  if (vim.mode == VIM_NORMAL) snprintf(line, sizeof line, "NORMAL %s", vim.keys);
  else if (vim.mode == VIM_COMMAND) snprintf(line, sizeof line, ":%s", vim.command);
  else if (vim.mode == VIM_VISUAL) snprintf(line, sizeof line, "VISUAL%s %s", vim.visual_lines ? " LINE" : "", vim.keys);
  else snprintf(line, sizeof line, "%s", vim.mode == VIM_INSERT ? "INSERT" : "");
  return line;
}

// Whether :w was given since the last call.
bool cyndi_vim_saving(void) {
  const int save = vim.save;
  vim.save = 0;
  return save;
}

// The current cell's band: the text's colour, faint.
static const ImU32 band = RGB(0xe8, 0xe3, 0xd7) & 0x0affffffu;

// Which cell the cursor is in: the "# %%" lines before its line, the file's first line aside.
static int cell_at(const char *p, const char *end, const char *cursor) {
  int cell = 0;
  for (const char *start = p; start < end && start <= cursor;) {
    if (start > p && end - start >= 4 && memcmp(start, "# %%", 4) == 0) cell++;
    const char *eol = memchr(start, '\n', end - start);
    if (!eol) break;
    start = eol + 1;
  }
  return cell;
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
  const ImRect_c clip = field->InnerClipRect;
  ImDrawList_PushClipRect(field->DrawList, clip.Min, clip.Max, true);
  const char *p = editor.text, *end = editor.text + editor.length;
  // The cursor's cell, behind whose lines a band lies, and a rule above each cell's "# %%".
  const char *cursor = editor.text + (editor.move >= 0 ? editor.move : editor.cursor);
  const int here = cell_at(editor.text, end, cursor);
  // Vim's normal mode draws the cursor as a block on its character.
  const int block = editor.active && vim.mode != VIM_OFF && vim.mode != VIM_INSERT;
  char quote = 0;
  for (int number = 0, cell = 0; number <= last; number++) {
    const char *eol = memchr(p, '\n', end - p);
    if (!eol) eol = end;
    const int marker = eol - p >= 4 && memcmp(p, "# %%", 4) == 0;
    cell += marker && number > 0;
    pen.list = number >= first ? field->DrawList : NULL;
    pen.x = field->Pos.x + padding.x - sideways;
    pen.y = field->Pos.y + padding.y - field->Scroll.y + number * size;
    if (pen.list && cell == here)
      ImDrawList_AddRectFilled(pen.list, (ImVec2_c){clip.Min.x, pen.y}, (ImVec2_c){clip.Max.x, pen.y + size}, band, 0, 0);
    if (pen.list && marker)
      ImDrawList_AddLine(pen.list, (ImVec2_c){clip.Min.x, pen.y}, (ImVec2_c){clip.Max.x, pen.y}, colours[COMMENT], 1);
    if (pen.list && block && cursor >= p && cursor <= eol) {
      const char *next = cursor < eol ? editor.text + forth(editor.text, editor.length, (int)(cursor - editor.text)) : NULL;
      const float x = pen.x + ImFont_CalcTextSizeA(pen.font, size, FLT_MAX, 0, p, cursor, NULL).x;
      const float width = ImFont_CalcTextSizeA(pen.font, size, FLT_MAX, 0, next ? cursor : " ", next ? next : NULL, NULL).x;
      ImDrawList_AddRectFilled(pen.list, (ImVec2_c){x, pen.y}, (ImVec2_c){x + width, pen.y + size}, colours[KEYWORD] & 0x80ffffffu, 0, 0);
    }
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
  // The field draws no text: highlight() draws it, coloured (and vim's block cursor).
  const int block = vim.mode != VIM_OFF && vim.mode != VIM_INSERT;
  igPushStyleColor_U32(ImGuiCol_Text, 0);
  if (block) igPushStyleColor_U32(ImGuiCol_InputTextCursor, 0);
  const bool changed = igInputTextMultiline("##file", editor.text, editor.capacity, (ImVec2_c){width, height},
      ImGuiInputTextFlags_AllowTabInput | ImGuiInputTextFlags_CallbackResize | ImGuiInputTextFlags_CallbackCharFilter |
      ImGuiInputTextFlags_CallbackAlways, callback, NULL);
  igPopStyleColor(block ? 2 : 1);
  // Vim's keys for a field no longer edited go.
  if (!editor.active) vim.queued[0] = 0;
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

// The whole text replaced (the cyndi command's write and add): at once in the buffer cyndi
// reads, and in the field being edited on its next frame.
bool cyndi_editor_replace(const char *text, size_t length) {
  if (!cyndi_editor_load(text, length)) return false;
  if (editor.cursor > editor.length) editor.cursor = editor.length;
  if (editor.active) {
    free(editor.whole);
    editor.whole = strndup(text, length);
  }
  return true;
}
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
