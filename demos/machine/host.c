// What the machine asks of the system: which files there are, what the programs' tapes say, and programs taped as they are made.
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <spawn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

static char *out;
static size_t size, room;

static void put(const char *text, size_t length) {
  if (size + length + 1 > room) out = realloc(out, room = (room + length) * 2 + 65536);
  memcpy(out + size, text, length), size += length, out[size] = 0;
}

static int ends(const char *name, const char *end) {
  const size_t a = strlen(name), b = strlen(end);
  return a > b && strcmp(name + a - b, end) == 0;
}

// 0 a program, 1 text, 2 a library, 3 a header, 4 a page of help, 5 a picture or a font, 6 anything else.
static int kind(const char *path) {
  if (ends(path, ".a") || ends(path, ".o") || strstr(path, ".so")) return 2;
  if (ends(path, ".h") || ends(path, ".hpp") || strstr(path, "/include/")) return 3;
  if (strstr(path, "/man/")) return 4;
  if (ends(path, ".ttf") || ends(path, ".png") || ends(path, ".otf") || ends(path, ".jpg")) return 5;
  unsigned char head[256];
  const int file = open(path, O_RDONLY | O_CLOEXEC);
  if (file < 0) return 6;
  const ssize_t got = read(file, head, sizeof head);
  close(file);
  if (got >= 4 && memcmp(head, "\0asm", 4) == 0) return 0;
  for (ssize_t i = 0; i < got; i++) if (head[i] == 0) return 6;
  return 1;
}

static void walk(const char *folder) {
  struct dirent **names;
  const int count = scandir(folder[0] ? folder : "/", &names, NULL, alphasort);
  for (int i = 0; i < count; i++) {
    const char *name = names[i]->d_name;
    char path[1024], line[1100];
    struct stat about;
    if (strcmp(name, ".") && strcmp(name, "..") && snprintf(path, sizeof path, "%s/%s", folder, name) < (int)sizeof path && lstat(path, &about) == 0) {
      if (S_ISDIR(about.st_mode)) {
        if (strcmp(path, "/proc") && strcmp(path, "/dev") && strcmp(path, "/tape") && strcmp(path, "/tmp/machine")) walk(path);
      } else if (S_ISREG(about.st_mode)) put(line, (size_t)snprintf(line, sizeof line, "%lld %d %s\n", (long long)about.st_size, kind(path), path));
    }
    free(names[i]);
  }
  if (count >= 0) free(names);
}

// Every file, a line each: its size, its kind and its path.
const char *machine_files(size_t *length) {
  size = 0;
  put("", 0);
  const char *root = getenv("MACHINE_FILES");  // A list made elsewhere, for looking at the room on another computer.
  if (root) {
    const int file = open(root, O_RDONLY);
    char piece[65536];
    for (ssize_t got; file >= 0 && (got = read(file, piece, sizeof piece)) > 0;) put(piece, (size_t)got);
    close(file);
  } else walk("");
  *length = size;
  return out;
}

static struct { char name[64]; int file; } tapes[4096];
static int count;

// What has come to the tapes since: the next piece of one of them, which one in *WHICH; 0 when there is nothing new.
long machine_tapes(const char *folder, int *which, unsigned char *into, long most) {
  static int looked, at;
  if (!looked) {
    struct dirent **names;
    const int found = scandir(folder, &names, NULL, alphasort);
    for (int i = 0; i < found; i++) {
      const char *name = names[i]->d_name;
      int known = strlen(name) < 24 || strlen(name) > 60 || name[7] != '-' || strchr(name, '.') != NULL;
      for (int k = count; k-- > 0 && !known;) known = strcmp(tapes[k].name, name) == 0;
      if (!known && count < 4096) {
        char path[512];
        snprintf(path, sizeof path, "%s/%s", folder, name);
        strcpy(tapes[count].name, name);
        tapes[count++].file = open(path, O_RDONLY | O_CLOEXEC);
      }
      free(names[i]);
    }
    if (found >= 0) free(names);
    looked = 1, at = 0;
  }
  for (; at < count; at++) {
    const ssize_t got = tapes[at].file < 0 ? 0 : read(tapes[at].file, into, (size_t)most);
    if (got > 0) return *which = at, got;
  }
  return looked = 0;
}

long machine_tape_name(int which, char *into) { return (long)strlen(strcpy(into, tapes[which].name)); }

// A tape that is done with: closed and taken away. Its number stays.
void machine_forget(const char *folder, int which) {
  char path[512];
  if (tapes[which].file < 0) return;
  close(tapes[which].file), tapes[which].file = -1;
  snprintf(path, sizeof path, "%s/%s", folder, tapes[which].name);
  unlink(path);
}

// PATH made to tape its calls before it is started, and its starter told by the file DONE. 0 when it does.
int machine_tape(const char *path, const char *done) {
  char *arguments[] = {"taped", "/usr/lib/machine/tape.wasm", (char *)path, NULL};
  posix_spawn_file_actions_t actions;
  posix_spawn_file_actions_init(&actions);
  posix_spawn_file_actions_addopen(&actions, 1, "/dev/null", O_WRONLY, 0);
  pid_t child;
  int status = 127;
  if (posix_spawnp(&child, "taped", &actions, NULL, arguments, environ) == 0) while (waitpid(child, &status, 0) < 0 && errno == EINTR) {}
  posix_spawn_file_actions_destroy(&actions);
  close(open(done, O_WRONLY | O_CREAT | O_CLOEXEC, 0644));
  return status;
}
