// process-places tree N: 200 children, N at once as a build tool runs its jobs, each starting a child of its own, and that
// one a third, each waiting for its own: none may be refused. process-places killed: a process killed while its spawn waits
// for a place starts nothing later, and the next to ask is served. process-places full: children that stand still until one
// is refused, then ended.
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/wait.h>
#include <time.h>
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
static int listed(void) {
  FILE *list = fopen("/proc/processes", "r"); int count = 0, c;
  while ((c = getc(list)) != EOF) count += c == '\n';
  fclose(list);
  return count;
}
// A child whose standard input is a pipe, given back: what it does begins with a byte on it.
static int told(pid_t *pid, char *what, char *number) {
  int ends[2]; posix_spawn_file_actions_t actions;
  if (pipe2(ends, O_CLOEXEC) || posix_spawn_file_actions_init(&actions) || posix_spawn_file_actions_adddup2(&actions, ends[0], 0) ||
      posix_spawn(pid, self, &actions, NULL, (char *[]){self, what, number, NULL}, environ)) exit(3);
  close(ends[0]);
  return ends[1];
}
static int killed(void) {
  struct rlimit limit; getrlimit(RLIMIT_NPROC, &limit);
  pid_t runs, first, second, stand[256]; int count = 0, status;
  const int run = told(&runs, "run", "0"), ask_first = told(&first, "ask", "1"), ask_second = told(&second, "ask", "2");
  unlink("/tmp/marked-1"); unlink("/tmp/marked-2");
  while (listed() < (int)limit.rlim_cur) if (start(&stand[count++], "stand", "0")) return 4;
  // While a process runs, a spawn waits.
  write(run, "", 1); write(ask_first, "", 1); usleep(300000); write(ask_second, "", 1); usleep(300000);
  if (kill(first, SIGKILL) || waitpid(first, &status, 0) != first || !WIFSIGNALED(status) || WTERMSIG(status) != SIGKILL) return 5;
  if (waitpid(second, &status, WNOHANG) != 0) return 6;
  // The places a job's shell leaves are four: the second has one once six are free.
  for (int i = 0; i < 6; i++) kill(stand[--count], SIGKILL), waitpid(stand[count], NULL, 0);
  if (waitpid(second, &status, 0) != second || status) return 7;
  kill(runs, SIGKILL), waitpid(runs, NULL, 0);
  while (count) kill(stand[--count], SIGKILL), waitpid(stand[count], NULL, 0);
  return access("/tmp/marked-2", F_OK) || !access("/tmp/marked-1", F_OK) ? 8 : 0;
}
int main(int argc, char **argv) {
  if (argc != 3) return 2;
  self = argv[0];
  int number = atoi(argv[2]), error, bad = 0; pid_t pid;
  if (!strcmp(argv[1], "stand")) for (;;) pause();
  if (!strcmp(argv[1], "run") || !strcmp(argv[1], "ask")) {
    char byte; read(0, &byte, 1);
    if (argv[1][0] == 'r') for (;;) clock();
    return start(&pid, "mark", argv[2]) || ended();
  }
  if (!strcmp(argv[1], "mark")) return close(open(number == 1 ? "/tmp/marked-1" : "/tmp/marked-2", O_CREAT | O_WRONLY, 0644));
  if (!strcmp(argv[1], "killed")) return killed();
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
  while (count < 256 && !(error = start(&children[count], "stand", "0"))) if (++count == 40) fputs("40 stand\n", stderr);
  fprintf(stderr, "%d stand, then %s\n", count, strerror(error));
  for (int i = 0; i < count; i++) kill(children[i], SIGKILL), waitpid(children[i], NULL, 0);
  return error != EAGAIN || count < 40;
}
