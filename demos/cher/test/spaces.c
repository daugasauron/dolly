/* Window spaces (aretha@0, host/aretha): /dev/win/space makes /dev/win/sN with its own `new` and `wm`; a
 * window made there is its manager's, not /dev/win/wm's; `scanout` is the root's alone; the handle
 * closed, each window of the space is told CLOSE, and with its last window the space is gone.
 * Prints "spaces: checks passed" or the check that failed. */
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#define CHECK(condition) do { if (!(condition)) { \
  printf("spaces: failed line %d: %s (errno %d)\n", __LINE__, #condition, errno); \
  exit(1); \
} } while (0)

/* What the file gives in one read, as text. */
static void read_text(int file, char *text, size_t capacity) {
  const ssize_t count = read(file, text, capacity - 1);
  CHECK(count > 0);
  text[count] = 0;
}

int main(void) {
  char space[64], path[96], text[1024];
  struct stat status;
  /* /dev/win/wm is held by no one here: it lists every window of the root space. */
  const int handle = open("/dev/win/space", O_RDONLY);
  CHECK(handle >= 0);
  read_text(handle, space, sizeof(space));
  CHECK(strncmp(space, "/dev/win/s", 10) == 0);
  space[strcspn(space, "\n")] = 0;
  CHECK(read(handle, text, sizeof(text)) == 0); /* Its path once. */
  CHECK(write(handle, "x", 1) == -1 && errno == EBADF);

  snprintf(path, sizeof(path), "%s/wm", space);
  const int manager = open(path, O_RDWR | O_NONBLOCK);
  CHECK(manager >= 0);
  snprintf(path, sizeof(path), "%s/new", space);
  const int ctl = open(path, O_RDWR);
  CHECK(ctl >= 0);
  read_text(ctl, text, sizeof(text));
  const unsigned long long id = strtoull(text, NULL, 10);
  CHECK(id != 0);
  CHECK(dprintf(ctl, "title nested\n") > 0);
  read_text(manager, text, sizeof(text));
  char expected[64];
  snprintf(expected, sizeof(expected), "new %llu ", id);
  CHECK(strstr(text, expected) != NULL && strstr(text, " nested\n") != NULL);
  snprintf(path, sizeof(path), "%s/%llu/frame", space, id);
  CHECK(stat(path, &status) == 0);
  snprintf(path, sizeof(path), "/dev/win/%llu", id);
  CHECK(stat(path, &status) != 0); /* Not in the root space. */
  CHECK(write(manager, "scanout 0\n", 10) == -1 && errno == EINVAL);

  /* Its events: CLOSE (type 64) once the handle is closed. */
  snprintf(path, sizeof(path), "%s/%llu/events", space, id);
  const int events = open(path, O_RDONLY | O_NONBLOCK);
  CHECK(events >= 0);
  CHECK(close(handle) == 0);
  unsigned char record[128];
  CHECK(read(events, record, sizeof(record)) == sizeof(record) && record[0] == 64);
  snprintf(path, sizeof(path), "%s/new", space);
  CHECK(open(path, O_RDWR) == -1);

  /* Its last window gone, so is the space. */
  CHECK(close(events) == 0 && close(ctl) == 0 && close(manager) == 0);
  CHECK(stat(space, &status) != 0);
  printf("spaces: checks passed\n");
  return 0;
}
