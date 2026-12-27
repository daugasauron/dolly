// What passes down a tree of processes stops at a child that leads a session
// of its own: a parent's fatal signal, its deadline and Ctrl-C.
// Usage: process-session                 checks signals, deadlines, wait and the terminal
//        process-session interrupt FILE  prints SESSION-READY and waits for Ctrl-C
//        process-session interrupted FILE  checks what that Ctrl-C left
#define _GNU_SOURCE
#include <dolly/process.h>
#include <dolly/runtime.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;
static int failures;
#define CHECK(condition) do { if (!(condition)) { \
  fprintf(stderr, "SESSION FAIL line %d: %s (errno %d)\n", __LINE__, #condition, errno); \
  ++failures; } } while (0)

enum how { PLAIN, FLAG, POSIX_SPAWN, VFORK, HOWS };
/* A child and its own child. */
struct pair { pid_t child, grandchild; };
struct family { struct pair plain, session; };

static const dolly_process_fd_mapping standard[] = {{0, 0}, {1, 1}, {2, 2}};

static pid_t start(const char *self, char *mode, enum how how, double timeout) {
  char *arguments[] = {(char *)self, mode, NULL};
  if (how == PLAIN || how == FLAG)
    return dolly_spawn_flags(self, 2, arguments, NULL, NULL, DOLLY_PROCESS_INHERIT_FDS_ALL, standard, 3, timeout,
                             how == FLAG ? DOLLY_PROCESS_SPAWN_SESSION : 0);
  pid_t pid = -1;
  if (how == POSIX_SPAWN) {
    posix_spawnattr_t attributes;
    posix_spawnattr_init(&attributes);
    posix_spawnattr_setflags(&attributes, POSIX_SPAWN_SETSID);
    return posix_spawn(&pid, self, NULL, &attributes, arguments, environ) == 0 ? pid : -1;
  }
  if ((pid = vfork()) == 0) {
    if (setsid() < 0 || setsid() != -1) _exit(126);
    execve(self, arguments, environ);
    _exit(127);
  }
  return pid;
}

/* A pair of SELF's processes; the child reports the grandchild on descriptor 9. */
static struct pair start_pair(const char *self, enum how how, double timeout) {
  int report[2];
  struct pair pair = {-1, -1};
  if (pipe(report) != 0 || dup2(report[1], 9) != 9) return pair;
  close(report[1]);
  pair.child = start(self, "pair", how, timeout);
  close(9);
  if (read(report[0], &pair.grandchild, sizeof(pair.grandchild)) != sizeof(pair.grandchild)) pair.grandchild = -1;
  close(report[0]);
  return pair;
}

static int runs(pid_t pid) { return pid > 0 && kill(pid, 0) == 0; }

/* An orphan that a signal ended is reaped in its own time. */
static int ends(pid_t pid) {
  for (int tenth = 0; tenth < 100; ++tenth) {
    if (kill(pid, 0) == -1 && errno == ESRCH) return 1;
    usleep(100000);
  }
  return 0;
}

/* The parent of FAMILY has ended: its plain pair did too, the other runs until it is signalled. */
static void check_left(struct family family) {
  CHECK(family.plain.child > 0 && family.plain.grandchild > 0 && family.session.child > 0);
  CHECK(ends(family.plain.child) && ends(family.plain.grandchild));
  CHECK(runs(family.session.child) && runs(family.session.grandchild));
  CHECK(kill(-family.session.child, SIGTERM) == 0);
  CHECK(ends(family.session.child) && ends(family.session.grandchild));
}

static void parent_ends(const char *self, enum how how, int signal_number) {
  static char *const modes[] = {[FLAG] = "parent1", [POSIX_SPAWN] = "parent2", [VFORK] = "parent3"};
  int report[2];
  struct family family = {{-1, -1}, {-1, -1}};
  CHECK(pipe(report) == 0 && dup2(report[1], 8) == 8 && close(report[1]) == 0);
  // Its deadline leaves it the time to start its four.
  const pid_t parent = start(self, modes[how], PLAIN, signal_number == 0 ? 3000 : -1);
  close(8);
  CHECK(read(report[0], &family, sizeof(family)) == sizeof(family));
  close(report[0]);
  if (signal_number != 0) CHECK(kill(parent, signal_number) == 0);
  int status = -1;
  CHECK(waitpid(parent, &status, 0) == parent);
  CHECK(signal_number == 0 ? WIFEXITED(status) && WEXITSTATUS(status) == 124
                           : WIFSIGNALED(status) && WTERMSIG(status) == signal_number);
  check_left(family);
}

int main(int argc, char **argv) {
  const char *self = argv[0], *mode = argc > 1 ? argv[1] : "";
  if (strcmp(mode, "rest") == 0) return sleep(60), 1;
  if (strcmp(mode, "exit") == 0) return getppid() > 0 ? 7 : 1;
  if (strcmp(mode, "abandon") == 0) {
    for (int index = 0; index < 10; ++index) if (start(self, "late", FLAG, -1) <= 0) return 1;
    return 0;
  }
  /* Ends once its parent has: as an orphan. */
  if (strcmp(mode, "late") == 0) {
    while (getppid() > 0) usleep(1000);
    return 0;
  }
  if (strcmp(mode, "pair") == 0) {
    fcntl(9, F_SETFD, FD_CLOEXEC);
    const pid_t grandchild = start(self, "rest", PLAIN, -1);
    if (write(9, &grandchild, sizeof(grandchild)) != sizeof(grandchild)) return 1;
    return close(9), sleep(60), 1;
  }
  if (strncmp(mode, "parent", 6) == 0) {
    fcntl(8, F_SETFD, FD_CLOEXEC);
    const struct family family = {start_pair(self, PLAIN, -1), start_pair(self, mode[6] - '0', -1)};
    if (write(8, &family, sizeof(family)) != sizeof(family)) return 1;
    return close(8), sleep(60), 1;
  }
  /* The boot terminal is its foreground's, which such a child has left. */
  if (strcmp(mode, "terminal") == 0) {
    char *arguments[] = {argv[0], "exit", NULL};
    return dolly_spawn_foreground(self, 2, arguments, 0) == -EBUSY && tcgetpgrp(0) != getpid() ? 0 : 1;
  }
  if (strcmp(mode, "interrupt") == 0) {
    const struct family family = {start_pair(self, PLAIN, -1), start_pair(self, FLAG, -1)};
    if (dolly_write_file(argv[2], &family, sizeof(family)) != 0) return 1;
    puts("SESSION-READY");
    fflush(stdout);
    return sleep(60), 1;
  }
  if (strcmp(mode, "interrupted") == 0) {
    struct family family = {{-1, -1}, {-1, -1}};
    FILE *file = fopen(argv[2], "r");
    CHECK(file != NULL && fread(&family, sizeof(family), 1, file) == 1);
    check_left(family);
    return failures != 0;
  }

  for (enum how how = FLAG; how < HOWS; ++how) parent_ends(self, how, SIGTERM);
  parent_ends(self, FLAG, SIGKILL);
  parent_ends(self, FLAG, 0);

  /* It is its parent's child as any other. */
  int status = -1;
  const pid_t leader = start(self, "exit", FLAG, -1);
  CHECK(leader > 0 && waitpid(leader, &status, 0) == leader && WIFEXITED(status) && WEXITSTATUS(status) == 7);
  /* A deadline of its own ends it and its descendants. */
  const struct pair timed = start_pair(self, FLAG, 1000);
  CHECK(waitpid(timed.child, &status, 0) == timed.child && WIFEXITED(status) && WEXITSTATUS(status) == 124);
  CHECK(ends(timed.grandchild));

  /* 300 of them whose parent has gone are reaped: the process table holds 56. */
  for (int round = 0; round < 30; ++round) {
    const pid_t parent = start(self, "abandon", PLAIN, -1);
    CHECK(parent > 0 && waitpid(parent, &status, 0) == parent && WIFEXITED(status) && WEXITSTATUS(status) == 0);
    int left = 1;
    for (int tenth = 0; left != 0 && tenth < 100; ++tenth) {
      FILE *list = fopen("/proc/processes", "r");
      left = 0;
      for (char line[4096]; fgets(line, sizeof(line), list) != NULL;) left += strstr(line, " late") != NULL;
      fclose(list);
      if (left != 0) usleep(100000);
    }
    CHECK(left == 0);
  }

  const pid_t terminal = start(self, "terminal", FLAG, -1);
  CHECK(waitpid(terminal, &status, 0) == terminal && WIFEXITED(status) && WEXITSTATUS(status) == 0);
  char *arguments[] = {argv[0], "exit", NULL};
  CHECK(dolly_spawn_flags(self, 2, arguments, NULL, NULL, DOLLY_PROCESS_INHERIT_FDS_ALL, standard, 3, -1,
                          DOLLY_PROCESS_SPAWN_SESSION | DOLLY_PROCESS_SPAWN_FOREGROUND) == -EINVAL);
  return failures != 0;
}
