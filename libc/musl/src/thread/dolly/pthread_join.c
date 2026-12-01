/* Joining waits for the thread's Worker through threads@0. */
#define _GNU_SOURCE

#include <errno.h>
#include <time.h>
#include <stdlib.h>
#include "threads.h"

static int join(pthread_t thread, void **result, uint32_t flags)
{
	if (thread == __pthread_self()) return EDEADLK;
	__dolly_reap_detached();
	__tl_lock();
	struct thread_block *item = __dolly_block(thread);
	if (!thread->map_base || thread->self != thread || item->detached || item->joining) {
		__tl_unlock();
		return EINVAL;
	}
	item->joining = 1;
	const int tid = item->host_tid;
	__tl_unlock();
	uint64_t value;
	int status;
	do status = dolly_thread_wait(tid, flags, &value);
	while (status == -EINTR);
	if (status) {
		__tl_lock();
		item->joining = 0;
		__tl_unlock();
		return status == -EAGAIN ? EBUSY : -status;
	}
	if (result) *result = (void *)(uintptr_t)value;
	thread->self = NULL;
	free(item);
	return 0;
}

int __pthread_join(pthread_t thread, void **result)
{
	return join(thread, result, 0);
}

static int __pthread_tryjoin_np(pthread_t thread, void **result)
{
	return join(thread, result, DOLLY_THREAD_WAIT_NONBLOCK);
}

/* threads@0 waits for a thread without a time limit. */
static int __pthread_timedjoin_np(pthread_t thread, void **result, const struct timespec *deadline)
{
	return ENOTSUP;
}

weak_alias(__pthread_join, pthread_join);
weak_alias(__pthread_tryjoin_np, pthread_tryjoin_np);
weak_alias(__pthread_timedjoin_np, pthread_timedjoin_np);
