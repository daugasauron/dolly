/* Clocks and sleeps. */
#define _GNU_SOURCE
#include <errno.h>
#include <signal.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>
#include "check.h"

static long long nanoseconds(clockid_t clock)
{
	struct timespec now;
	return clock_gettime(clock, &now) ? -1 : now.tv_sec * 1000000000ll + now.tv_nsec;
}

static volatile sig_atomic_t rang;

static void ring(int number)
{
	rang = number == SIGALRM;
}

int main(void)
{
	CHECK(nanoseconds(CLOCK_REALTIME) > 1700000000ll * 1000000000ll);
	CHECK(time(NULL) > 1700000000);
	struct timeval now;
	CHECK(gettimeofday(&now, NULL) == 0 && now.tv_sec > 1700000000);
	const long long started = nanoseconds(CLOCK_MONOTONIC);
	CHECK(started > 0 && nanoseconds(CLOCK_MONOTONIC_RAW) >= started);
	CHECK(nanoseconds(CLOCK_PROCESS_CPUTIME_ID) >= 0);
	clockid_t own;
	CHECK(clock_getcpuclockid(0, &own) == 0 && nanoseconds(own) >= 0);
	struct timespec resolution;
	CHECK(clock_getres(CLOCK_MONOTONIC, &resolution) == 0 && resolution.tv_sec == 0 && resolution.tv_nsec > 0);
	CHECK(clock_gettime(12345, &resolution) == -1 && errno == EINVAL);

	const struct timespec delay = {0, 20000000};
	CHECK(nanosleep(&delay, NULL) == 0);
	CHECK(usleep(10000) == 0);
	CHECK(clock_nanosleep(CLOCK_MONOTONIC, 0, &delay, NULL) == 0);
	struct timespec deadline;
	clock_gettime(CLOCK_MONOTONIC, &deadline);
	deadline.tv_nsec += 10000000;
	if (deadline.tv_nsec >= 1000000000) deadline.tv_sec++, deadline.tv_nsec -= 1000000000;
	CHECK(clock_nanosleep(CLOCK_MONOTONIC, TIMER_ABSTIME, &deadline, NULL) == 0);
	CHECK(nanoseconds(CLOCK_MONOTONIC) - started >= 60000000);
	const struct timespec invalid = {0, 1000000000};
	CHECK(nanosleep(&invalid, NULL) == -1 && errno == EINVAL);
	CHECK(clock() >= 0);

	struct tm parts;
	const time_t epoch = 86400 * 365;
	CHECK(gmtime_r(&epoch, &parts) && parts.tm_year == 71 && parts.tm_yday == 0);
	char text[64];
	CHECK(strftime(text, sizeof(text), "%Y-%m-%d", &parts) == 10);

	/* A sleep a signal ends says what is left, rounded up. */
	CHECK(signal(SIGALRM, ring) != SIG_ERR && alarm(1) == 0 && sleep(3) == 2 && rang);
	return failures != 0;
}
