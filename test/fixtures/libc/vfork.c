/* vfork: the child runs in the parent until it execs or exits. Its exec is a
 * spawn from the descriptors, directory and signal state it left; its exit a
 * child the parent waits for. What it changed is the parent's again after:
 * descriptors and their flags, the directory, the umask, the signal
 * dispositions and mask. The case runs itself as the programs the children
 * exec (argv[1] names the part). */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <libgen.h>
#include <signal.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>
#include "check.h"

extern char **environ;
static volatile sig_atomic_t children_ended, user_signals;
/* What a child saw, for the parent to check: the memory is the parent's. */
static volatile int seen, seen_errno, seen_second;
static void (*volatile seen_handler)(int), (*volatile seen_ignored)(int);
static int atexit_ran;

static void on_child(int number) { ++children_ended; }
static void on_user(int number) { ++user_signals; }
static void at_exit(void) { ++atexit_ran; }

static int child(const char *part)
{
	if (!strcmp(part, "write")) return write(1, "vforked", 7) == 7 ? 0 : 1;
	if (!strcmp(part, "exit")) return 7;
	if (!strcmp(part, "descriptors")) {
		for (int number = 3; number < 1024; ++number)
			if (fcntl(number, F_GETFD) != -1) return 1;
		return fcntl(0, F_GETFD) == -1 || fcntl(1, F_GETFD) == -1 || fcntl(2, F_GETFD) == -1;
	}
	if (!strcmp(part, "where")) {
		char directory[64];
		return !getcwd(directory, sizeof(directory)) || strcmp(directory, "/tmp");
	}
	if (!strcmp(part, "signals")) {
		struct sigaction usr1, usr2;
		sigset_t mask;
		return sigaction(SIGUSR1, NULL, &usr1) || sigaction(SIGUSR2, NULL, &usr2) || usr1.sa_handler != SIG_DFL ||
			usr2.sa_handler != SIG_DFL || sigprocmask(SIG_BLOCK, NULL, &mask) || sigismember(&mask, SIGUSR1) ||
			!sigismember(&mask, SIGUSR2);
	}
	/* The parent holds bytes 0 to 9: they are refused. */
	if (!strcmp(part, "locked")) {
		const int file = open(getenv("VFORK_LOCKED"), O_RDWR);
		struct flock range = {.l_type = F_WRLCK, .l_whence = SEEK_SET, .l_start = 0, .l_len = 10};
		return file < 0 || fcntl(file, F_SETLK, &range) != -1 || (errno != EAGAIN && errno != EACCES);
	}
	return 4;
}

static int ended(pid_t pid)
{
	int status;
	return pid > 0 && waitpid(pid, &status, 0) == pid && WIFEXITED(status) ? WEXITSTATUS(status) : -1;
}

static int same_file(int descriptor, const struct stat *before)
{
	struct stat now;
	return fstat(descriptor, &now) == 0 && now.st_dev == before->st_dev && now.st_ino == before->st_ino;
}

int main(int argc, char **argv)
{
	if (argc > 1) return child(argv[1]);
	char self[256] = {0}, here[256], *write_part[] = {"vfork", "write", NULL};
	CHECK(readlink("/proc/self/exe", self, sizeof(self) - 1) > 0 && getcwd(here, sizeof(here)));
	struct stat out;
	CHECK(fstat(1, &out) == 0);

	/* Exec: the child's descriptor 1 is the pipe, the parent's is not. */
	int pipe_ends[2];
	CHECK(pipe(pipe_ends) == 0);
	pid_t pid = vfork();
	if (pid == 0) {
		dup2(pipe_ends[1], 1);
		close(pipe_ends[0]);
		close(pipe_ends[1]);
		execv(self, write_part);
		_exit(127);
	}
	char text[16] = {0};
	CHECK(pid > 0 && close(pipe_ends[1]) == 0 && read(pipe_ends[0], text, sizeof(text)) == 7 && !strcmp(text, "vforked"));
	CHECK(ended(pid) == 0 && same_file(1, &out) && close(pipe_ends[0]) == 0);

	/* A failed exec, then _exit: a child to wait for, and SIGCHLD once. */
	struct sigaction on_chld = {.sa_handler = on_child, .sa_flags = SA_RESTART};
	CHECK(sigaction(SIGCHLD, &on_chld, NULL) == 0);
	if ((pid = vfork()) == 0) {
		execl("/no/such/program", "program", (char *)NULL);
		seen_errno = errno;
		_exit(127);
	}
	CHECK(pid > 0 && seen_errno == ENOENT && ended(pid) == 127 && children_ended == 1);
	if ((pid = vfork()) == 0) _exit(5);
	int status;
	CHECK(pid > 0 && waitpid(-1, &status, 0) == pid && WIFEXITED(status) && WEXITSTATUS(status) == 5);
	if ((pid = vfork()) == 0) _exit(6);
	siginfo_t information;
	CHECK(pid > 0 && waitid(P_PID, pid, &information, WEXITED) == 0 && information.si_status == 6);
	signal(SIGCHLD, SIG_DFL);

	/* exit in the child is _exit: the parent's atexit functions are its own. */
	CHECK(atexit(at_exit) == 0);
	if ((pid = vfork()) == 0) exit(3);
	CHECK(ended(pid) == 3 && atexit_ran == 0);

	/* Autoconf's AC_FUNC_FORK, as it writes it. */
	if ((pid = vfork()) == 0) _exit(close(fileno(stdout)) != 0);
	CHECK(ended(pid) == 0 && same_file(fileno(stdout), &out));

	/* Descriptors put back: numbers, files and flags; what the child made is gone. */
	const int plain = open("/dev/null", O_RDONLY), flagged = open("/dev/null", O_RDONLY | O_CLOEXEC);
	struct stat in, err, plain_file;
	CHECK(plain > 2 && flagged > 2 && fstat(0, &in) == 0 && fstat(2, &err) == 0 && fstat(plain, &plain_file) == 0);
	if ((pid = vfork()) == 0) {
		seen = open("/dev/null", O_RDONLY);
		close(0), close(1), close(2), close(plain);
		fcntl(flagged, F_SETFD, 0);
		ioctl(seen, FIOCLEX);
		_exit(0);
	}
	CHECK(ended(pid) == 0 && seen > flagged && fcntl(seen, F_GETFD) == -1 && errno == EBADF);
	CHECK(same_file(0, &in) && same_file(1, &out) && same_file(2, &err) && same_file(plain, &plain_file));
	CHECK(fcntl(plain, F_GETFD) == 0 && fcntl(flagged, F_GETFD) == FD_CLOEXEC);
	for (int number = 768; number < 1024; ++number) CHECK(fcntl(number, F_GETFD) == -1);
	/* The lowest number, as after fork. */
	if ((pid = vfork()) == 0) {
		close(0);
		seen = open("/dev/null", O_RDONLY);
		_exit(0);
	}
	CHECK(ended(pid) == 0 && seen == 0 && same_file(0, &in));

	/* A lock the parent holds outlives the child's close of its descriptor. */
	char locked[] = "/tmp/vfork-XXXXXX";
	const int file = mkstemp(locked);
	struct flock range = {.l_type = F_WRLCK, .l_whence = SEEK_SET, .l_start = 0, .l_len = 10};
	CHECK(file >= 0 && fcntl(file, F_SETLK, &range) == 0 && setenv("VFORK_LOCKED", locked, 1) == 0);
	if ((pid = vfork()) == 0) {
		close(file);
		_exit(0);
	}
	CHECK(ended(pid) == 0);
	if ((pid = vfork()) == 0) {
		execv(self, (char *[]){"vfork", "locked", NULL});
		_exit(127);
	}
	CHECK(ended(pid) == 0 && close(file) == 0 && unlink(locked) == 0);

	/* Every descriptor from 3 closed, then exec: the program has 0, 1 and 2. */
	if ((pid = vfork()) == 0) {
		for (int number = 3; number < 1024; ++number) close(number);
		execv(self, (char *[]){"vfork", "descriptors", NULL});
		_exit(127);
	}
	CHECK(ended(pid) == 0 && same_file(plain, &plain_file) && fcntl(flagged, F_GETFD) == FD_CLOEXEC);

	/* The directory and the umask. */
	const mode_t mask = umask(022);
	if ((pid = vfork()) == 0) {
		chdir("/tmp");
		umask(077);
		execv(self, (char *[]){"vfork", "where", NULL});
		_exit(127);
	}
	char now[256];
	CHECK(ended(pid) == 0 && getcwd(now, sizeof(now)) && !strcmp(now, here) && umask(mask) == 022);

	/* Signals: the child's dispositions and mask reach its program only. */
	struct sigaction on_usr1 = {.sa_handler = on_user};
	sigset_t before, after, usr2;
	sigemptyset(&usr2);
	sigaddset(&usr2, SIGUSR2);
	CHECK(sigaction(SIGUSR1, &on_usr1, NULL) == 0 && signal(SIGUSR2, SIG_IGN) != SIG_ERR);
	CHECK(sigprocmask(SIG_BLOCK, NULL, &before) == 0);
	if ((pid = vfork()) == 0) {
		struct sigaction usr1, ignored, standard = {.sa_handler = SIG_DFL};
		sigaction(SIGUSR1, &standard, &usr1);
		sigaction(SIGUSR2, &standard, &ignored);
		seen_handler = usr1.sa_handler;
		seen_ignored = ignored.sa_handler;
		sigprocmask(SIG_BLOCK, &usr2, NULL);
		execv(self, (char *[]){"vfork", "signals", NULL});
		_exit(127);
	}
	struct sigaction usr1, ignored;
	CHECK(ended(pid) == 0 && seen_handler == on_user && seen_ignored == SIG_IGN);
	CHECK(sigaction(SIGUSR1, NULL, &usr1) == 0 && usr1.sa_handler == on_user);
	CHECK(sigaction(SIGUSR2, NULL, &ignored) == 0 && ignored.sa_handler == SIG_IGN);
	CHECK(sigprocmask(SIG_BLOCK, NULL, &after) == 0 && !memcmp(&before, &after, sizeof(before)));
	/* A signal raised in the child waits for the parent's handler. */
	if ((pid = vfork()) == 0) {
		kill(getpid(), SIGUSR1);
		seen = user_signals;
		_exit(0);
	}
	CHECK(seen == 0 && user_signals == 1 && ended(pid) == 0);

	/* The child is the parent's process until it execs; it may lead a session. */
	const pid_t parent = getpid();
	if ((pid = vfork()) == 0) {
		seen = getpid();
		seen_second = setsid();
		seen_errno = setsid() == -1 ? errno : 0;
		_exit(0);
	}
	CHECK(ended(pid) == 0 && seen == parent && seen_second > 0 && seen_errno == EPERM);

	/* Refused: a vfork in the child, which goes on; the function. */
	if ((pid = vfork()) == 0) {
		seen = vfork();
		seen_errno = errno;
		execv(self, (char *[]){"vfork", "exit", NULL});
		_exit(127);
	}
	CHECK(ended(pid) == 7 && seen == -1 && seen_errno == ENOSYS);
	CHECK((vfork)() == -1 && errno == ENOSYS);

	/* execvp: a name on PATH, and one that is not. */
	CHECK(setenv("PATH", dirname(strdup(self)), 1) == 0);
	if ((pid = vfork()) == 0) {
		execvp(basename(self), (char *[]){"vfork", "exit", NULL});
		_exit(127);
	}
	CHECK(ended(pid) == 7);
	if ((pid = vfork()) == 0) {
		execvp("no-such-program", (char *[]){"no-such-program", NULL});
		seen_errno = errno;
		_exit(9);
	}
	CHECK(ended(pid) == 9 && seen_errno == ENOENT);

	/* The kernel's side: a parent that ignores SIGCHLD leaves no child to
	 * wait for; at the process limit vfork fails with EAGAIN. */
	signal(SIGCHLD, SIG_IGN);
	if ((pid = vfork()) == 0) _exit(1);
	CHECK(pid > 0 && waitpid(pid, &status, 0) == -1 && errno == ECHILD);
	signal(SIGCHLD, SIG_DFL);
	int made = 0;
	while ((pid = vfork()) != -1) {
		if (pid == 0) _exit(0);
		++made;
	}
	CHECK(errno == EAGAIN && made > 0 && made < 56);
	while (made && waitpid(-1, &status, 0) > 0) --made;
	CHECK(made == 0);
	return failures != 0;
}
