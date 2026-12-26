#define _GNU_SOURCE
// The banner, started with a pipe for what it says.
#include <errno.h>
#include <fcntl.h>
#include <spawn.h>
#include <stdlib.h>
#include <unistd.h>

extern char **environ;

int banner_start(const char *path) {
  int ends[2];
  pid_t child;
  char *arguments[] = {(char *)path, NULL};
  posix_spawn_file_actions_t actions;
  if (pipe2(ends, O_CLOEXEC | O_NONBLOCK) != 0) return -1;
  fcntl(ends[1], F_SETFL, 0);
  posix_spawn_file_actions_init(&actions);
  posix_spawn_file_actions_adddup2(&actions, ends[1], 1);
  const int failed = posix_spawnp(&child, path, &actions, NULL, arguments, environ);
  posix_spawn_file_actions_destroy(&actions);
  close(ends[1]);
  return failed ? -1 : ends[0];
}

long banner_said(int from, unsigned char *into, long most) { return (long)read(from, into, (size_t)most); }
