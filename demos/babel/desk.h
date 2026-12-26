/* The monitor on the desk: above the kernel's own list of who runs, below a shell. What is typed there is run by /bin/sh. Part of furor.c, after machines.h. */
#pragma once
enum { DESK_WIDE = 480, DESK_HIGH = 270, ACROSS = 58, ROWS = 17, SAID = 64 };
static struct { char said[SAID][ACROSS + 1]; int lines, column; char typed[200]; int types, fresh, ran; box *runs; int busy; char listed[1024]; } desk_;
static uint8_t *desk_dots(void) { return (uint8_t *)&cell_rows[MOST_CELLS + WALL_WIDE * WALL_HIGH / 4]; }
static void desk_says(const char *text, int count) { /* With the wires held. */
  for (int i = 0; i < count; i++) {
    const char c = text[i];
    if (c == '\n' || desk_.column == ACROSS) { desk_.lines++, desk_.column = 0; memset(desk_.said[desk_.lines % SAID], 0, ACROSS + 1); if (c == '\n') continue; }
    if (c >= ' ') desk_.said[desk_.lines % SAID][desk_.column++] = c;
  }
  desk_.fresh = 1;
}
static void desk_runs(void) { /* What its command puts out; called where the wires are held. */
  if (!desk_.busy) return;
  char some[2048]; const long got = box_take(desk_.runs, some, sizeof some); if (got > 0) { desk_says(some, got); return; }
  if (got < 0 && (box_turn(desk_.runs), 1)) { box_state s; box_look(desk_.runs, &s); if (!s.runs) desk_.busy = 0, desk_.fresh = 1; }
}
static void desk_key(const char *key, int length) {
  pthread_mutex_lock(&wires);
  const int n = (int)strlen(desk_.typed);
  if (length == 1 && key[0] >= ' ' && n < (int)sizeof desk_.typed - 1) desk_.typed[n] = key[0], desk_.typed[n + 1] = 0;
  if (length == 9 && !memcmp(key, "Backspace", 9) && n) desk_.typed[n - 1] = 0;
  if (length == 5 && !memcmp(key, "Enter", 5) && n) {
    char line[256]; if (desk_.column) desk_says("\n", 1); snprintf(line, sizeof line, "$ %s\n", desk_.typed), desk_says(line, (int)strlen(line));
    if (!desk_.runs) desk_.runs = box_make(40);
    snprintf(line, sizeof line, "{ cd /tmp/office; %s\n} 2>&1", desk_.typed), box_live(desk_.runs, line); box_state s; const int why = errno; box_look(desk_.runs, &s); if (!s.pid) desk_says(line, snprintf(line, sizeof line, "/bin/sh: %s\n", strerror(why)));
    box_no_input(desk_.runs), desk_.busy = s.pid > 0, desk_.typed[0] = 0, desk_.ran++;
  }
  desk_.fresh = 1, pthread_mutex_unlock(&wires);
}
static void letters_at(uint8_t *at, int wide, int most, const char *text) {
  static uint8_t shapes[128][15][8]; static int made;
  if (!made) {
    made = 1; const float k = stbtt_ScaleForPixelHeight(&font, 15.5f); int ascent; stbtt_GetFontVMetrics(&font, &ascent, NULL, NULL);
    for (int c = '!'; c < 127; c++) { int x0, y0, x1, y1; stbtt_GetCodepointBitmapBox(&font, c, k, k, &x0, &y0, &x1, &y1); uint8_t one[32 * 32]; const int w = x1 - x0, h = y1 - y0; if (w > 32 || h > 32) continue;
      stbtt_MakeCodepointBitmap(&font, one, w, h, 32, k, k, c); for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) { const int px = x + x0, py = y + y0 + (int)(ascent * k + 0.5f); if (px >= 0 && px < 8 && py >= 0 && py < 15) shapes[c][py][px] = one[y * 32 + x]; } }
  }
  for (int i = 0; i < most && text[i]; i++) if (text[i] > ' ' && text[i] < 127) for (int y = 0; y < 15; y++) memcpy(at + y * wide + i * 8, shapes[(int)text[i]][y], 8);
}
static void letters(int row, const char *text) { letters_at(desk_dots() + (row * 15 + 7) * DESK_WIDE + 8, DESK_WIDE, ACROSS, text); }
/* On each machine's front what runs in it and its number; dark when nothing does. */
static int plates_show(void) {
  static int shown_[MACHINES] = {-1, -1}; int any_ = 0; uint8_t *dots = desk_dots() + DESK_WIDE * DESK_HIGH;
  for (int m = 0; m < MACHINES; m++, dots += 128 * 32) if (machines[m].pid + 1000000 * machines[m].line[0] + 1000 * machines[m].line[1] != shown_[m]) {
    char text[17]; const int pid = machines[m].pid; shown_[m] = pid + 1000000 * machines[m].line[0] + 1000 * machines[m].line[1], any_ = 1, memset(dots, 0, 128 * 32); if (!pid) continue;
    letters_at(dots + 128 + 6, 128, 15, machines[m].line), snprintf(text, sizeof text, "pid %d", pid), letters_at(dots + 128 * 16 + 6, 128, 15, text);
  }
  return any_;
}
static void processes_read(void) { /* By the pump, so that no picture waits for a file. */
  char now_[1024] = ""; FILE *f = fopen("/proc/processes", "r"); if (f) now_[fread(now_, 1, sizeof now_ - 1, f)] = 0, fclose(f);
  if (strcmp(now_, desk_.listed)) memcpy(desk_.listed, now_, sizeof now_), desk_.fresh = 1;
}
/* Once a picture; whether it has to go to the card. */
static int desk_shows(double time) {
  static int blinks;
  const int blink = desk_.types && (int)(time * 2) % 2; if (blink != blinks) blinks = blink, desk_.fresh = 1;
  if (!desk_.fresh || pthread_mutex_trylock(&wires)) return 0;
  desk_.fresh = 0, memset(desk_dots(), 0, DESK_WIDE * DESK_HIGH);
  int row = 0; letters(row++, "$ cat /proc/processes   (live)");
  for (const char *p = desk_.listed; *p && row < 9;) { char line[ACROSS + 1] = ""; const int n = (int)strcspn(p, "\n"); memcpy(line, p, n < ACROSS ? n : ACROSS), letters(row++, line), p += n + (p[n] != 0); }
  memset(desk_dots() + ((row * 15 + 12) * DESK_WIDE), 90, DESK_WIDE), row++;
  char typed[256]; snprintf(typed, sizeof typed, "%s%s%s", desk_.busy ? "" : "$ ", desk_.typed, blink ? "_" : ""); const int long_ = (int)strlen(typed), last = desk_.lines + (desk_.column > 0), many = ROWS - row - 1;
  for (int i = last > many ? last - many : 0; i < last; i++) if (i > desk_.lines - SAID) letters(row++, desk_.said[i % SAID]);
  letters(row, typed + (long_ > ACROSS ? long_ - ACROSS : 0)), pthread_mutex_unlock(&wires);
  return 1;
}
