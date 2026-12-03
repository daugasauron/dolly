/* What gnulib's configure asks of the libc: a sleep near time_t's maximum, interrupted by
 * SIGALRM, leaves nearly all of it (m4/nanosleep.m4), and futimens(AT_FDCWD, NULL) fails with
 * EBADF. */
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

static void on_alarm(int signal) { (void)signal; }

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
	puts("checks passed");
	return 0;
}
