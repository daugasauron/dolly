/* creature-keep: the page's hands in the sandbox. `creature-keep watch` writes "shown 0" once the clay is on the screen (/tmp/clay-shown),
 * and after that each list of strokes that was written to /creatures/list: a line "list BYTES", then the bytes. `creature-keep size "WIDTH HEIGHT"` leaves the page's size in /tmp/page-size. */
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

static const char list[] = "/creatures/list";

static int watch(void) {
  const struct timespec pause = {0, 100000000};
  struct timespec last = {0, 0};
  while (access("/tmp/clay-shown", F_OK) != 0) nanosleep(&pause, NULL);
  puts("shown 0");
  while (fflush(stdout) == 0) {
    char text[8001];
    struct stat now;
    FILE *file = fopen(list, "rb");
    if (file != NULL && fstat(fileno(file), &now) == 0 && (now.st_mtim.tv_sec != last.tv_sec || now.st_mtim.tv_nsec != last.tv_nsec)) {
      const size_t length = fread(text, 1, sizeof text, file);
      last = now.st_mtim;
      if (length != 0 && length < sizeof text) {
        printf("list %zu\n", length);
        fwrite(text, 1, length, stdout);
      }
    }
    if (file != NULL) fclose(file);
    nanosleep(&pause, NULL);
  }
  return 0;
}

int main(int count, char **words) {
  if (count == 2 && strcmp(words[1], "watch") == 0) return watch();
  if (count == 3 && strcmp(words[1], "size") == 0) {
    FILE *size = fopen("/tmp/page-size.new", "w");
    return size == NULL || fputs(words[2], size) < 0 || fclose(size) != 0 || rename("/tmp/page-size.new", "/tmp/page-size") != 0;
  }
  fputs("usage: creature-keep watch | size \"WIDTH HEIGHT\"\n", stderr);
  return 2;
}
