/* Clocks, sleeps and the ITIMER_REAL timer over the kernel's realtime and
 * monotonic clocks. */
#include <errno.h>
#include <stdint.h>
#include <sys/time.h>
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
static long kernel_clock(long clock)
{
	switch (clock) {
	case CLOCK_REALTIME:
	case CLOCK_REALTIME_COARSE:
		return DOLLY_PROCESS_CLOCK_REALTIME;
	case CLOCK_MONOTONIC:
	case CLOCK_MONOTONIC_RAW:
	case CLOCK_MONOTONIC_COARSE:
	case CLOCK_PROCESS_CPUTIME_ID:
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
	if (clock == CLOCK_PROCESS_CPUTIME_ID) nanoseconds -= process_started;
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

/* A relative sleep is measured on the monotonic clock, which nothing sets. */
long __dolly_sys_clock_nanosleep(long clock, long flags, long request, long remaining)
{
	if ((clock != CLOCK_REALTIME && clock != CLOCK_MONOTONIC) || (flags & ~TIMER_ABSTIME)) return -EINVAL;
	uint64_t deadline;
	long result = flags & TIMER_ABSTIME ? nanoseconds_of((const struct timespec *)request, &deadline)
	                                    : __dolly_deadline((const struct timespec *)request, &deadline);
	if (result) return result;
	const uint32_t kernel = flags & TIMER_ABSTIME ? kernel_clock(clock) : DOLLY_PROCESS_CLOCK_MONOTONIC;
	const dolly_process_clock_sleep_request packet = {kernel, 0, deadline};
	result = dolly_process_call(DOLLY_PROCESS_CLOCK_SLEEP, &packet, sizeof(packet), NULL, 0);
	if (result == -EINTR && remaining && !(flags & TIMER_ABSTIME)) {
		const uint64_t now = __dolly_monotonic_now(), left = now < deadline ? deadline - now : 0;
		*(struct timespec *)remaining = (struct timespec){left / 1000000000u, left % 1000000000u};
	}
	return result < 0 ? result : result == 0 ? 0 : -EIO;
}

/* musl's relative sleep on CLOCK_REALTIME (nanosleep, sleep, usleep). */
long __dolly_sys_nanosleep(long request, long remaining)
{
	return __dolly_sys_clock_nanosleep(CLOCK_MONOTONIC, 0, request, remaining);
}
