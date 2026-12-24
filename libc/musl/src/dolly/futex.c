/* futex over WebAssembly's atomic wait and notify on the process's shared
 * memory: musl's mutexes, conditions, semaphores and once run on it. A
 * FUTEX_REQUEUE wakes one waiter and moves none, which POSIX allows as a
 * spurious wake. A host of libraries waits through dso@0's loader, which
 * places in the thread's Worker what the other threads loaded.
 *
 * A priority-inheritance mutex's word is Linux's: its owner's thread id,
 * FUTEX_WAITERS while another thread may wait, FUTEX_OWNER_DIED once a robust
 * owner ended (musl's pthread_exit marks it). Every thread has the one
 * priority there is, so no owner can need another's: the lock is a plain one,
 * which an unlock leaves free for whichever waiter takes it first. */
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdlib.h>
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

/* A program without threads: nothing else can change the word, so a wait sleeps
 * out its timeout, or until a signal, where the word still holds the value. Its
 * memory is unshared, where an atomic wait traps. */
static long sleep_alone(volatile int *address, int value, const struct timespec *timeout)
{
	if (*address != value) return -EAGAIN;
	const struct timespec forever = {INT_MAX, 0};
	for (;;) {
		const long slept = __dolly_sys_clock_nanosleep(CLOCK_MONOTONIC, 0, (long)(timeout ? timeout : &forever), 0);
		if (slept != 0) return slept;
		if (timeout) return -ETIMEDOUT;
	}
}

static long wait(volatile int *address, int value, const struct timespec *timeout)
{
	int64_t nanoseconds = -1;
	if (timeout) {
		if (timeout->tv_sec < 0 || timeout->tv_nsec < 0 || timeout->tv_nsec >= 1000000000) return -EINVAL;
		nanoseconds = timeout->tv_sec >= INT64_MAX / 1000000000 ? INT64_MAX
			: timeout->tv_sec * 1000000000 + timeout->tv_nsec;
	}
	if (!__dolly_waiting_slot) return sleep_alone(address, value, timeout);
	if (__dolly_dso_wait) return __dolly_dso_wait(address, value, nanoseconds);
	volatile void *volatile *slot = __dolly_waiting_slot();
	if (slot) *slot = address;
	const int result = slot && __dolly_threads_ending() ? 0
		: __builtin_wasm_memory_atomic_wait32((int *)address, value, nanoseconds);
	if (slot) {
		*slot = NULL;
		if (__dolly_threads_ending()) __dolly_await_end();
	}
	return result == 0 ? 0 : result == 1 ? -EAGAIN : -ETIMEDOUT;
}

/* sched_yield waits this long at one of so many calls of a thread. */
#define YIELD_CALLS_A_WAIT 16
#define YIELD_NANOSECONDS 1000

#define FUTEX_WAITERS 0x80000000
#define FUTEX_OWNER_DIED 0x40000000
#define FUTEX_TID_MASK 0x3fffffff

/* FUTEX_LOCK_PI until AT, a CLOCK_REALTIME time, or FUTEX_TRYLOCK_PI: the
 * mutex is the caller's when no thread owns it, marked still if its owner died. */
static long lock_pi(volatile int *address, const struct timespec *at, int trying)
{
	const int self = __pthread_self()->tid;
	if (at && (at->tv_nsec < 0 || at->tv_nsec >= 1000000000)) return -EINVAL;
	for (;;) {
		const int word = *address, owner = word & FUTEX_TID_MASK;
		if (!owner) {
			if (a_cas(address, word, self | (word & (FUTEX_OWNER_DIED | FUTEX_WAITERS))) == word) return 0;
			continue;
		}
		if (owner == self) return -EDEADLK;
		if (trying) return -EAGAIN;
		const int waiting = word | FUTEX_WAITERS;
		if (word != waiting && a_cas(address, word, waiting) != word) continue;
		struct timespec left;
		if (at) {
			__clock_gettime(CLOCK_REALTIME, &left);
			left.tv_sec = at->tv_sec - left.tv_sec;
			left.tv_nsec = at->tv_nsec - left.tv_nsec;
			if (left.tv_nsec < 0) left.tv_nsec += 1000000000, --left.tv_sec;
			if (left.tv_sec < 0) return -ETIMEDOUT;
		}
		if (wait(address, waiting, at ? &left : NULL) == -ETIMEDOUT) return -ETIMEDOUT;
	}
}

static long unlock_pi(volatile int *address)
{
	if ((*address & FUTEX_TID_MASK) != __pthread_self()->tid) return -EPERM;
	a_store(address, 0);
	__builtin_wasm_memory_atomic_notify((int *)address, -1);
	return 0;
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
	case FUTEX_LOCK_PI:
		return lock_pi((volatile int *)address, (const struct timespec *)timeout, 0);
	case FUTEX_TRYLOCK_PI:
		return lock_pi((volatile int *)address, NULL, 1);
	case FUTEX_UNLOCK_PI:
		return unlock_pi((volatile int *)address);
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

/* Each thread is a Worker the browser schedules: what gives its processor to
 * another is a wait, here on a word nobody writes. Threads that spin and yield
 * until another has done its part kept the processors from it (a physics
 * engine's step with 16 threads: 207 ms, 37 so). A wait costs 55 microseconds
 * and more where a thread alone would go on at once, so not every call has one. */
long __dolly_sys_sched_yield(void)
{
	static _Thread_local unsigned calls;
	static int never;
	if (libc.threads_minus_1 && ++calls % YIELD_CALLS_A_WAIT == 0)
		__builtin_wasm_memory_atomic_wait32(&never, 0, YIELD_NANOSECONDS);
	return 0;
}

/* The browser's logical processors, as the kernel has them of the page: the line
 * "processors COUNT" of /proc/memory; one where it cannot be read. */
static long processors(void)
{
	char text[512];
	const long file = __syscall(SYS_openat, AT_FDCWD, "/proc/memory", O_RDONLY | O_CLOEXEC, 0);
	if (file < 0) return 1;
	const long length = __syscall(SYS_read, file, text, sizeof(text) - 1);
	__syscall(SYS_close, file);
	text[length > 0 ? length : 0] = 0;
	const char *line = strstr(text, "\nprocessors ");
	const int count = line ? atoi(line + sizeof("\nprocessors ") - 1) : 0;
	return count > 0 ? count : 1;
}

/* What sysconf counts. */
long __dolly_sys_sched_getaffinity(long pid, long size, long set)
{
	if (size < (long)sizeof(long)) return -EINVAL;
	memset((void *)set, 0, size);
	for (long i = 0, count = processors(); i < count && i < size * 8; i++) ((unsigned char *)set)[i / 8] |= 1 << i % 8;
	return size;
}
