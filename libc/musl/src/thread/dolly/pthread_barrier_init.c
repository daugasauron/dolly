/* musl's, and: in a program not linked with -pthread no second thread can
 * arrive at a barrier, so one of more than one cannot be, as today's libc
 * answers (EAGAIN). */
#include "pthread_impl.h"

weak uint64_t dolly_thread_start(uint32_t tid, uint64_t argument);

int pthread_barrier_init(pthread_barrier_t *restrict b, const pthread_barrierattr_t *restrict a, unsigned count)
{
	if (count-1 > INT_MAX-1) return EINVAL;
	if (count > 1 && !dolly_thread_start) return EAGAIN;
	*b = (pthread_barrier_t){ ._b_limit = count-1 | (a?a->__attr:0) };
	return 0;
}
