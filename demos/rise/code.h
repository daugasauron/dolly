/* A house from inside: its function's code. A number is drawn along with the hand, a name leads to that function's house, and
 * what is typed is compiled a moment after. */
enum { MOST_ROWS = 1200 };
enum { PLAIN, REMARK, WORD, NUMBER, NAME };
static struct { int x, y, wide, high, top; float each; int row; } page; /* where it was drawn; each: a letter's width */
static struct { size_t from; int count, indent; } rows[MOST_ROWS];
static int row_count, scrolled;
static unsigned char looks[CODE_ROOM]; /* each byte's look, from the function's first */
static int leads[MOST_ROWS];
static double typed;
static struct { int part; char *text; } undo[64];
static int undo_count;

static bool language(const char *at, int length) {
  static const char words[] = " const float int void for if return static bool else while struct enum let var fn vec2f vec3f vec4f f32 u32 i32 vec vec2u vec3u switch case default true false continue break ink building ";
  char one[30];
  if (length > 20) return false;
  snprintf(one, sizeof(one), " %.*s ", length, at);
  return strstr(words, one);
}

static int function_named(int part, const char *at, int length) {
  char name[80];
  snprintf(name, sizeof(name), "%.*s", length, at);
  for (int i = 0; i < town.count; ++i) if (part_of(i) >= 0 && parts[part_of(i)].shader == parts[part].shader && !strcmp(town.houses[i].name, name)) return i;
  return -1;
}

static void read_looks(const place *is) {
  const char *text = parts[is->part].text;
  for (size_t at = is->from; at < is->to;) {
    size_t end = past(text, at), from;
    int length, look = REMARK;
    if (end == at && word_(text[at])) {
      if (number_at(text, at, &from, &length)) end = at + (size_t)length, look = NUMBER;
      else {
        while (word_(text[end])) ++end;
        look = language(text + at, (int)(end - at)) ? WORD : text[end] == '(' && function_named(is->part, text + at, (int)(end - at)) >= 0 ? NAME : PLAIN;
      }
    } else if (end == at) ++end, look = PLAIN;
    for (; at < end && at < is->to; ++at) looks[at - is->from] = (unsigned char)look;
  }
}

/* Lines too long go on in the next row, after a space where there is one. */
static void make_rows(const place *is, int columns) {
  const char *text = parts[is->part].text;
  row_count = 0;
  for (size_t at = is->from; at <= is->to && row_count < MOST_ROWS;) {
    const int length = (int)strcspn(text + at, "\n") < (int)(is->to - at) ? (int)strcspn(text + at, "\n") : (int)(is->to - at), begins = (int)strspn(text + at, " ");
    for (int done = 0, first = 1; (done < length || first) && row_count < MOST_ROWS; first = 0) {
      const int indent = first ? 0 : begins + 4 < columns / 2 ? begins + 4 : 4, room = columns - indent;
      int count = length - done;
      if (count > room) for (count = room; count > room / 2 && text[at + (size_t)(done + count) - 1] != ' ';) --count;
      rows[row_count].from = at + (size_t)done, rows[row_count].count = count, rows[row_count++].indent = indent, done += count;
    }
    at += (size_t)length + 1;
  }
}

static float page_text(float x, int y, const char *what, int length, uint32_t colour) {
  char part[300];
  snprintf(part, sizeof(part), "%.*s", length, what);
  whitney_text(window, (int)(x + 0.5f), y, part, colour, font);
  return x + (float)length * page.each;
}

static void draw_code(int x, int y, int wide, int high) {
  static const uint32_t colours[] = {TEXT, 0xff7f9a86, 0xff8fb7e8, 0xff20262a, 0xffe6d28a};
  const place *is = &places[chosen];
  part_ *p = &parts[is->part];
  page.row = px(held() ? 21 : 24), page.each = letter;
  veil(x, y, wide, high, 0xec1c1c1c), take_room(x, y, wide, high);
  const int columns = (int)((float)(wide - px(24)) / page.each), fits = (high - px(10)) / page.row;
  read_looks(is), make_rows(is, columns);
  scrolled = (int)held_in(0, (float)scrolled, (float)(row_count > fits ? row_count - fits : 0));
  page.x = x + px(12), page.y = y + px(6), page.wide = wide - px(24), page.high = fits * page.row, page.top = scrolled;
  for (int i = scrolled; i < row_count && i < scrolled + fits; ++i) {
    const int top = page.y + (i - scrolled) * page.row, base = top + page.row / 2 + font * 3 / 10;
    const char *text = p->text + rows[i].from;
    float at = (float)page.x + (float)rows[i].indent * page.each;
    if (p->failed_line && *p->trouble) {
      int line = 1;
      for (size_t k = 0; k < rows[i].from; ++k) line += p->text[k] == '\n';
      if (line == p->failed_line) whitney_fill(window, x, top, wide, page.row, 0xff2a2a70);
    }
    for (int k = 0; k < rows[i].count;) {
      const int look = looks[rows[i].from + (size_t)k - is->from];
      int end = k + 1;
      while (end < rows[i].count && looks[rows[i].from + (size_t)end - is->from] == look) ++end;
      if (look == NUMBER) {
        const bool mine = pull.held && pull.at == rows[i].from + (size_t)k;
        whitney_fill(window, (int)at - 1, top + px(3), (int)((float)(end - k) * page.each) + 3, page.row - px(6), mine ? 0xffffffff : ACCENT);
      }
      at = page_text(at, base, text + k, end - k, colours[look]), k = end;
    }
    if (!pulled && i == 2 && !strcmp(town.houses[chosen].name, "height")) { /* the invitation */
      const float sways = 9 * sinf((float)fmod(clock_now(), 60) * 4);
      whitney_text(window, page.x + (int)(10 * letter + sways * scale), base + page.row, "<--  pull this number  -->", ACCENT, font);
    }
    if (cursor >= (long)rows[i].from && cursor <= (long)rows[i].from + rows[i].count && fmod(clock_now() - typed, 1) < 0.6)
      whitney_fill(window, page.x + (int)((float)(rows[i].indent + cursor - (long)rows[i].from) * page.each), top + px(2), px(2), page.row - px(4), ACCENT);
  }
  if (row_count > fits) whitney_fill(window, x + wide - px(4), y + high * scrolled / row_count, px(4), high * fits / row_count, 0xff555c60);
}

/* The byte of the text under a point of the page, or -1. */
static long byte_at(float x, float y) {
  const int row = page.top + (int)((y - (float)page.y) / (float)page.row);
  if (y < (float)page.y || row >= row_count || row < 0) return -1;
  const int column = (int)((x - (float)page.x) / page.each + 0.3f) - rows[row].indent;
  return (long)rows[row].from + (column < 0 ? 0 : column > rows[row].count ? rows[row].count : column);
}

/* The number at a point, or beside it where a finger is wide. */
static bool number_under(float x, float y, size_t *from, int *length) {
  const place *is = &places[chosen];
  for (float off = 0; off <= (held() ? 16 : 5) * scale; off += page.each / 2) for (int side = -1; side < 2; side += 2) {
    const long at = byte_at(x + off * (float)side, y);
    if (at >= (long)is->from && at < (long)is->to && looks[(size_t)at - is->from] == NUMBER && number_at(parts[is->part].text, (size_t)at, from, length)) return true;
  }
  return false;
}

static void remembers(int part) {
  if (undo_count && undo[undo_count - 1].part == part && !strcmp(undo[undo_count - 1].text, parts[part].text)) return;
  if (undo_count == 64) free(undo[0].text), memmove(undo, undo + 1, sizeof(undo) - sizeof(*undo)), --undo_count;
  undo[undo_count].part = part, undo[undo_count++].text = strdup(parts[part].text);
}
static void puts_back(int part, const char *text) {
  part_ *p = &parts[part];
  p->length = strlen(text), memcpy(p->text, text, p->length + 1);
  find_functions(part, false), cursor = -1, asks(part, 0);
}

static void types(const char *what, size_t removes_before, size_t removes_after) {
  const place *is = &places[chosen];
  size_t at = (size_t)cursor;
  if (at < is->from + removes_before || at + removes_after > is->to) return;
  if (clock_now() - typed > 1) remembers(is->part);
  changes(is->part, at - removes_before, removes_before + removes_after, what);
  cursor += (long)strlen(what) - (long)removes_before, typed = clock_now(), asks(is->part, 0.6);
}

static bool code_key(const char *key, size_t length, unsigned modifiers) {
#define KEY(name) (length == sizeof(name) - 1 && !memcmp(key, name, length))
  if (chosen < 0 || part_of(chosen) < 0) return false;
  const place *is = &places[chosen];
  const char *text = parts[is->part].text;
  if (modifiers & (DOLLY_ARETHA_CONTROL | DOLLY_ARETHA_META)) {
    if (length == 1 && (key[0] | 32) == 'z' && undo_count) { --undo_count; puts_back(undo[undo_count].part, undo[undo_count].text); free(undo[undo_count].text); return true; }
    return false;
  }
  if (cursor < 0) return false;
  int row = 0;
  while (row + 1 < row_count && (long)rows[row + 1].from <= cursor) ++row;
  const long column = cursor - (long)rows[row].from;
  if (length == 1) types((char[]){key[0], 0}, 0, 0);
  else if (KEY("Backspace")) types("", 1, 0);
  else if (KEY("Delete")) types("", 0, 1);
  else if (KEY("Tab")) types("  ", 0, 0);
  else if (KEY("Enter")) {
    size_t line = (size_t)cursor;
    while (line > is->from && text[line - 1] != '\n') --line;
    char more[80];
    snprintf(more, sizeof(more), "\n%*s", (int)strspn(text + line, " ") % 60, ""), types(more, 0, 0);
  } else if (KEY("ArrowLeft")) --cursor;
  else if (KEY("ArrowRight")) ++cursor;
  else if (KEY("Home")) cursor = (long)rows[row].from;
  else if (KEY("End")) cursor = (long)rows[row].from + rows[row].count;
  else if (KEY("ArrowUp") || KEY("ArrowDown")) {
    const int to = row + (KEY("ArrowDown") ? 1 : -1);
    if (to >= 0 && to < row_count) cursor = (long)rows[to].from + (column < rows[to].count ? column : rows[to].count);
  } else return false;
  cursor = cursor < (long)is->from ? (long)is->from : cursor > (long)is->to ? (long)is->to : cursor;
  for (row = 0; row + 1 < row_count && (long)rows[row + 1].from <= cursor;) ++row;
  const int fits = page.row ? page.high / page.row : 1;
  scrolled = row < scrolled ? row : row >= scrolled + fits ? row - fits + 1 : scrolled;
  return true;
}
