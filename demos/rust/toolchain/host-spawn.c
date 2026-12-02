/* The two calls of Dolly's runtime that rust-linker.c makes, for its build on the host
 * (build-rust-toolchain.sh): /bin/cc is Dolly's cc built natively, DOLLY_HOST_CC. */
#define _GNU_SOURCE
#include <errno.h>
#include <spawn.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>

extern char **environ;

int dolly_spawn(const char *path, int argc, char **argv, int stdin_fd, int stdout_fd, int stderr_fd) {
  (void)stdin_fd, (void)stdout_fd, (void)stderr_fd;
  if (strcmp(path, "/bin/cc")) return -ENOENT;
  char **args = calloc((size_t)argc + 2, sizeof(*args));
  if (!args) return -ENOMEM;
  int count = 0;
  args[count++] = DOLLY_HOST_CC;
  args[count++] = "--dolly-toolchain-mode=c";
  /* The host's rustc names the target to a linker of another flavour than its own
   * (rustc_codegen_ssa back/link.rs); rustc in Dolly, whose host is the target, does not. */
  for (int i = 1; i < argc; i++)
    if (strncmp(argv[i], "--target=", 9)) args[count++] = argv[i];
  pid_t pid;
  int error = posix_spawn(&pid, DOLLY_HOST_CC, NULL, NULL, args, environ);
  free(args);
  return error ? -error : pid;
}

int dolly_wait(int pid, int *status) {
  int raw;
  if (waitpid(pid, &raw, 0) != pid) return -errno;
  *status = WIFEXITED(raw) ? WEXITSTATUS(raw) : 128 + WTERMSIG(raw);
  return 0;
}
