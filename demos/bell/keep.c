/* bell-keep: writes the bell to its output as soon as its file is whole: a line "NAME BYTES", then the bytes. `bell-keep screen` says
 * what is on the screen instead: "shown 0" the bench, "opens 0" that it is being started again, "part N" how much of what comes next is
 * loaded, in hundredths, as that writes it to /tmp/loading. `bell-keep size "WIDTH HEIGHT"` leaves the page's size in /tmp/page-size.
 * `bell-keep hits` reads a place of the picture a line, "X Y" in thousandths from its top left, and strikes the bell there by /tmp/bell.map.
 * The page that started it keeps the bell in the browser (public/main.mjs). */
#include <dirent.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

enum { MOST = 64 };
static struct { char name[256]; struct timespec changed; } known[MOST];

static int changed(const char *name, const struct stat *file) {
  for (int i = 0; i < MOST; i++) {
    if (known[i].name[0] != '\0' && strcmp(known[i].name, name) != 0) continue;
    const int first = known[i].name[0] == '\0';
    const int same = !first && known[i].changed.tv_sec == file->st_mtim.tv_sec && known[i].changed.tv_nsec == file->st_mtim.tv_nsec;
    snprintf(known[i].name, sizeof known[i].name, "%s", name);
    known[i].changed = file->st_mtim;
    return !same;
  }
  return 0;
}

static int look(int say) {
  DIR *folder = opendir("/bells");
  if (folder == NULL) return 0;
  for (struct dirent *entry; (entry = readdir(folder)) != NULL;) {
    char path[300], piece[65536];
    struct stat file;
    const char *end = strrchr(entry->d_name, '.');
    if (end == NULL || strcmp(end, ".body") != 0) continue;
    snprintf(path, sizeof path, "/bells/%s", entry->d_name);
    if (stat(path, &file) != 0 || !changed(entry->d_name, &file) || !say) continue;
    FILE *bell = fopen(path, "rb");
    if (bell == NULL) continue;
    /* The size of the file that is open: a stroke may have put another in its place since. */
    fseek(bell, 0, SEEK_END);
    long left = ftell(bell);
    rewind(bell);
    printf("%s %ld\n", entry->d_name, left);
    for (size_t count; left > 0 && (count = fread(piece, 1, sizeof piece, bell)) != 0; left -= (long)count) fwrite(piece, 1, count, stdout);
    fclose(bell);
    if (fflush(stdout) != 0) return -1;
  }
  return closedir(folder);
}

static void hit(int x, int y) {
  int columns, rows, point = -1;
  FILE *map = fopen("/tmp/bell.map", "r");
  if (map == NULL) return;
  if (fscanf(map, "%d %d", &columns, &rows) == 2 && x >= 0 && x < 1000 && y >= 0 && y < 1000)
    for (int skip = y * rows / 1000 * columns + x * columns / 1000; skip >= 0; skip--)
      if (fscanf(map, "%d", &point) != 1) point = -1;
  fclose(map);
  FILE *says = point < 0 ? NULL : fopen("/tmp/bell.says", "a");
  if (says == NULL) return;
  fprintf(says, "hit %d 1.0\n", point);
  fclose(says);
}

int main(int count, char **words) {
  const struct timespec pause = {0, 100000000};
  const int screen = count > 1 && strcmp(words[1], "screen") == 0;
  int shown = 0;
  double loaded = 0;
  if (count > 2 && strcmp(words[1], "size") == 0) {
    FILE *size = fopen("/tmp/page-size.new", "w");
    return size == NULL || fputs(words[2], size) < 0 || fclose(size) != 0 || rename("/tmp/page-size.new", "/tmp/page-size") != 0;
  }
  if (count > 1 && strcmp(words[1], "hits") == 0) {
    for (int x, y; scanf("%d %d", &x, &y) == 2;) hit(x, y);
    return 0;
  }
  if (!screen) {
    /* What is there before the first bell is came with the image or from the page. */
    while (access("/tmp/bench-shown", F_OK) != 0) nanosleep(&pause, NULL);
    look(0);
  }
  do {
    const int now = access("/tmp/bench-shown", F_OK) == 0;
    if (screen && now != shown) puts(now ? "shown 0" : "opens 0");
    if (screen && !now) {
      double part;
      FILE *loading = fopen("/tmp/loading", "r");
      if (loading != NULL && fscanf(loading, "%lf", &part) == 1 && part != loaded) printf("part %d\n", (int)((loaded = part) * 100));
      if (loading != NULL) fclose(loading);
    }
    shown = now;
    nanosleep(&pause, NULL);
  } while (fflush(stdout) == 0 && (screen || look(1) == 0));
  return 0;
}
