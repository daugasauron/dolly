/* The panel at the city's right, or below it where the window is upright: the open file's text or the terminal. It slides
 * in; the city, its buttons and its strip of time have what it leaves. */
static struct { int x, y, wide, high, head, foot, in_y, rows, each; double since; bool up; } panel;
static int city_wide, city_high;
static struct { int x, y, wide, high, at, grip; float count, fits; bool held; float hold; } bar;
static struct { float x, y; } last; /* the pointer */

static void place_panel(bool open, double now) {
  const int width = whitney_width(window), height = whitney_height(window), gap = px(narrow() ? 8 : 12);
  if (open && !panel.up) panel.since = now;
  panel.up = open, city_wide = width, city_high = height;
  if (!open) return;
  const float left = 1 - held_in(0, (float)(now - panel.since) / 0.15f, 1), away = left * left;
  if (narrow()) {
    panel.x = gap, panel.wide = width - 2 * gap, panel.high = height * (height < px(560) ? 66 : 58) / 100;
    panel.y = height - gap - panel.high + (int)(away * (float)(panel.high + gap)), city_high = panel.y - gap;
  } else {
    panel.y = gap, panel.high = height - 2 * gap, panel.wide = (int)fmaxf((float)width * 0.46f, (float)px(400));
    panel.x = width - gap - panel.wide + (int)(away * (float)(panel.wide + gap)), city_wide = panel.x - gap;
  }
  panel.head = held() ? px(44) : px(38), panel.foot = px(held() ? 26 : 30), panel.each = px(held() ? 21 : 24);
  const int inside = panel.high - panel.head - panel.foot - px(8);
  panel.rows = inside / panel.each, panel.in_y = panel.y + panel.head + px(4) + (inside - panel.rows * panel.each) / 2;
}

static bool in_panel(float x, float y) { return panel.up && x >= (float)panel.x && y >= (float)panel.y && x < (float)(panel.x + panel.wide) && y < (float)(panel.y + panel.high); }
static bool in_bar(float x, float y) { return in_panel(x, y) && bar.grip && x >= (float)(bar.x - px(held() ? 28 : 2)) && y >= (float)bar.y && y < (float)(bar.y + bar.high); }

/* `top` is the first of `count` rows that is seen. */
static void draw_bar(float top, float count) {
  bar.wide = px(12), bar.x = panel.x + panel.wide - bar.wide - px(1), bar.y = panel.y + panel.head, bar.high = panel.high - panel.head - panel.foot;
  bar.count = count, bar.fits = (float)panel.rows, bar.grip = 0;
  if (count <= bar.fits) { bar.held = false; return; }
  bar.grip = (int)held_in((float)px(32), (float)bar.high * bar.fits / count, (float)bar.high);
  bar.at = bar.y + (int)((float)(bar.high - bar.grip) * held_in(0, top / (count - bar.fits), 1));
  whitney_fill(window, bar.x, bar.y, bar.wide, bar.high, 0xff222222);
  whitney_fill(window, bar.x + px(2), bar.at, bar.wide - px(4), bar.grip, bar.held ? ACCENT : in_bar(last.x, last.y) ? 0xff9aa3a8 : 0xff596064);
}
/* The row on top for a grip that follows the pointer; a press beside the grip brings its middle there. */
static float bar_pressed(float y) {
  bar.held = true, bar.hold = y >= (float)bar.at && y < (float)(bar.at + bar.grip) ? y - (float)bar.at : (float)bar.grip / 2;
  return y - bar.hold;
}
static float bar_row(float y) { return held_in(0, (y - bar.hold - (float)bar.y) / fmaxf((float)(bar.high - bar.grip), 1), 1) * (bar.count - bar.fits); }

/* What is around the rows, over the ends of those that are half in. */
static void draw_around(const char *name, const char *facts, const char *keys, const char *wrong) {
  const int x = panel.x, y = panel.y, wide = panel.wide, high = panel.high, line = px(1) > 0 ? px(1) : 1, left = x + px(12), top = y + panel.head, end = panel.in_y + panel.rows * panel.each;
  whitney_fill(window, x, top, bar.x - x, panel.in_y - top, GROUND), whitney_fill(window, x, end, bar.x - x, y + high - panel.foot - end, GROUND); /* whole rows only */
  whitney_fill(window, x, y, wide, panel.head, BAR), whitney_fill(window, x, y + high - panel.foot, wide, panel.foot, wrong ? 0xff24244a : BAR);
  whitney_fill(window, x, y + panel.head - line, wide, line, EDGE), whitney_fill(window, x, y + high - panel.foot, wide, line, EDGE);
  whitney_fill(window, x, y, wide, line, EDGE), whitney_fill(window, x, y + high - line, wide, line, EDGE);
  whitney_fill(window, x, y, line, high, EDGE), whitney_fill(window, x + wide - line, y, line, high, EDGE);
  char part[300];
  const int room = (wide - px(12) - panel.head) / cell, middle = y + panel.head / 2, named = (int)strlen(name);
  put(left, middle, name, ACCENT);
  if (room - named > 6) snprintf(part, sizeof(part), "%.*s", room - named - 2, facts), put(left + wide_of(name) + 2 * cell, middle, part, SOFT);
  snprintf(part, sizeof(part), "%.*s", (wide - px(24)) / cell, wrong ? wrong : keys), put(left, y + high - panel.foot / 2, part, wrong ? ALERT : QUIET);
}
