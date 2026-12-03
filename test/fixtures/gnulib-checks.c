/* What gnulib's configure asks of the libc: a sleep near time_t's maximum, interrupted by
 * SIGALRM, leaves nearly all of it (m4/nanosleep.m4), futimens(AT_FDCWD, NULL) fails with
 * EBADF, and setting a file's times moves its change time on unless both are omitted
 * (tests/test-utimens-common.h). */
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

static void on_alarm(int signal) { (void)signal; }

static long long changed(const char *path)
{
	struct stat status;
	nanosleep(&(struct timespec){0, 20000000}, 0);
	return stat(path, &status) == 0 ? status.st_ctim.tv_sec * 1000000000LL + status.st_ctim.tv_nsec : -1;
}

int main(void)
{
	struct sigaction action = {0};
	action.sa_handler = on_alarm;
	sigaction(SIGALRM, &action, 0);
	struct timespec asked = {0, 1}, left;
	if (nanosleep(&asked, 0) != 0) return puts("short sleep"), 3;
	asked = (struct timespec){(time_t)INT64_MAX, 999999999};
	alarm(1);
	if (nanosleep(&asked, &left) != -1) return puts("not interrupted"), 4;
	if (errno != EINTR) return printf("errno %d\n", errno), 5;
	if (left.tv_sec <= (time_t)INT64_MAX - 10) return printf("left %lld\n", (long long)left.tv_sec), 6;
	if (futimens(AT_FDCWD, 0) != -1 || errno != EBADF) return printf("futimens errno %d\n", errno), 7;
	const char *path = "/tmp/gnulib-checks-times";
	int file = open(path, O_RDWR | O_CREAT | O_TRUNC, 0600);
	const struct timespec past[2] = {{1, 0}, {1, 0}}, omitted[2] = {{0, UTIME_OMIT}, {0, UTIME_OMIT}};
	long long before = changed(path);
	if (file < 0 || futimens(file, past) != 0 || changed(path) <= before) return puts("futimens ctime"), 8;
	before = changed(path);
	if (utimensat(AT_FDCWD, path, past, 0) != 0 || changed(path) <= before) return puts("utimensat ctime"), 9;
	before = changed(path);
	if (futimens(file, omitted) != 0 || changed(path) != before) return puts("omitted ctime"), 10;
	close(file);
	unlink(path);
	puts("checks passed");
	return 0;
}
