/* The file of the house one is in, beside the city or, upright, below it: coloured, and changed as in any editor. */
enum { PLAIN, REMARK, WORD, NUMBER, NAME, STRING, ORDER };
enum { IN_CODE, IN_REMARK, IN_LINE }; /* how a row begins; in a string, its quote */
typedef struct { size_t from; int count, indent, line, begins; } row_;
typedef struct { size_t at, adds, removes; char *removed; double when; } edit;
static struct {
  int file; /* -1: none is open */
  char *text;
  size_t length, room, cursor;
  bool changed, foreign; /* foreign: not the project's own, only to be read */
  row_ *rows;
  int row_count, row_room, columns;
  float top;             /* the first row shown */
  int x, y, wide, high, each, fits; /* where its rows are drawn, a row's height, how many there is room for */
  edit *edits;
  int edit_count;
  double typed;
} code = {.file = -1};

static int columns_of(char c) { return c == '\t' ? 4 : ((unsigned char)c & 0xc0) == 0x80 ? 0 : 1; }

static int begins_after(const char *at, const char *end, int in) {
  for (; at < end; ++at) {
    if (in == IN_REMARK) { if (at[0] == '*' && at[1] == '/') in = IN_CODE, ++at; }
    else if (in == IN_LINE) break;
    else if (in) { if (*at == '\\') ++at; else if (*at == in) in = IN_CODE; }
    else if (at[0] == '/' && at[1] == '*') in = IN_REMARK, ++at;
    else if (at[0] == '/' && at[1] == '/') in = IN_LINE;
    else if (*at == '"' || *at == '\'') in = *at;
  }
  return in;
}

/* Lines too long go on in the next row, after a space where there is one. */
static void make_rows(void) {
  int in = IN_CODE, line = 1;
  code.row_count = 0;
  for (size_t at = 0; at <= code.length; ++line) {
    const char *text = code.text;
    const size_t end = at + strcspn(text + at, "\n");
    int begins = 0;
    for (size_t k = at; text[k] == ' ' || text[k] == '\t'; ++k) begins += columns_of(text[k]);
    bool first = true;
    for (size_t done = at; first || done < end; first = false) {
      const int indent = first ? 0 : begins + 4 < code.columns / 2 ? begins + 4 : 4;
      size_t to = done, space = 0;
      for (int wide = indent; to < end && (wide += columns_of(text[to])) <= code.columns; ++to) if (text[to] == ' ' && wide > code.columns / 2) space = to + 1;
      if (to < end && space) to = space;
      if (to == done && to < end) ++to;
      if (code.row_count == code.row_room) code.rows = realloc(code.rows, sizeof(row_) * (size_t)(code.row_room = code.row_room * 2 + 1024));
      code.rows[code.row_count++] = (row_){done, (int)(to - done), indent, line, in};
      in = begins_after(text + done, text + to, in), done = to;
    }
    if (in != IN_REMARK) in = IN_CODE;
    at = end + 1;
  }
}

static bool word_(char c) { return isalnum((unsigned char)c) || c == '_'; }
static bool language(const char *at, size_t length) {
  static const char words[] = " auto bool break case char class const constexpr const_cast continue default define delete do double dynamic_cast elif else endif enum error explicit extern false float for friend goto if ifdef ifndef include inline int int8_t int16_t int32_t int64_t long mutable namespace new noexcept NULL nullptr operator override pragma private protected public register reinterpret_cast return short signed size_t sizeof ssize_t static static_assert static_cast struct switch template this throw true try catch typedef typename uint8_t uint16_t uint32_t uint64_t undef union unsigned using virtual void volatile while ";
  char one[30];
  if (length > 20) return false;
  snprintf(one, sizeof(one), " %.*s ", (int)length, at);
  return strstr(words, one);
}

/* The end of what begins at `at` and is of one look; `in` as begins_after has it. */
static const char *next_look(const char *at, const char *end, int *in, int *look) {
  const char *to = at;
  if (*in == IN_REMARK) {
    for (*look = REMARK; to < end; ++to) if (to[0] == '*' && to[1] == '/') return *in = IN_CODE, to + 2 < end ? to + 2 : end;
    return end;
  }
  if (*in == IN_LINE) return *look = REMARK, end;
  if (*in) {
    for (*look = STRING; to < end; ++to) {
      if (*to == '\\') ++to;
      else if (*to == *in) return *in = IN_CODE, to + 1;
    }
    return end;
  }
  if (at[0] == '/' && (at[1] == '*' || at[1] == '/')) return *in = at[1] == '*' ? IN_REMARK : IN_LINE, *look = REMARK, at + 2 < end ? at + 2 : end;
  if (*at == '"' || *at == '\'') return *in = *at, *look = STRING, at + 1;
  if (*at == '#') return *look = ORDER, at + 1;
  if (word_(*at)) {
    while (to < end && (word_(*to) || (isdigit((unsigned char)*at) && *to == '.'))) ++to;
    return *look = isdigit((unsigned char)*at) ? NUMBER : language(at, (size_t)(to - at)) ? WORD : *to == '(' ? NAME : PLAIN, to;
  }
  while (to < end && !word_(*to) && !strchr("\"'/#", *to)) ++to;
  return *look = PLAIN, to > at ? to : at + 1;
}

/* The row the cursor is in, and the columns before it there. */
static int row_of(size_t at) {
  int low = 0, high = code.row_count - 1;
  while (low < high) { const int middle = (low + high + 1) / 2; if (code.rows[middle].from <= at) low = middle; else high = middle - 1; }
  return low;
}
static int column_of(int row, size_t at) {
  int column = code.rows[row].indent;
  for (size_t k = code.rows[row].from; k < at; ++k) column += columns_of(code.text[k]);
  return column;
}
static size_t place_at(int row, int column) {
  if (row < 0) return 0;
  if (row >= code.row_count) return code.length;
  const row_ *r = &code.rows[row];
  size_t at = r->from;
  for (int have = r->indent; at < r->from + (size_t)r->count && have + columns_of(code.text[at]) <= column; ++at) have += columns_of(code.text[at]);
  while (at < code.length && ((unsigned char)code.text[at] & 0xc0) == 0x80) ++at;
  return at;
}

static void shows(int row, int above) {
  if ((float)row < code.top + (float)above) code.top = (float)(row - above);
  else if ((float)row >= code.top + (float)(code.fits - above)) code.top = (float)(row - code.fits + above + 1);
}

static void draw_code(int x, int y, int wide, int high, int failed_line) {
  static const uint32_t colours[] = {TEXT, 0xff7f9a86, 0xff8fb7e8, 0xff9fd8f4, 0xffe6d28a, 0xff94c98e, 0xffd3a2c9};
  const int columns = (int)((float)(wide - px(24)) / letter);
  code.each = px(held() ? 21 : 24), code.fits = (high - px(10)) / code.each;
  if (columns != code.columns) { /* the row on top stays the one on top */
    const size_t at = code.row_count ? code.rows[(int)code.top].from : 0;
    code.columns = columns, make_rows(), code.top = (float)row_of(at);
    if (failed_line) shows(row_of(code.cursor), code.fits / 3);
  }
  code.top = held_in(0, code.top, (float)(code.row_count > code.fits ? code.row_count - code.fits : 0));
  code.x = x + px(12), code.y = y + px(6), code.wide = wide - px(24), code.high = code.fits * code.each;
  veil(x, y, wide, high, 0xf01c1c1c);
  char part[400];
  for (int i = (int)code.top; i < code.row_count && i < (int)code.top + code.fits; ++i) {
    const row_ *r = &code.rows[i];
    const int top = code.y + (i - (int)code.top) * code.each, base = top + code.each / 2 + font * 3 / 10;
    if (r->line == failed_line) whitney_fill(window, x, top, wide, code.each, 0xff2a2a70);
    const char *at = code.text + r->from, *end = at + r->count;
    int in = r->begins, look = PLAIN, column = r->indent;
    while (at < end) {
      const char *to = next_look(at, end, &in, &look);
      for (; at < to; ) { /* a tab moves the pen */
        const char *tab = memchr(at, '\t', (size_t)(to - at));
        const int length = (int)((tab ? tab : to) - at);
        if (!length) { column += 4, ++at; continue; }
        snprintf(part, sizeof(part), "%.*s", length, at);
        whitney_text(window, code.x + (int)((float)column * letter + 0.5f), base, part, colours[look], font);
        for (int k = 0; k < length; ++k) column += columns_of(at[k]);
        at += length;
      }
    }
    if (!code.foreign && code.cursor >= r->from && row_of(code.cursor) == i && fmod(clock_now() - code.typed, 1) < 0.6)
      whitney_fill(window, code.x + (int)((float)column_of(i, code.cursor) * letter), top + px(2), px(2), code.each - px(4), ACCENT);
  }
  if (code.row_count > code.fits) {
    const int bar = high * code.fits / code.row_count > px(12) ? high * code.fits / code.row_count : px(12);
    whitney_fill(window, x + wide - px(4), y + (int)((float)(high - bar) * code.top / (float)(code.row_count - code.fits)), px(4), bar, 0xff6c7377);
  }
}

static bool in_code(float x, float y) { return code.file >= 0 && x >= (float)code.x - px(12) && x < (float)(code.x + code.wide + px(12)) && y >= (float)code.y; }

/* `removes` bytes at `at` become the `adds` of `with`. */
static void puts_in(size_t at, size_t removes, const char *with, size_t adds) {
  if (code.length + adds + 1 > code.room) code.text = realloc(code.text, code.room = code.length + adds + 1 + (1 << 16));
  memmove(code.text + at + adds, code.text + at + removes, code.length - at - removes + 1), memcpy(code.text + at, with, adds);
  code.length += adds - removes, code.cursor = at + adds, code.changed = true, code.typed = clock_now();
  make_rows(), shows(row_of(code.cursor), 0);
}
static void changes(size_t at, size_t removes, const char *with, size_t adds) {
  if (code.foreign) return;
  edit *last = code.edit_count ? &code.edits[code.edit_count - 1] : NULL;
  if (last && !removes && !last->removes && adds == 1 && last->at + last->adds == at && clock_now() - last->when < 1) ++last->adds, last->when = clock_now(); /* one word, one step back */
  else {
    code.edits = realloc(code.edits, sizeof(edit) * (size_t)(code.edit_count + 1));
    char *removed = malloc(removes + 1);
    memcpy(removed, code.text + at, removes), code.edits[code.edit_count++] = (edit){at, adds, removes, removed, clock_now()};
  }
  puts_in(at, removes, with, adds);
}
static void steps_back(void) {
  if (!code.edit_count) return;
  const edit last = code.edits[--code.edit_count];
  puts_in(last.at, last.adds, last.removed, last.removes), free(last.removed);
}

static void code_key(const char *key, size_t length, unsigned modifiers) {
#define KEY(name) (length == sizeof(name) - 1 && !memcmp(key, name, length))
  const char *text = code.text;
  const bool control = modifiers & (DOLLY_ARETHA_CONTROL | DOLLY_ARETHA_META);
  if (control && length == 1 && (key[0] | 32) == 'z') { steps_back(); return; }
  size_t at = code.cursor, before = at ? at - 1 : 0, after = at < code.length ? at + 1 : at;
  while (before && ((unsigned char)text[before] & 0xc0) == 0x80) --before;
  while (after < code.length && ((unsigned char)text[after] & 0xc0) == 0x80) ++after;
  const int row = row_of(at), column = column_of(row, at);
  if (!control && (length == 1 || (unsigned char)key[0] >= 0x80)) { changes(at, 0, key, length); return; }
  if (KEY("Backspace")) { if (at) changes(before, at - before, "", 0); return; }
  if (KEY("Delete")) { if (after > at) changes(at, after - at, "", 0); return; }
  if (KEY("Tab")) { changes(at, 0, strchr(text, '\t') ? "\t" : "  ", strchr(text, '\t') ? 1 : 2); return; }
  if (KEY("Enter")) {
    size_t line = at;
    while (line && text[line - 1] != '\n') --line;
    char more[80] = "\n";
    const size_t begins = strspn(text + line, " \t"), copied = begins < at - line ? begins : at - line;
    memcpy(more + 1, text + line, copied < 78 ? copied : 78), changes(at, 0, more, 1 + (copied < 78 ? copied : 78));
    return;
  }
  if (KEY("ArrowLeft")) at = before;
  else if (KEY("ArrowRight")) at = after;
  else if (KEY("Home")) at = control ? 0 : code.rows[row].from;
  else if (KEY("End")) at = control ? code.length : code.rows[row].from + (size_t)code.rows[row].count;
  else if (KEY("ArrowUp")) at = place_at(row - 1, column);
  else if (KEY("ArrowDown")) at = place_at(row + 1, column);
  else if (KEY("PageUp")) at = place_at(row - code.fits, column), code.top -= (float)code.fits;
  else if (KEY("PageDown")) at = place_at(row + code.fits, column), code.top += (float)code.fits;
  else return;
  code.cursor = at, code.typed = clock_now(), shows(row_of(at), 0);
}

static void code_opens(int file, const char *path, int line) {
  size_t length;
  char *text = whole(path, &length);
  if (!text) return;
  code.file = file, code.text = text, code.length = length, code.room = length + 1, code.changed = false;
  code.foreign = town.houses[file].folder < 0, code.columns = 0, code.top = 0, code.cursor = 0;
  for (int k = 1; k < line; ++k) code.cursor += strcspn(text + code.cursor, "\n") + 1;
  if (code.cursor > length) code.cursor = length;
}

static bool code_saved(const char *path) {
  if (!code.changed || code.foreign) return false;
  FILE *open = fopen(path, "w");
  if (!open) return false;
  fwrite(code.text, 1, code.length, open), code.changed = false;
  return !fclose(open);
}

static void code_closes(void) {
  for (int i = 0; i < code.edit_count; ++i) free(code.edits[i].removed);
  free(code.text), code.text = NULL, code.edit_count = 0, code.file = -1;
}
