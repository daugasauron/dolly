/* musl's, with what is left of the sleep rounded up to whole seconds, as
 * today's libc answers: a sleep of 3 that a signal ends after 1 has 2 left,
 * not the 1 whole second of 1.99 that truncation would say. */
#include <unistd.h>
#include <time.h>

unsigned sleep(unsigned seconds)
{
	struct timespec tv = { .tv_sec = seconds, .tv_nsec = 0 };
	if (nanosleep(&tv, &tv))
		return tv.tv_sec + (tv.tv_nsec != 0);
	return 0;
}
