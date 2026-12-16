/* nest's command: through the shell, its windows in nest's space. */
#include <dolly/aretha.h>
#include <spawn.h>
#include <stdlib.h>

extern char **environ;

/* The command run by /bin/sh -c with the space variable set to `space`; its pid, or -1. */
int nest_spawn(const char *space, const char *command) {
  char *arguments[] = {"sh", "-c", (char *)command, NULL};
  pid_t pid;
  if (setenv(DOLLY_ARETHA_SPACE_VARIABLE, space, 1) != 0) return -1;
  return posix_spawn(&pid, "/bin/sh", NULL, NULL, arguments, environ) == 0 ? pid : -1;
}
