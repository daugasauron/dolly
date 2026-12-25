/* seen COMMAND...: runs a build and writes down what its compilers do, as they do it, to $SEEN (/tmp/seen).
 * The command finds this program under the compilers' names, first on its PATH. As one of them it starts the real one, which
 * is asked to name each header as it opens it (Clang's -H), and passes on all the rest it says.
 *   R TIME COMMAND             a build begins
 *   B TIME ID SOURCE           a compile begins          H TIME ID DEPTH HEADER   it opens a header
 *   L TIME ID OUTPUT           a link or an archive      X TIME ID LINE FILE<TAB>MESSAGE   an error
 *   E TIME ID STATUS BYTES OUTPUT   either has ended     Q TIME STATUS   the build has
 * Times are seconds since 1970, paths absolute. */
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <signal.h>
#include <spawn.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#define NAMES "/tmp/seen-names"
extern char **environ;
static const char *const names[] = {"cc", "c++", "gcc", "g++", "clang", "clang++", "ar"};
static int record;
static volatile pid_t child;

static double now(void) {
  struct timespec time;
  clock_gettime(CLOCK_REALTIME, &time);
  return (double)time.tv_sec + (double)time.tv_nsec / 1e9;
}

/* Whoever ends this ends what it started. */
static void ends(int signal_) { if (child > 0) kill(child, signal_); }

/* One write for each, so that compilers side by side never mix their lines. */
static void say(const char *form, ...) {
  char line[PATH_MAX + 600];
  __builtin_va_list more;
  __builtin_va_start(more, form);
  int length = vsnprintf(line, sizeof(line), form, more);
  __builtin_va_end(more);
  if (length >= (int)sizeof(line)) length = sizeof(line) - 1, line[length - 1] = '\n';
  if (write(record, line, (size_t)length) < 0) return;
}

/* The path from the root, without . and .. */
static const char *whole(const char *path) {
  static char made[2 * PATH_MAX];
  char from[2 * PATH_MAX] = "";
  if (path[0] != '/' && getcwd(from, PATH_MAX)) strcat(from, "/");
  strncat(from, path, PATH_MAX - 1);
  size_t length = 0;
  for (const char *at = from; *at;) {
    while (*at == '/') ++at;
    const size_t part = strcspn(at, "/");
    if (part == 2 && !strncmp(at, "..", 2)) while (length && made[--length] != '/') {}
    else if (part && !(part == 1 && *at == '.')) made[length++] = '/', memcpy(made + length, at, part), length += part;
    at += part;
  }
  made[length] = 0;
  return made;
}

static bool source(const char *name) {
  const char *dot = strrchr(name, '.');
  static const char *const ends[] = {".c", ".cc", ".cpp", ".cxx", ".C", ".c++", ".m", ".S"};
  for (size_t i = 0; dot && i < sizeof(ends) / sizeof(*ends); ++i)
    if (!strcmp(dot, ends[i])) return true;
  return false;
}

/* The next program of that name on the PATH behind this one's names. */
static bool real(const char *name, char *found) {
  for (const char *at = getenv("PATH"); at && *at; at += strspn(at, ":")) {
    const int length = (int)strcspn(at, ":");
    snprintf(found, PATH_MAX, "%.*s/%s", length, at, name);
    if ((length != (int)strlen(NAMES) || strncmp(at, NAMES, (size_t)length)) && access(found, X_OK) == 0) return true;
    at += length;
  }
  return false;
}

/* What a compiler says on its way: "... PATH" is a header it opens, all else is for whoever started it. */
static void told(char *line, int id, double when) {
  const size_t dots = strspn(line, ".");
  if (dots && line[dots] == ' ') {
    say("H %.4f %d %zu %s\n", when, id, dots, whole(line + dots + 1));
    return;
  }
  dprintf(2, "%s\n", line);
  char *error = strstr(line, "error: "), *colon = strchr(line, ':');
  if (error && colon && colon < error && colon[1] >= '0' && colon[1] <= '9') {
    *colon = 0;
    say("X %.4f %d %d %s\t%s\n", when, id, atoi(colon + 1), whole(line), error + 7);
  }
}

static int watched(const char *name, int count, char **arguments) {
  char program[PATH_MAX];
  if (!real(name, program)) return fprintf(stderr, "seen: there is no other %s\n", name), 127;
  const int id = getpid();
  const char *from = NULL, *to = NULL;
  bool compiles = false, archive = !strcmp(name, "ar"), asks = false;
  for (int i = 1; i < count; ++i) {
    if (!strcmp(arguments[i], "-o") && i + 1 < count) to = arguments[++i];
    else if (!strcmp(arguments[i], "-c")) compiles = true;
    else if (!strcmp(arguments[i], "-E") || !strcmp(arguments[i], "--version") || !strcmp(arguments[i], "-dumpmachine")) asks = true;
    else if (arguments[i][0] != '-' && source(arguments[i])) from = from ? from : arguments[i];
    else if (archive && i > 1 && !to) to = arguments[i];
  }
  if (asks || (!from && !to)) return execv(program, arguments), 127;
  char **with = calloc((size_t)count + 5, sizeof(*with));
  memcpy(with, arguments, (size_t)count * sizeof(*with));
  if (from && !archive) with[count] = "-Xclang", with[count + 1] = "-H", with[count + 2] = "-Xclang", with[count + 3] = "-sys-header-deps";
  char object[PATH_MAX];
  if (!to && compiles) {
    const char *last = strrchr(from, '/');
    snprintf(object, sizeof(object), "%s", last ? last + 1 : from), strcpy(strrchr(object, '.'), ".o"), to = object;
  }
  if (!to) to = "a.out";
  if (from && !archive) say("B %.4f %d %s\n", now(), id, whole(from));
  else say("L %.4f %d %s\n", now(), id, whole(to));
  int said[2];
  if (pipe2(said, O_CLOEXEC) < 0) return perror("seen"), 1;
  posix_spawn_file_actions_t actions;
  posix_spawn_file_actions_init(&actions);
  posix_spawn_file_actions_adddup2(&actions, said[1], 2);
  const int failed = posix_spawn((pid_t *)&child, program, &actions, NULL, with, environ);
  close(said[1]);
  if (failed) return fprintf(stderr, "seen: %s: %s\n", program, strerror(failed)), 126;
  static char text[1 << 16];
  size_t held = 0;
  for (ssize_t got; (got = read(said[0], text + held, sizeof(text) - 1 - held)) > 0 || (got < 0 && errno == EINTR);) {
    if (got < 0) continue;
    const double when = now();
    held += (size_t)got, text[held] = 0;
    char *line = text;
    for (char *end; (end = strchr(line, '\n')); line = end + 1) *end = 0, told(line, id, when);
    held = strlen(line);
    if (held == sizeof(text) - 1) held = 0; /* No line is so long. */
    memmove(text, line, held);
  }
  if (held) text[held] = 0, told(text, id, now());
  int status = 0;
  while (waitpid(child, &status, 0) < 0 && errno == EINTR) {}
  status = WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status);
  struct stat made;
  say("E %.4f %d %d %lld %s\n", now(), id, status, stat(to, &made) ? 0LL : (long long)made.st_size, whole(to));
  return status;
}

int main(int count, char **arguments) {
  const char *last = strrchr(arguments[0], '/'), *name = last ? last + 1 : arguments[0], *path = getenv("SEEN");
  record = open(path ? path : "/tmp/seen", O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, 0644);
  signal(SIGTERM, ends), signal(SIGINT, ends);
  for (size_t i = 0; i < sizeof(names) / sizeof(*names); ++i)
    if (!strcmp(name, names[i])) return watched(name, count, arguments);
  if (count < 2) return fputs("usage: seen COMMAND...\n", stderr), 2;
  char self[PATH_MAX], first[PATH_MAX * 2];
  if (!real("seen", self)) return fputs("seen: seen itself is not on the PATH\n", stderr), 1;
  mkdir(NAMES, 0755);
  for (size_t i = 0; i < sizeof(names) / sizeof(*names); ++i) {
    snprintf(first, sizeof(first), NAMES "/%s", names[i]);
    unlink(first);
    if (symlink(self, first)) return perror(first), 1;
  }
  snprintf(first, sizeof(first), NAMES ":%s", getenv("PATH") ? getenv("PATH") : "/usr/bin");
  setenv("PATH", first, 1);
  char command[1000] = "";
  for (int i = 1; i < count; ++i) strncat(command, arguments[i], sizeof(command) - strlen(command) - 2), strcat(command, i + 1 < count ? " " : "");
  say("R %.4f %s\n", now(), command);
  const int failed = posix_spawnp((pid_t *)&child, arguments[1], NULL, NULL, arguments + 1, environ);
  if (failed) return fprintf(stderr, "seen: %s: %s\n", arguments[1], strerror(failed)), 127;
  int status = 0;
  while (waitpid(child, &status, 0) < 0 && errno == EINTR) {}
  status = WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status);
  say("Q %.4f %d\n", now(), status);
  return status;
}
