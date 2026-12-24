// process-places tree N: 200 children, N at once as a build tool runs its jobs, each starting a child of its own, and that
// one a third, each waiting for its own: none may be refused. process-places full: children that stand still until one is refused, then ended.
#include <errno.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>
extern char **environ;
static char *self;
static int start(pid_t *pid, char *what, char *number) {
  return posix_spawn(pid, self, NULL, NULL, (char *[]){self, what, number, NULL}, environ);
}
static int ended(void) {
  int status;
  return wait(&status) > 0 && WIFEXITED(status) ? WEXITSTATUS(status) : 1;
}
int main(int argc, char **argv) {
  if (argc != 3) return 2;
  self = argv[0];
  int number = atoi(argv[2]), error, bad = 0; pid_t pid;
  if (!strcmp(argv[1], "stand")) for (;;) pause();
  if (!strcmp(argv[1], "job")) {
    if (number == 0) return usleep(20000);
    if ((error = start(&pid, "job", number == 2 ? "1" : "0"))) return fprintf(stderr, "a job: %s\n", strerror(error)), 1;
    return ended();
  }
  if (!strcmp(argv[1], "tree")) {
    for (int i = 0; i < 200; i++) {
      if (i >= number) bad += ended() != 0;
      if ((error = start(&pid, "job", "2"))) return fprintf(stderr, "job %d: %s\n", i, strerror(error)), 1;
    }
    for (int i = 0; i < number; i++) bad += ended() != 0;
    return bad != 0;
  }
  pid_t children[256]; int count = 0;
  while (count < 256 && !(error = start(&children[count], "stand", "0"))) count++;
  fprintf(stderr, "%d stand, then %s\n", count, strerror(error));
  for (int i = 0; i < count; i++) kill(children[i], SIGKILL), waitpid(children[i], NULL, 0);
  return error != EAGAIN || count < 40;
}
