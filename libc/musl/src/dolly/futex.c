/* futex over WebAssembly's atomic wait and notify on the process's shared
 * memory: musl's mutexes, conditions, semaphores and once run on it. A
 * FUTEX_REQUEUE wakes one waiter and moves none, which POSIX allows as a
 * spurious wake. A host of libraries waits through dso@0's loader, which
 * places in the thread's Worker what the other threads loaded. */
#include <errno.h>
#include <limits.h>
#include <string.h>
#include <time.h>
#include "dolly.h"
#include "futex.h"
#include "pthread_impl.h"

weak int __dolly_dso_wait(volatile void *address, uint32_t value, int64_t timeout);
/* pthread_create.c's, in a program with threads. */
weak volatile void *volatile *__dolly_waiting_slot(void);
weak int __dolly_threads_ending(void);
weak _Noreturn void __dolly_await_end(void);

static long wait(volatile int *address, int value, const struct timespec *timeout)
{
	int64_t nanoseconds = -1;
	if (timeout) {
		if (timeout->tv_sec < 0 || timeout->tv_nsec < 0 || timeout->tv_nsec >= 1000000000) return -EINVAL;
		nanoseconds = timeout->tv_sec >= INT64_MAX / 1000000000 ? INT64_MAX
			: timeout->tv_sec * 1000000000 + timeout->tv_nsec;
	}
	if (__dolly_dso_wait) return __dolly_dso_wait(address, value, nanoseconds);
	volatile void *volatile *slot = __dolly_waiting_slot ? __dolly_waiting_slot() : NULL;
	if (slot) *slot = address;
	const int result = slot && __dolly_threads_ending() ? 0
		: __builtin_wasm_memory_atomic_wait32((int *)address, value, nanoseconds);
	if (slot) {
		*slot = NULL;
		if (__dolly_threads_ending()) __dolly_await_end();
	}
	return result == 0 ? 0 : result == 1 ? -EAGAIN : -ETIMEDOUT;
}

long __dolly_sys_futex(long address, long operation, long value, long timeout, long address2, long value3)
{
	if (!address || address % 4) return -EINVAL;
	switch (operation & ~FUTEX_PRIVATE) {
	case FUTEX_WAIT:
		return wait((volatile int *)address, value, (const struct timespec *)timeout);
	case FUTEX_WAKE:
		return __builtin_wasm_memory_atomic_notify((int *)address, value < 0 ? -1 : value);
	case FUTEX_REQUEUE:
		return __builtin_wasm_memory_atomic_notify((int *)address, 1);
	default:
		return -ENOSYS;
	}
}

/* The robust mutexes a thread holds are released when it ends by its own
 * pthread_exit, not by a kernel: the list is musl's, in the thread. */
long __dolly_sys_set_robust_list(long head, long length)
{
	return 0;
}

long __dolly_sys_get_robust_list(long pid, long head, long length)
{
	if (pid) return -EPERM;
	*(void **)head = (void *)&__pthread_self()->robust_list.head;
	*(size_t *)length = 3 * sizeof(long);
	return 0;
}

/* Each thread is a Worker the browser schedules: there is no scheduler to
 * cede to. */
long __dolly_sys_sched_yield(void)
{
	return 0;
}

/* Four processors, as threads@0 lets a process run 32 Workers and the page
 * reports no cores: sysconf counts these. */
long __dolly_sys_sched_getaffinity(long pid, long size, long set)
{
	if (size < (long)sizeof(long)) return -EINVAL;
	memset((void *)set, 0, size);
	*(unsigned char *)set = 0x0f;
	return sizeof(long);
}
