/* The rt_sig* system calls musl's signal functions make, over the signal state
 * of the gate (gate.c), and the ITIMER_REAL timer. A signal set is the
 * kernel's word: bit N-1 for signal N. */
#include <errno.h>
#include <signal.h>
#include <sys/time.h>
#include "dolly.h"
#include "ksigaction.h"

long __dolly_sys_rt_sigaction(long signal_number, long action, long previous, long size)
{
	if (size != sizeof(uint64_t)) return -EINVAL;
	return __dolly_signal_action(signal_number, (const struct k_sigaction *)action, (struct k_sigaction *)previous);
}

long __dolly_sys_rt_sigprocmask(long how, long set, long previous, long size)
{
	if (size != sizeof(uint64_t)) return -EINVAL;
	return __dolly_signal_mask(how, (const uint64_t *)set, (uint64_t *)previous);
}

long __dolly_sys_rt_sigpending(long set, long size)
{
	if (size != sizeof(uint64_t)) return -EINVAL;
	*(uint64_t *)set = __dolly_signals_pending();
	return 0;
}

/* Waits with MASK until a handler has run. */
long __dolly_sys_rt_sigsuspend(long mask, long size)
{
	if (size != sizeof(uint64_t)) return -EINVAL;
	uint64_t previous;
	long result = __dolly_mask_swap((const uint64_t *)mask, &previous);
	while (!result) result = __dolly_poll(NULL, 0, UINT64_MAX);
	__dolly_signal_mask(SIG_SETMASK, &previous, NULL);
	return -EINTR;
}

long __dolly_sys_rt_sigtimedwait(long set, long information, long timeout, long size)
{
	if (size != sizeof(uint64_t)) return -EINVAL;
	uint64_t deadline;
	const long error = __dolly_deadline((const struct timespec *)timeout, &deadline);
	if (error) return error;
	return __dolly_signal_wait(*(const uint64_t *)set, (siginfo_t *)information, deadline);
}

/* A process without threads@0 is its one thread. */
long __dolly_sys_tkill(long thread, long signal_number)
{
	return thread == __dolly_sys_gettid() ? __dolly_raise(signal_number) : -ESRCH;
}

long __dolly_sys_tgkill(long process, long thread, long signal_number)
{
	return process == __dolly_sys_getpid() ? __dolly_sys_tkill(thread, signal_number) : -ESRCH;
}

static int valid_time(const struct timeval *value)
{
	return value->tv_sec >= 0 && value->tv_usec >= 0 && value->tv_usec < 1000000;
}

/* Saturates like Linux; the kernel saturates the deadline itself. */
static uint64_t nanoseconds_of(const struct timeval *value)
{
	const uint64_t seconds = value->tv_sec;
	return seconds >= UINT64_MAX / 1000000000u ? UINT64_MAX : seconds * 1000000000u + value->tv_usec * 1000u;
}

/* Rounds up, so a pending timer never reads as disarmed. */
static struct timeval time_of(uint64_t nanoseconds)
{
	const uint64_t microseconds = nanoseconds / 1000u + (nanoseconds % 1000u != 0);
	return (struct timeval){microseconds / 1000000u, microseconds % 1000000u};
}

/* A null request only reads the timer. */
static long alarm_call(const dolly_process_alarm *request, struct itimerval *previous)
{
	dolly_process_alarm response;
	const int64_t result = dolly_process_call(DOLLY_PROCESS_ALARM, request, request ? sizeof(*request) : 0,
	                                          &response, sizeof(response));
	if (result < 0) return result;
	if (result != sizeof(response)) return -EIO;
	if (previous) *previous = (struct itimerval){time_of(response.interval_nanoseconds), time_of(response.value_nanoseconds)};
	return 0;
}

/* Only ITIMER_REAL exists: Dolly does not account process CPU time. */
long __dolly_sys_setitimer(long which, long value, long previous)
{
	const struct itimerval *timer = (const struct itimerval *)value;
	if (which != ITIMER_REAL) return -EINVAL;
	if (!timer) return -EFAULT;
	if (!valid_time(&timer->it_value) || !valid_time(&timer->it_interval)) return -EINVAL;
	const dolly_process_alarm request = {nanoseconds_of(&timer->it_value), nanoseconds_of(&timer->it_interval)};
	return alarm_call(&request, (struct itimerval *)previous);
}

long __dolly_sys_getitimer(long which, long value)
{
	if (which != ITIMER_REAL) return -EINVAL;
	if (!value) return -EFAULT;
	return alarm_call(NULL, (struct itimerval *)value);
}
