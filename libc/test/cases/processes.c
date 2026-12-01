/* Programs and children: posix_spawn with file actions, popen, system,
 * execve keeping descriptors and ignored signals, waitpid and waitid, and a
 * record lock a parent holds that its child is refused. The case runs itself
 * as its child (argv[1] names the part). */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <spawn.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>
#include "check.h"

extern char **environ;

static int child(const char *part, const char *argument)
{
	if (!strcmp(part, "write")) return write(1, "spawned", 7) == 7 ? 0 : 1;
	if (!strcmp(part, "exit")) return 7;
	/* After execve: descriptor 9 is still open, SIGUSR2 still ignored. */
	if (!strcmp(part, "after-exec")) {
		struct sigaction action;
		return fcntl(9, F_GETFD) == 0 && sigaction(SIGUSR2, NULL, &action) == 0 &&
			action.sa_handler == SIG_IGN ? 42 : 1;
	}
	if (!strcmp(part, "exec")) {
		signal(SIGUSR2, SIG_IGN);
		if (dup2(1, 9) != 9) return 2;
		char *const arguments[] = {"processes", "after-exec", NULL};
		execve(argument, arguments, environ);
		return 3;
	}
	/* The parent holds bytes 0 to 9 of the file: they are refused, 10 on are free. */
	if (!strcmp(part, "lock")) {
		const int file = open(argument, O_RDWR);
		struct flock range = {.l_type = F_WRLCK, .l_whence = SEEK_SET, .l_start = 0, .l_len = 10};
		if (file < 0 || fcntl(file, F_SETLK, &range) != -1 || (errno != EAGAIN && errno != EACCES)) return 5;
		if (fcntl(file, F_GETLK, &range) || range.l_type != F_WRLCK || range.l_pid != getppid()) return 6;
		range = (struct flock){.l_type = F_WRLCK, .l_whence = SEEK_SET, .l_start = 10, .l_len = 10};
		return fcntl(file, F_SETLK, &range) ? 7 : 0;
	}
	return 4;
}

static int run(char *self, char *part, char *argument)
{
	char *arguments[] = {"processes", part, argument, NULL};
	pid_t pid;
	int status;
	if (posix_spawn(&pid, self, NULL, NULL, arguments, environ) || waitpid(pid, &status, 0) != pid) return -1;
	return WIFEXITED(status) ? WEXITSTATUS(status) : -1;
}

int main(int argc, char **argv)
{
	if (argc > 1) return child(argv[1], argv[2]);
	char self[256] = {0};
	CHECK(readlink("/proc/self/exe", self, sizeof(self) - 1) > 0);

	char path[] = "/tmp/processes-XXXXXX";
	const int file = mkstemp(path);
	CHECK(file >= 0);
	posix_spawn_file_actions_t actions;
	posix_spawn_file_actions_init(&actions);
	posix_spawn_file_actions_addopen(&actions, 1, path, O_WRONLY | O_TRUNC, 0);
	char *const write_arguments[] = {"processes", "write", NULL};
	pid_t pid;
	int status;
	CHECK(posix_spawn(&pid, self, &actions, NULL, write_arguments, environ) == 0 && pid > 0);
	CHECK(waitpid(pid, &status, 0) == pid && WIFEXITED(status) && WEXITSTATUS(status) == 0);
	posix_spawn_file_actions_destroy(&actions);
	char text[64] = {0};
	CHECK(pread(file, text, sizeof(text), 0) == 7 && !strcmp(text, "spawned"));

	struct flock range = {.l_type = F_WRLCK, .l_whence = SEEK_SET, .l_start = 0, .l_len = 10};
	CHECK(fcntl(file, F_SETLK, &range) == 0);
	CHECK(run(self, "lock", path) == 0);
	CHECK(close(file) == 0 && unlink(path) == 0);

	char *const exit_arguments[] = {"processes", "exit", NULL};
	CHECK(posix_spawn(&pid, self, NULL, NULL, exit_arguments, environ) == 0);
	siginfo_t information;
	CHECK(waitid(P_PID, pid, &information, WEXITED) == 0 && information.si_pid == pid &&
	      information.si_code == CLD_EXITED && information.si_status == 7);
	CHECK(posix_spawn(&pid, "/no/such/program", NULL, NULL, exit_arguments, environ) == ENOENT);
	CHECK(waitpid(-1, &status, WNOHANG) == -1 && errno == ECHILD);

	CHECK(run(self, "exec", self) == 42);

	FILE *pipe = popen("echo popen", "r");
	CHECK(pipe && fgets(text, sizeof(text), pipe) && !strcmp(text, "popen\n"));
	CHECK(pipe && pclose(pipe) == 0);
	status = system("exit 3");
	CHECK(WIFEXITED(status) && WEXITSTATUS(status) == 3);
	CHECK(system(NULL) != 0);
	return failures != 0;
}
