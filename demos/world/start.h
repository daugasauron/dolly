/* start.h: a process with a pipe into it and one out of it. */
#pragma once
#include <fcntl.h>
#include <signal.h>
#include <spawn.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;
struct plate { pid_t pid; int in, out; };

static inline void put_out(struct plate *p) {
  if (p->pid <= 0) return;
  close(p->in), close(p->out);
  kill(p->pid, SIGKILL);
  waitpid(p->pid, NULL, 0);
  *p = (struct plate){0};
}

static inline int start(char *const argv[], struct plate *out) {
  int down[2], up[2];
  if (pipe2(down, O_CLOEXEC) || pipe2(up, O_CLOEXEC)) return 0;
  posix_spawn_file_actions_t acts;
  posix_spawn_file_actions_init(&acts);
  posix_spawn_file_actions_adddup2(&acts, down[0], 0);
  posix_spawn_file_actions_adddup2(&acts, up[1], 1);
  const int error = posix_spawnp(&out->pid, argv[0], &acts, NULL, argv, environ);
  posix_spawn_file_actions_destroy(&acts);
  close(down[0]), close(up[1]);
  out->in = down[1], out->out = up[0];
  if (error) { close(down[1]), close(up[0]); *out = (struct plate){0}; }
  return !error;
}
