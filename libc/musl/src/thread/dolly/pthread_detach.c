/* A detached thread's block is freed once its Worker has ended. */
#include <errno.h>
#include "threads.h"

static int __pthread_detach(pthread_t thread)
{
	__tl_lock();
	struct thread_block *item = __dolly_block(thread);
	if (!thread->map_base || thread->self != thread || item->detached || item->joining) {
		__tl_unlock();
		return EINVAL;
	}
	item->detached = 1;
	if (item->finished) __dolly_discard(item);
	else thread->detach_state = DT_DETACHED;
	__tl_unlock();
	__dolly_reap_detached();
	return 0;
}

weak_alias(__pthread_detach, pthread_detach);
weak_alias(__pthread_detach, thrd_detach);
