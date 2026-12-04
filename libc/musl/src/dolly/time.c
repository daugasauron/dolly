/* Clocks, sleeps and the ITIMER_REAL timer over the kernel's realtime and
 * monotonic clocks. */
#include <errno.h>
#include <stdint.h>
#include <sys/time.h>
#include <sys/times.h>
#include <time.h>
#include "dolly.h"

_Static_assert(CLOCK_REALTIME == DOLLY_PROCESS_CLOCK_REALTIME && CLOCK_MONOTONIC == DOLLY_PROCESS_CLOCK_MONOTONIC,
               "clock encoding");

/* Dolly does not account CPU time. CLOCK_PROCESS_CPUTIME_ID, clock() and
 * getrusage report the monotonic time since the process started: an upper
 * bound of its CPU time, exact while it computes without blocking. */
static uint64_t process_started;

static int64_t clock_call(uint32_t operation, uint32_t clock, uint64_t *nanoseconds)
{
	/* A reading asks for nanoseconds; a resolution has no precision. */
	const dolly_process_clock_request request = {clock, 0, operation == DOLLY_PROCESS_CLOCK_TIME};
	dolly_process_clock_response response = {0};
	const int64_t result = dolly_process_call(operation, &request, sizeof(request), &response, sizeof(response));
	if (result < 0) return result;
	if (result != sizeof(response)) return -EIO;
	*nanoseconds = response.nanoseconds;
	return 0;
}

uint64_t __dolly_monotonic_now(void)
{
	uint64_t now = 0;
	clock_call(DOLLY_PROCESS_CLOCK_TIME, DOLLY_PROCESS_CLOCK_MONOTONIC, &now);
	return now;
}

void __dolly_start_clocks(void)
{
	process_started = __dolly_monotonic_now();
}

/* Linux names more clocks than Dolly's kernel, and programs ask for them
 * (Godot reads CLOCK_MONOTONIC_RAW): the raw and coarse ones are the kernel's
 * two, which are never slewed and have no cheaper reading. */
/* CLOCK_PROCESS_CPUTIME_ID, or the same clock as clock_getcpuclockid names it
 * for this process (Linux's encoding: the pid's complement above 2). */
static int process_time(long clock)
{
	const long pid = ~(clock >> 3);
	return clock == CLOCK_PROCESS_CPUTIME_ID ||
	       (clock < 0 && (clock & 7) == 2 && (pid == 0 || pid == __dolly_sys_getpid()));
}

static long kernel_clock(long clock)
{
	if (process_time(clock)) return DOLLY_PROCESS_CLOCK_MONOTONIC;
	switch (clock) {
	case CLOCK_REALTIME:
	case CLOCK_REALTIME_COARSE:
		return DOLLY_PROCESS_CLOCK_REALTIME;
	case CLOCK_MONOTONIC:
	case CLOCK_MONOTONIC_RAW:
	case CLOCK_MONOTONIC_COARSE:
		return DOLLY_PROCESS_CLOCK_MONOTONIC;
	default:
		return -EINVAL;
	}
}

long __dolly_sys_clock_gettime(long clock, long time)
{
	const long kernel = kernel_clock(clock);
	if (kernel < 0) return kernel;
	uint64_t nanoseconds;
	const int64_t result = clock_call(DOLLY_PROCESS_CLOCK_TIME, kernel, &nanoseconds);
	if (result) return result;
	if (process_time(clock)) nanoseconds -= process_started;
	*(struct timespec *)time = (struct timespec){nanoseconds / 1000000000u, nanoseconds % 1000000000u};
	return 0;
}

long __dolly_sys_clock_getres(long clock, long resolution)
{
	const long kernel = kernel_clock(clock);
	if (kernel < 0) return kernel;
	uint64_t nanoseconds;
	const int64_t result = clock_call(DOLLY_PROCESS_CLOCK_RESOLUTION, kernel, &nanoseconds);
	if (result) return result;
	if (resolution)
		*(struct timespec *)resolution = (struct timespec){nanoseconds / 1000000000u, nanoseconds % 1000000000u};
	return 0;
}

static long nanoseconds_of(const struct timespec *value, uint64_t *nanoseconds)
{
	if (value->tv_sec < 0 || value->tv_nsec < 0 || value->tv_nsec >= 1000000000L) return -EINVAL;
	*nanoseconds = (uint64_t)value->tv_sec >= UINT64_MAX / 1000000000u ? UINT64_MAX
		: (uint64_t)value->tv_sec * 1000000000u + value->tv_nsec;
	return 0;
}

long __dolly_deadline(const struct timespec *timeout, uint64_t *deadline)
{
	*deadline = UINT64_MAX;
	if (!timeout) return 0;
	uint64_t delay;
	const long result = nanoseconds_of(timeout, &delay);
	if (result) return result;
	const uint64_t now = __dolly_monotonic_now();
	*deadline = delay > UINT64_MAX - now ? UINT64_MAX : now + delay;
	return 0;
}

/* What is left of a relative sleep of ASKED after SLEPT nanoseconds, from
 * the request itself: its deadline is cut at 2^64 nanoseconds. */
static struct timespec left_of(const struct timespec *asked, uint64_t slept)
{
	time_t seconds = asked->tv_sec - (time_t)(slept / 1000000000u);
	long nanoseconds = asked->tv_nsec - (long)(slept % 1000000000u);
	if (nanoseconds < 0) nanoseconds += 1000000000L, --seconds;
	return seconds < 0 ? (struct timespec){0, 0} : (struct timespec){seconds, nanoseconds};
}

/* A relative sleep is measured on the monotonic clock, which nothing sets. */
long __dolly_sys_clock_nanosleep(long clock, long flags, long request, long remaining)
{
	if ((clock != CLOCK_REALTIME && clock != CLOCK_MONOTONIC) || (flags & ~TIMER_ABSTIME)) return -EINVAL;
	const uint64_t started = __dolly_monotonic_now();
	uint64_t deadline;
	long result = flags & TIMER_ABSTIME ? nanoseconds_of((const struct timespec *)request, &deadline)
	                                    : __dolly_deadline((const struct timespec *)request, &deadline);
	if (result) return result;
	const uint32_t kernel = flags & TIMER_ABSTIME ? kernel_clock(clock) : DOLLY_PROCESS_CLOCK_MONOTONIC;
	const dolly_process_clock_sleep_request packet = {kernel, 0, deadline};
	result = dolly_process_call(DOLLY_PROCESS_CLOCK_SLEEP, &packet, sizeof(packet), NULL, 0);
	if (result == -EINTR && remaining && !(flags & TIMER_ABSTIME))
		*(struct timespec *)remaining = left_of((const struct timespec *)request, __dolly_monotonic_now() - started);
	return result < 0 ? result : result == 0 ? 0 : -EIO;
}

/* musl's relative sleep on CLOCK_REALTIME (nanosleep, sleep, usleep). */
long __dolly_sys_nanosleep(long request, long remaining)
{
	return __dolly_sys_clock_nanosleep(CLOCK_MONOTONIC, 0, request, remaining);
}

/* The clock is the browser's: nothing in Dolly sets it. */
long __dolly_sys_clock_settime(long clock, long time)
{
	return kernel_clock(clock) < 0 ? -EINVAL : -EPERM;
}

/* The process's times as getrusage reports them, in clock ticks (100 a second,
 * musl's sysconf(_SC_CLK_TCK)); the result is the monotonic clock's. */
long __dolly_sys_times(long times)
{
	const uint64_t now = __dolly_monotonic_now(), ticks = 10000000;
	if (times) *(struct tms *)times = (struct tms){.tms_utime = (now - process_started) / ticks};
	return now / ticks;
}
